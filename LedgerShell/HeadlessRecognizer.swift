import UIKit
import WebKit

struct HeadlessOutcome {
    let ok: Bool
    let text: String
    let notify: Bool
    let needsLogin: Bool
    /// 前台结果卡片所需的数据（JS 对象 JSON，形如 {"result":{postedIds:[...],draftIds:[...],...}}）
    var resultJson: String? = nil
}

/// 后台识别：用一个看不见的 WKWebView 打开线上记账本（与 App 共用同一份登录态与本地存储），
/// 把截图交给网页里的识别逻辑直接入账，再把结果文字交回给快捷指令弹出系统提示。
/// 全程不显示任何界面；失败/超时则由上层提示用户打开 App 后再试。
final class HeadlessRecognizer: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    static let shared = HeadlessRecognizer()

    private let startURL = URL(string: "https://snap-ledger-98209.app.workbuddy.host/?sharecode=S45CL3IPBR&shell=1&headless=1")!
    private var webView: WKWebView?
    private var continuation: CheckedContinuation<HeadlessOutcome, Never>?
    private var timer: DispatchWorkItem?
    private var bgTask: UIBackgroundTaskIdentifier = .invalid
    private var pendingDataUrl: String?
    private var shotStarted = false

    /// 避免 WKUserContentController 强引用 self 造成无法释放
    private final class WeakHandler: NSObject, WKScriptMessageHandler {
        weak var target: WKScriptMessageHandler?
        init(_ target: WKScriptMessageHandler) { self.target = target }
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            target?.userContentController(userContentController, didReceive: message)
        }
    }

    /// 后台识别一张截图（dataURL）。总耗时受系统后台时间限制，内部 28 秒超时。
    func recognize(dataUrl: String) async -> HeadlessOutcome {
        await withCheckedContinuation { (cont: CheckedContinuation<HeadlessOutcome, Never>) in
            DispatchQueue.main.async {
                if self.continuation != nil {
                    cont.resume(returning: HeadlessOutcome(ok: false, text: "上一张截图还在识别，请稍等几秒再试", notify: false, needsLogin: false))
                    return
                }
                self.continuation = cont
                self.begin(dataUrl: dataUrl)
            }
        }
    }

    private func begin(dataUrl: String) {
        pendingDataUrl = dataUrl
        shotStarted = false
        bgTask = UIApplication.shared.beginBackgroundTask(withName: "LedgerHeadlessShot") { [weak self] in
            DispatchQueue.main.async {
                self?.finish(HeadlessOutcome(ok: false, text: "系统结束了后台识别，请再试一次或打开记账本查看", notify: true, needsLogin: false))
            }
        }
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        let ucc = WKUserContentController()
        ucc.addUserScript(WKUserScript(source: "window.__nativeShell = true; window.__nativeHeadlessShell = true;", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        ucc.add(WeakHandler(self), name: "ledgerHeadless")
        cfg.userContentController = ucc
        let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: cfg)
        wv.navigationDelegate = self
        webView = wv
        /* 先清网页缓存再加载：保证拿到与当前原生壳配套的最新版页面脚本（登录态 localStorage 不受影响） */
        WKWebsiteDataStore.default().removeData(ofTypes: [WKWebsiteDataTypeMemoryCache, WKWebsiteDataTypeDiskCache], modifiedSince: Date.distantPast) {
            DispatchQueue.main.async {
                wv.load(URLRequest(url: self.startURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20))
            }
        }
        let work = DispatchWorkItem { [weak self] in
            self?.finish(HeadlessOutcome(ok: false, text: "识别超时，请再试一次", notify: true, needsLogin: false))
        }
        timer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 28, execute: work)
    }

    private func finish(_ outcome: HeadlessOutcome) {
        guard let cont = continuation else { return }
        continuation = nil
        timer?.cancel()
        timer = nil
        webView?.stopLoading()
        webView?.navigationDelegate = nil
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "ledgerHeadless")
        webView = nil
        pendingDataUrl = nil
        if bgTask != .invalid {
            UIApplication.shared.endBackgroundTask(bgTask)
            bgTask = .invalid
        }
        cont.resume(returning: outcome)
    }

    // MARK: - WKScriptMessageHandler（主线程回调）

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard continuation != nil, let dict = message.body as? [String: Any], let type = dict["type"] as? String else { return }
        if type == "ready" {
            startShot()
        } else if type == "needLogin" {
            let t = (dict["text"] as? String) ?? "需要先打开「记账本」登录后再试"
            finish(HeadlessOutcome(ok: false, text: t, notify: true, needsLogin: true))
        }
    }

    private func startShot() {
        guard !shotStarted, let wv = webView, let dataUrl = pendingDataUrl else { return }
        shotStarted = true
        pendingDataUrl = nil
        let js = "return await window.__nativeHeadlessShot(dataUrl);"
        wv.callAsyncJavaScript(js, arguments: ["dataUrl": dataUrl], in: nil, contentWorld: .page) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                switch result {
                case .success(let value):
                    if let d = value as? [String: Any], let text = d["text"] as? String {
                        let ok = (d["ok"] as? Bool) ?? ((d["ok"] as? NSNumber)?.boolValue ?? false)
                        let notify = (d["notify"] as? Bool) ?? ((d["notify"] as? NSNumber)?.boolValue ?? false)
                        let needsLogin = (d["needsLogin"] as? Bool) ?? ((d["needsLogin"] as? NSNumber)?.boolValue ?? false)
                        var rjson: String? = nil
                        if let r = d["result"], JSONSerialization.isValidJSONObject(["result": r]),
                           let data = try? JSONSerialization.data(withJSONObject: ["result": r], options: []),
                           let s = String(data: data, encoding: .utf8) {
                            rjson = s
                        }
                        self.finish(HeadlessOutcome(ok: ok, text: text, notify: notify, needsLogin: needsLogin, resultJson: rjson))
                    } else if let s = value as? String {
                        self.finish(HeadlessOutcome(ok: true, text: s, notify: false, needsLogin: false))
                    } else {
                        self.finish(HeadlessOutcome(ok: false, text: "识别没有返回结果，请打开记账本看看", notify: true, needsLogin: false))
                    }
                case .failure(let error):
                    self.finish(HeadlessOutcome(ok: false, text: "识别脚本出错：" + error.localizedDescription, notify: true, needsLogin: false))
                }
            }
        }
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finish(HeadlessOutcome(ok: false, text: "打开记账本失败：" + error.localizedDescription, notify: true, needsLogin: false))
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finish(HeadlessOutcome(ok: false, text: "网络不给力，识别没有开始，请稍后再试", notify: true, needsLogin: false))
    }
}
