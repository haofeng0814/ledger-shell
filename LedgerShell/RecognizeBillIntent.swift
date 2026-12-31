import AppIntents
import UIKit
import SwiftUI

/// 快捷指令动作「识别账单」：
/// 1) 后台（不打开 App 界面）完成识别并入账；
/// 2) 完成后把结果交给系统，直接在当前屏幕弹出自定义结果卡片（App Intents Snippet），不切换到记账本；
/// 3) 卡片里点「去查看」会通过 ledgershell://bill?id=N 打开记账本对应账单详情；失败/需登录时弹系统提示。
@available(iOS 26.0, *)
struct RecognizeBillIntent: AppIntent {
    static var title: LocalizedStringResource = "识别账单"
    static var description: IntentDescription? = IntentDescription("把截图识别成记账本里的一笔账单：后台识别，完成后直接在屏幕上弹出结果卡片。")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "截图")
    var image: IntentFile

    static var parameterSummary: some ParameterSummary {
        Summary("识别 \(\.$image) 并记入记账本")
    }

    func perform() async throws -> some IntentResult & ShowsSnippetIntent {
        let raw = image.data
        guard let ui = UIImage(data: raw) else { throw RecognizeError.notImage }
        let small = ImageTool.downscale(ui, maxSide: 1600)
        guard let jpeg = small.jpegData(compressionQuality: 0.82) else { throw RecognizeError.notImage }
        let dataUrl = "data:image/jpeg;base64," + jpeg.base64EncodedString()
        let outcome = await HeadlessRecognizer.shared.recognize(dataUrl: dataUrl)
        if outcome.ok, let rj = outcome.resultJson, let info = LedgerCardInfo(json: rj) {
            /* 系统卡片：不打开 App、不切前台，直接由系统在当前画面弹出（交互式卡片，见 LedgerResultSnippetIntent） */
            return .result(snippetIntent: LedgerResultSnippetIntent(info: info))
        }
        /* 失败 / 需要登录：弹系统提示说明原因 */
        throw RecognizeError.message(outcome.text)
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
