import Foundation

extension Notification.Name {
    static let ledgerShotPending = Notification.Name("ledgerShotPending")
    static let ledgerResultPending = Notification.Name("ledgerResultPending")
    static let ledgerBillPending = Notification.Name("ledgerBillPending")
}

/// 快捷指令 App Intent 与网页之间的交接：
/// - pending：压缩后的截图 dataURL（旧版前台路径兜底）
/// - pendingResult：后台识别完成后的结果（给前台 WebView 弹「去查看 / 知道了」结果卡片）
/// - pendingBill：点系统卡片/深链「去查看」时，要打开的账单 id（ledgershell://bill?id=N）
final class ShotBridge {
    static let shared = ShotBridge()
    private var pending: String?
    private var pendingResult: String?
    private var pendingBill: Int?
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

    /// 后台识别完成：把结果（JS 对象 JSON，形如 {"result":{...}}）交给前台 WebView
    func putResult(_ json: String) {
        lock.lock()
        pendingResult = json
        lock.unlock()
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .ledgerResultPending, object: nil)
        }
    }

    func takeResult() -> String? {
        lock.lock()
        defer { lock.unlock() }
        let r = pendingResult
        pendingResult = nil
        return r
    }

    /// 深链打开某笔账单详情
    func putBill(_ id: Int) {
        lock.lock()
        pendingBill = id
        lock.unlock()
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .ledgerBillPending, object: nil)
        }
    }

    func takeBill() -> Int? {
        lock.lock()
        defer { lock.unlock() }
        let b = pendingBill
        pendingBill = nil
        return b
    }
}
