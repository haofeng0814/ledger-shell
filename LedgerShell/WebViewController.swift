import UIKit
import WebKit

/// 原生壳主界面：WKWebView 加载已发布的记账本（同一份云端数据），并接收 App Intent 传来的截图
final class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {
    private var webView: WKWebView!
    private var pageLoaded = false
    private var observer: NSObjectProtocol?
    private let startURL = URL(string: "https://snap-ledger-98209.app.workbuddy.host/?sharecode=S45CL3IPBR&shell=1")!
    private let bg = UIColor(red: 0.949, green: 0.949, blue: 0.969, alpha: 1)

    deinit {
        if let o = observer { NotificationCenter.default.removeObserver(o) }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = bg

        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        let ucc = WKUserContentController()
        ucc.addUserScript(WKUserScript(source: "window.__nativeShell = true;", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        cfg.userContentController = ucc

        webView = WKWebView(frame: view.bounds, configuration: cfg)
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 LedgerShell/1.0"
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.backgroundColor = bg
        webView.isOpaque = false
        view.addSubview(webView)
        webView.load(URLRequest(url: startURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25))

        observer = NotificationCenter.default.addObserver(forName: .ledgerShotPending, object: nil, queue: .main) { [weak self] _ in
            self?.flushPending()
        }
        NotificationCenter.default.addObserver(forName: .ledgerResultPending, object: nil, queue: .main) { [weak self] _ in
            self?.flushPendingResult()
        }
        NotificationCenter.default.addObserver(forName: .ledgerBillPending, object: nil, queue: .main) { [weak self] _ in
            self?.flushPendingBill()
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        LocalNotify.requestPermissionIfNeeded()
        flushPending()
        flushPendingResult()
        flushPendingBill()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        pageLoaded = true
        flushPending()
        flushPendingResult()
        flushPendingBill()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        pageLoaded = false
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        pageLoaded = false
    }

    /// 网页里 target=_blank 的链接（如 OAuth 授权页）在同一个 WebView 里打开
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url { webView.load(URLRequest(url: url)) }
        return nil
    }

    private func flushPending() {
        guard pageLoaded, let dataUrl = ShotBridge.shared.take() else { return }
        guard let encoded = jsonString(dataUrl) else { return }
        let js = "window.__nativeShot && window.__nativeShot(\(encoded));"
        webView.evaluateJavaScript(js) { _, error in
            if let error = error { print("LedgerShell nativeShot js error: \(error)") }
        }
    }

    /// 后台识别完成 → 弹出和以前一样的结果卡片（去查看 / 知道了）
    private func flushPendingResult() {
        guard pageLoaded, let rj = ShotBridge.shared.takeResult() else { return }
        let js = "window.__nativeShowResult && window.__nativeShowResult(\(rj));"
        webView.evaluateJavaScript(js) { _, error in
            if let error = error { print("LedgerShell nativeShowResult js error: \(error)") }
        }
    }

    /// 深链打开某笔账单详情（点系统卡片里的「去查看」时）
    private func flushPendingBill() {
        guard pageLoaded, let id = ShotBridge.shared.takeBill() else { return }
        let js = "window.__nativeOpenBill && window.__nativeOpenBill(\(id));"
        webView.evaluateJavaScript(js) { _, error in
            if let error = error { print("LedgerShell nativeOpenBill js error: \(error)") }
        }
    }

    /// 用 JSON 序列化把字符串安全包成 JS 字符串字面量（含引号）
    private func jsonString(_ s: String) -> String? {
        guard let data = try? JSONSerialization.data(withJSONObject: [s], options: []),
              let arr = String(data: data, encoding: .utf8) else { return nil }
        return String(arr.dropFirst().dropLast())
    }
}
