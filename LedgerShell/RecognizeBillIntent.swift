import AppIntents
import UIKit

enum ConfirmResult {
    case accept
    case deny
    case timeout
    case cancelled
}

/// 快捷指令动作「识别账单」（和咔皮一样的交互）：
/// 1) 后台静默识别并入账（不切走你正在用的 App，比如支付宝账单页）；
/// 2) 识别完成后，用系统的「确认卡片（Confirmation Snippet）」直接浮在当前画面上方：
///    - 右边蓝色按钮「知道了」：确认 → 卡片关闭，留在当前 App；
///    - 左边灰色按钮「去查看账单/查看账单/去确认」：取消 → 申请切到前台并打开记账本对应页面；
///    - 7 秒不操作：自动关掉卡片。
/// 3) 重复账单：卡片显示「该记录已存在，不会重复记账」，
///    右蓝「仍然要记」→ 强制补记；左灰「知道了」/ 7 秒超时 → 不记；
/// 4) 失败 / 需要登录时弹系统提示说明原因。
@available(iOS 26.0, *)
struct RecognizeBillIntent: AppIntent {
    static var title: LocalizedStringResource = "识别账单"
    static var description: IntentDescription? = IntentDescription("把截图识别成记账本里的一笔账单：后台识别，完成后弹出结果卡片（知道了 / 去查看）。")
    /* 先在后台跑；需要打开记账本时（点去查看 / 查看账单 / 去确认）在运行时再申请切到前台。
       纯 .background 模式下系统不允许打开 App（UIApplication.open 是空操作），所以必须带 .foreground(.dynamic) */
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

    @Parameter(title: "截图")
    var image: IntentFile

    static var parameterSummary: some ParameterSummary {
        Summary("识别 \(\.$image) 并记入记账本")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let raw = image.data
        guard let ui = UIImage(data: raw) else { throw RecognizeError.notImage }
        let small = ImageTool.downscale(ui, maxSide: 1600)
        guard let jpeg = small.jpegData(compressionQuality: 0.82) else { throw RecognizeError.notImage }
        let dataUrl = "data:image/jpeg;base64," + jpeg.base64EncodedString()
        let outcome = await HeadlessRecognizer.shared.recognize(dataUrl: dataUrl)
        guard outcome.ok, let rj = outcome.resultJson, let info = LedgerCardInfo(json: rj) else {
            throw RecognizeError.message(outcome.text)
        }
        let isDup = info.type == "dup"
        let hasAction = (info.type == "posted" && info.billId > 0) || info.type == "many"
            || (info.type == "draft" && info.draftId > 0) || isDup
        if !hasAction {
            /* 被规则忽略 / 没识别到：直接弹一句系统提示即可 */
            throw RecognizeError.message(outcome.text)
        }

        let acceptLabel: LocalizedStringResource
        let denyLabel: LocalizedStringResource
        if isDup {
            /* 重复账单（和咔皮一样）：右蓝「仍然要记」/ 左灰「知道了」 */
            acceptLabel = "仍然要记"
            denyLabel = "知道了"
        } else {
            acceptLabel = "知道了"
            if info.type == "many" {
                denyLabel = "查看账单"
            } else if info.type == "draft" {
                denyLabel = "去确认"
            } else {
                denyLabel = "去查看账单"
            }
        }
        let action = ConfirmationActionName.custom(acceptLabel: acceptLabel, acceptAlternatives: [],
                                                   denyLabel: denyLabel, denyAlternatives: [],
                                                   destructive: false)
        let snippet = LedgerConfirmSnippetIntent(info: info)
        /* 系统确认卡片 + 7 秒定时：先到者生效；点了按钮 / 7 秒到都会结束确认并关闭卡片 */
        let res = await withTaskGroup(of: ConfirmResult.self) { group -> ConfirmResult in
            group.addTask {
                do {
                    try await self.requestConfirmation(actionName: action, dialog: nil, showDialogAsPrompt: false, snippetIntent: snippet)
                    return ConfirmResult.accept
                } catch {
                    return ConfirmResult.deny
                }
            }
            group.addTask {
                do {
                    try await Task.sleep(nanoseconds: 7_000_000_000)
                } catch {
                    return ConfirmResult.cancelled
                }
                return ConfirmResult.timeout
            }
            let first = await group.next() ?? ConfirmResult.accept
            group.cancelAll()
            return first
        }

        if isDup {
            /* 只有点右侧蓝色「仍然要记」才补记；「知道了」/ 7 秒超时都不记 */
            if res == .accept {
                let forced = await HeadlessRecognizer.shared.forcePost(payloadsJson: info.dupJson)
                if !forced.ok { throw RecognizeError.message(forced.text) }
            }
            return .result()
        }

        if res == .deny {
            /* 点了左侧灰色按钮：打开记账本对应页面（卡片已随确认结束被系统收起） */
            var urlStr = "ledgershell://bill?id=\(info.billId)"
            if info.type == "many" {
                ShotBridge.shared.putBill(0)
                urlStr = "ledgershell://bill?id=0"
            } else if info.type == "draft" {
                ShotBridge.shared.putBill(-info.draftId)
                urlStr = "ledgershell://bill?id=-\(info.draftId)"
            } else {
                ShotBridge.shared.putBill(info.billId)
            }
            if systemContext.currentMode.canContinueInForeground {
                /* 先向系统申请切到前台（刚点过确认按钮，不再弹二次确认），随后打开深链 */
                try? await continueInForeground(nil, alwaysConfirm: false)
                if let u = URL(string: urlStr) {
                    UIApplication.shared.open(u, options: [:], completionHandler: nil)
                }
                /* 给系统留一点时间完成跳转再结束本意图 */
                try? await Task.sleep(nanoseconds: 700_000_000)
            } else {
                /* 当前场景不允许直接切前台：交给系统切前台（账单 id 已写入 ShotBridge，App 一露面就会跳到该账单） */
                throw needsToContinueInForegroundError("打开记账本查看这笔账单", alwaysConfirm: false)
            }
        }
        return .result()
    }
}

enum RecognizeError: Error, CustomLocalizedStringResourceConvertible {
    case notImage
    case message(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notImage:
            return "无法读取这张图片，请重新截屏后再试"
        case .message(let t):
            return LocalizedStringResource(stringLiteral: t)
        }
    }
}

enum ImageTool {
    static func downscale(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let w = image.size.width, h = image.size.height
        let m = max(w, h)
        if m <= maxSide || m <= 0 { return image }
        let scale = maxSide / m
        let size = CGSize(width: w * scale, height: h * scale)
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = 1
        fmt.opaque = true
        return UIGraphicsImageRenderer(size: size, format: fmt).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
