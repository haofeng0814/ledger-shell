import UIKit
import UserNotifications

/// 本地通知：后台识别完成后除了系统内联提示，再留一条通知横幅（点按可直接打开记账本）
enum LocalNotify {
    static func requestPermissionIfNeeded() {
        let c = UNUserNotificationCenter.current()
        c.getNotificationSettings { s in
            if s.authorizationStatus == .notDetermined {
                c.requestAuthorization(options: [.alert, .sound]) { _, _ in }
            }
        }
    }

    static func post(title: String, body: String) {
        let c = UNUserNotificationCenter.current()
        c.getNotificationSettings { s in
            switch s.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                let content = UNMutableNotificationContent()
                content.title = title
                content.body = body
                content.sound = .default
                let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
                c.add(req) { _ in }
            default:
                break
            }
        }
    }
}
