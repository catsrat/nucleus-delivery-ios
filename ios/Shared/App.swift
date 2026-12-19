import UIKit
import UserNotifications

/// Three apps share this: driver, restaurant, guest. What is different is in Work.swift of each one.
@main final class AppDelegate: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool { UNUserNotificationCenter.current().delegate = self; return true }
    func application(_ a: UIApplication, configurationForConnecting s: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let c = UISceneConfiguration(name: nil, sessionRole: s.role); c.delegateClass = SceneDelegate.self; return c
    }

    func application(_ a: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken t: Data) { Push.token = t.map { String(format: "%02x", $0) }.joined() }
    func application(_ a: UIApplication, didFailToRegisterForRemoteNotificationsWithError e: Error) { Push.token = nil }

    // While the app is in front the page itself shows what happens.
    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) { done([]) }
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        let p = r.notification.request.content.userInfo["open"] as? String
        DispatchQueue.main.async { if let p { Shell.now?.open(path: p) }; done() }
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ s: UIScene, willConnectTo: UISceneSession, options o: UIScene.ConnectionOptions) {
        guard let s = s as? UIWindowScene else { return }
        let w = UIWindow(windowScene: s), shell = Shell()
        if let p = o.urlContexts.compactMap({ Work.link($0.url) }).first ?? o.notificationResponse?.notification.request.content.userInfo["open"] as? String { shell.open(path: p) }
        w.rootViewController = shell; w.makeKeyAndVisible(); window = w
    }
    func scene(_ s: UIScene, openURLContexts c: Set<UIOpenURLContext>) { if let p = c.compactMap({ Work.link($0.url) }).first { Shell.now?.open(path: p) } }
    func sceneDidBecomeActive(_ s: UIScene) {
        UNUserNotificationCenter.current().removeAllDeliveredNotifications(); Shell.now?.work?.shown(); Shell.now?.js("window.ndBack&&ndBack()")
    }
    func sceneDidEnterBackground(_ s: UIScene) { Shell.now?.work?.hidden() }
}

/// Messages from Apple's servers. Only used when our server has a key for them (config.push), otherwise nobody is asked for anything.
@MainActor enum Push {
    static var token: String? { didSet { if let t = token { waiting.forEach { $0(t) }; waiting = [] } } }
    private static var waiting: [(String) -> Void] = []
    static func possible() async -> Bool { (await Api.it.call("/api/config")).1["push"] as? Bool ?? false }
    static func allowed() async -> Bool { (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false }
    static func start(_ send: @escaping (String) -> Void) async {
        guard await possible(), await allowed() else { return }
        if let t = token { send(t) } else { waiting.append(send); UIApplication.shared.registerForRemoteNotifications() }
    }
    /// A message this phone shows by itself, without any server.
    static func local(_ id: String, _ title: String, _ text: String, sound: UNNotificationSound? = nil, after s: Double = 0.1, urgent: Bool = false) {
        let c = UNMutableNotificationContent(); c.title = title; c.body = text; c.sound = sound; if urgent { c.interruptionLevel = .timeSensitive }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(0.1, s), repeats: false)))
    }
    static func clear(_ ids: [String]) {
        let c = UNUserNotificationCenter.current(); c.removePendingNotificationRequests(withIdentifiers: ids); c.removeDeliveredNotifications(withIdentifiers: ids)
    }
}
