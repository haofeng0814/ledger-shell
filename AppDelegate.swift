import UIKit
import WebKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        /* 每次启动清掉网页脚本/样式缓存，保证壳里跑的是线上最新版页面（登录态在 localStorage，不受影响） */
        URLCache.shared.removeAllCachedResponses()
        WKWebsiteDataStore.default().removeData(ofTypes: [WKWebsiteDataTypeMemoryCache, WKWebsiteDataTypeDiskCache], modifiedSince: Date.distantPast, completionHandler: {})
        /* 兼容旧版：清掉以前「知道了」留下的状态标记 */
        let defs = UserDefaults.standard
        for k in defs.dictionaryRepresentation().keys where k.hasPrefix("ledgerAck.") {
            defs.removeObject(forKey: k)
        }
        return true
    }

    /// 兼容非场景路径的 URL 唤起（正常走 SceneDelegate）
    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        DeepLink.handle(url)
    }
}

/// 场景代理：用 iOS 26+ SDK 编译的 App 必须走 UIScene 生命周期，否则启动即闪退（旧版 AppDelegate 建窗口的方式已不适用）
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let ws = scene as? UIWindowScene else { return }
        let w = UIWindow(windowScene: ws)
        w.backgroundColor = UIColor(red: 0.949, green: 0.949, blue: 0.969, alpha: 1)
        w.rootViewController = WebViewController()
        w.makeKeyAndVisible()
        window = w
        /* 冷启动时带着深链进来（如系统卡片点「去查看账单」） */
        for ctx in connectionOptions.urlContexts { _ = DeepLink.handle(ctx.url) }
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        for ctx in URLContexts { _ = DeepLink.handle(ctx.url) }
    }
}

/// ledgershell://bill?id=12 → 打开该账单详情；ledgershell://result → 把识别结果交给页面弹卡片
enum DeepLink {
    @discardableResult
    static func handle(_ url: URL) -> Bool {
        guard url.scheme == "ledgershell" else { return false }
        if url.host == "bill" {
            let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let idStr = comps?.queryItems?.first(where: { $0.name == "id" })?.value ?? ""
            if let id = Int(idStr) { ShotBridge.shared.putBill(id) }
        } else {
            NotificationCenter.default.post(name: .ledgerResultPending, object: nil)
        }
        return true
    }
}
