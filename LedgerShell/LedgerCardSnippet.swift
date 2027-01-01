import SwiftUI
import AppIntents
import UIKit

/// 系统卡片（App Intents Snippet）用的识别结果信息：由网页后台识别返回的 result.card 解析而来
struct LedgerCardInfo {
    var type: String = "info"
    var billId: Int = 0
    var catText: String = ""
    var amountText: String = ""
    var merchant: String = ""
    var timeText: String = ""
    var ruleText: String = ""
    var noteText: String = ""

    init(type: String = "info", billId: Int = 0, catText: String = "", amountText: String = "",
         merchant: String = "", timeText: String = "", ruleText: String = "", noteText: String = "") {
        self.type = type
        self.billId = billId
        self.catText = catText
        self.amountText = amountText
        self.merchant = merchant
        self.timeText = timeText
        self.ruleText = ruleText
        self.noteText = noteText
    }

    init?(json: String) {
        guard let data = json.data(using: .utf8),
              let raw = try? JSONSerialization.jsonObject(with: data, options: []),
              let obj = raw as? [String: Any],
              let res = obj["result"] as? [String: Any],
              let c = res["card"] as? [String: Any] else { return nil }
        type = (c["type"] as? String) ?? "info"
        catText = (c["catText"] as? String) ?? ""
        amountText = (c["amountText"] as? String) ?? ""
        merchant = (c["merchant"] as? String) ?? ""
        timeText = (c["timeText"] as? String) ?? ""
        ruleText = (c["ruleText"] as? String) ?? ""
        noteText = (c["noteText"] as? String) ?? ""
        if let n = c["billId"] as? NSNumber { billId = n.intValue }
        if let s = c["billId"] as? String, let n = Int(s) { billId = n }
    }

    /// 这次识别卡片的唯一标识：用于「7 秒自动消失 / 点去查看后收起」
    var cardKey: String {
        "\(type)|\(billId)|\(timeText)|\(amountText)|\(catText)"
    }
}

/// 卡片状态：标记为已完成（7 秒到期或点了去查看），之后系统重新渲染时只显示极小空白，不再展示卡片内容
enum LedgerCardState {
    static func markDone(_ key: String) {
        guard !key.isEmpty else { return }
        UserDefaults.standard.set(true, forKey: "ledgerCardDone." + key)
    }
    static func isDone(_ key: String) -> Bool {
        guard !key.isEmpty else { return false }
        return UserDefaults.standard.bool(forKey: "ledgerCardDone." + key)
    }
}

/// 结果卡片（交互式 Snippet）：
/// 账单在后台识别完成后已经入账，卡片只是告知结果——想改就点右下角「去查看账单」；不想改点系统「完成」。
/// 卡片出现 7 秒后自动收起（标记完成 + reload）。
@available(iOS 26.0, *)
struct LedgerResultSnippetIntent: SnippetIntent {
    static var title: LocalizedStringResource = "记账结果"
    static var description: IntentDescription? = IntentDescription("在屏幕上展示截图识别的结果卡片")

    @Parameter(title: "类型") var type: String
    @Parameter(title: "账单ID") var billId: Int
    @Parameter(title: "分类") var catText: String
    @Parameter(title: "金额") var amountText: String
    @Parameter(title: "商户") var merchant: String
    @Parameter(title: "时间") var timeText: String
    @Parameter(title: "规则") var ruleText: String
    @Parameter(title: "提示") var noteText: String

    init() {}

    init(info: LedgerCardInfo) {
        type = info.type
        billId = info.billId
        catText = info.catText
        amountText = info.amountText
        merchant = info.merchant
        timeText = info.timeText
        ruleText = info.ruleText
        noteText = info.noteText
    }

    func perform() async throws -> some IntentResult & ShowsSnippetView {
        let info = LedgerCardInfo(type: type, billId: billId, catText: catText, amountText: amountText,
                                  merchant: merchant, timeText: timeText, ruleText: ruleText, noteText: noteText)
        return .result(view: LedgerSnippetRootView(info: info, done: LedgerCardState.isDone(info.cardKey)))
    }
}

