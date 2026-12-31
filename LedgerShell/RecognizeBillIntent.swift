import AppIntents
import UIKit

/// 快捷指令动作「识别账单」：
/// 1) 后台（不打开界面）完成识别并入账；
/// 2) 识别成功后请求把 App 切到前台，由网页弹出和以前一样的结果卡片（去查看 / 知道了）；
/// 3) 识别失败 / 需要登录时，用系统提示说明原因并补发通知。
struct RecognizeBillIntent: AppIntent, ForegroundContinuableIntent {
    static var title: LocalizedStringResource = "识别账单"
    static var description: IntentDescription? = IntentDescription("把截图识别成记账本里的一笔账单：后台识别完成后跳到记账本弹出结果卡片。")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "截图")
    var image: IntentFile

    static var parameterSummary: some ParameterSummary {
        Summary("识别 \(\.$image) 并记入记账本")
    }

    func perform() async throws -> some IntentResult {
        let raw = image.data
        guard let ui = UIImage(data: raw) else { throw RecognizeError.notImage }
        let small = ImageTool.downscale(ui, maxSide: 1600)
        guard let jpeg = small.jpegData(compressionQuality: 0.82) else { throw RecognizeError.notImage }
        let dataUrl = "data:image/jpeg;base64," + jpeg.base64EncodedString()
        let outcome = await HeadlessRecognizer.shared.recognize(dataUrl: dataUrl)
        if outcome.ok, let rj = outcome.resultJson {
            ShotBridge.shared.putResult(rj)
            do {
                try await continueInForeground()
            } catch {
                LocalNotify.post(title: "记账本", body: outcome.text + "\n点按查看结果")
            }
            return .result()
        }
        if outcome.notify {
            LocalNotify.post(title: "记账本", body: outcome.text)
        }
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
