import Foundation

extension Notification.Name {
    static let ledgerShotPending = Notification.Name("ledgerShotPending")
}

/// 快捷指令 App Intent 与网页之间的交接：Intent 把压缩后的截图 dataURL 放进这里，WebView 加载完成后取走并注入 JS
final class ShotBridge {
    static let shared = ShotBridge()
    private var pending: String?
    private let lock = NSLock()

    func put(_ dataUrl: String) {
        lock.lock()
        pending = dataUrl
        lock.unlock()
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .ledgerShotPending, object: nil)
        }
    }

    func take() -> String? {
        lock.lock()
        defer { lock.unlock() }
        let p = pending
        pending = nil
        return p
    }
}
