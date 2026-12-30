import AppIntents
import UIKit

/// 快捷指令动作「识别账单」：接收截图 → 压缩成 JPEG → 交给网页自动识别 → 记账本 App 里弹出结果卡片确认
struct RecognizeBillIntent: AppIntent {
    static var title: LocalizedStringResource = "识别账单"
    static var description: IntentDescription? = IntentDescription("把截图识别成记账本里的一笔账单：打开记账本，自动识别并弹出结果卡片给你确认。")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "截图")
    var image: IntentFile

    static var parameterSummary: some ParameterSummary {
        Summary("识别 \(\.$image) 并记入记账本")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let raw = image.data
        guard let ui = UIImage(data: raw) else { throw RecognizeError.notImage }
        let small = ImageTool.downscale(ui, maxSide: 1600)
        guard let jpeg = small.jpegData(compressionQuality: 0.82) else { throw RecognizeError.notImage }
        let dataUrl = "data:image/jpeg;base64," + jpeg.base64EncodedString()
        ShotBridge.shared.put(dataUrl)
        return .result(dialog: "已交给记账本识别，结果卡片稍后弹出")
    }
}

enum RecognizeError: Error, CustomLocalizedStringResourceConvertible {
    case notImage

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notImage:
            return "无法读取这张图片，请重新截屏后再试"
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