@available(iOS 26.0, *)
struct LedgerSnippetRootView: View {
    let info: LedgerCardInfo
    let done: Bool

    var body: some View {
        if done {
            Color.clear.frame(width: 1, height: 1)
        } else {
            LedgerResultCardView(info: info)
        }
    }
}

/// 卡片按钮「去查看」：
/// - 单笔：billId > 0，打开这笔账单详情（ledgershell://bill?id=N）
/// - 多笔：toList = true，打开账单列表页（ledgershell://bill?id=0，页面里 0 表示去列表）
/// 用 OpensIntent 让系统负责打开 App；同时把卡片标记为已完成，系统重新渲染时卡片收起。
@available(iOS 26.0, *)
struct OpenLedgerBillIntent: AppIntent {
    static var title: LocalizedStringResource = "去查看"
    static var description: IntentDescription? = IntentDescription("打开记账本里对应的账单详情或账单列表")
    static let supportedModes: IntentModes = .foreground(.immediate)

    @Parameter(title: "账单ID") var billId: Int
    @Parameter(title: "去账单列表") var toList: Bool
    @Parameter(title: "卡片标识") var cardKey: String

    init() {}
    init(billId: Int, toList: Bool, cardKey: String) {
        self.billId = billId
        self.toList = toList
        self.cardKey = cardKey
    }

    func perform() async throws -> some IntentResult & OpensIntent {
        LedgerCardState.markDone(cardKey)
        if toList {
            ShotBridge.shared.putBill(0)
            let u = URL(string: "ledgershell://bill?id=0")!
            return .result(opensIntent: OpenURLIntent(u))
        }
        ShotBridge.shared.putBill(billId)
        let u = URL(string: "ledgershell://bill?id=\(billId)") ?? URL(string: "ledgershell://result")!
        return .result(opensIntent: OpenURLIntent(u))
    }
}

/* MARK: - 卡片视图 */
@available(iOS 26.0, *)
struct LedgerResultCardView: View {
    let info: LedgerCardInfo

    private let ink = Color(red: 0.11, green: 0.11, blue: 0.12)
    private let blue = Color(red: 0.184, green: 0.365, blue: 0.965)
    private let line = Color(red: 0.90, green: 0.91, blue: 0.94)

    private var canOpen: Bool {
        (info.type == "posted" && info.billId > 0) || info.type == "many"
    }
    private var linkText: String {
        info.type == "many" ? "查看账单 ›" : "去查看账单 ›"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(info.catText.isEmpty ? "识别结果" : info.catText)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(ink)
                Spacer(minLength: 8)
                if !info.amountText.isEmpty {
                    Text(info.amountText)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundColor(ink)
                }
            }
            if !info.merchant.isEmpty || !info.timeText.isEmpty {
                HStack(alignment: .center, spacing: 6) {
                    if !info.merchant.isEmpty {
                        Text(info.merchant)
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    if !info.timeText.isEmpty {
                        Text(info.timeText)
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                }
            }
            if !info.ruleText.isEmpty {
                HStack(alignment: .top, spacing: 5) {
                    Text("⚡").font(.system(size: 12))
                    Text(info.ruleText)
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !info.noteText.isEmpty {
                Text(info.noteText)
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            /* 去查看：卡片右下角小蓝字链接，避免和系统「完成」叠两个大按钮 */
            if canOpen {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    Button(intent: OpenLedgerBillIntent(billId: info.type == "many" ? 0 : info.billId,
                                                        toList: info.type == "many",
                                                        cardKey: info.cardKey)) {
                        Text(linkText)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(blue)
                            .padding(.vertical, 4)
                            .padding(.leading, 12)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 1)
            }
        }
        .padding(16)
        .frame(maxWidth: 340)
        .background(Color(red: 0.98, green: 0.98, blue: 0.99))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(line, lineWidth: 0.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        /* 出现 7 秒后自动收起：标记完成并让系统重新渲染为空白 */
        .task(id: info.cardKey) {
            try? await Task.sleep(nanoseconds: 7_000_000_000)
            if Task.isCancelled { return }
            LedgerCardState.markDone(info.cardKey)
            await MainActor.run { LedgerResultSnippetIntent.reload() }
        }
    }
}
