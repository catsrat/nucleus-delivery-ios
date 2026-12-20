import UIKit

/// Guest app. When our server can send messages through Apple, the guest is told what happens to the food. No tracking.
@MainActor final class Work: NSObject {
    static let name = "NucleusGuest", bridge = "NDGuest", home = "/", offers = ["follow", "ready"], goesBack = true
    static let launch: UIColor = UIColor(red: 0xE8 / 255, green: 0x49 / 255, blue: 0x0F / 255, alpha: 1)      // until the page is there
    private static func good(_ t: String) -> Bool { t.range(of: "^[A-Za-z0-9_-]{16,60}$", options: .regularExpression) != nil }

    /// From the payment page in Safari: only the page of one order, nothing else can be opened from outside.
    static func link(_ u: URL) -> String? {
        guard u.scheme == "nucleus-delivery", u.host == "o", u.pathComponents.count == 2, let t = u.pathComponents.last, good(t) else { return nil }
        return "/o/" + t
    }

    private unowned let shell: Shell
    private var following = Set<String>()
    init(_ s: Shell) { shell = s; super.init() }
    func asked(_ n: String, _ a: [Any]) {
        if n == "ready" { return shell.calm() }
        guard let t = a.first as? String, Work.good(t), following.insert(t).inserted else { return }
        shell.note("follow")
        Task { await Push.start { k in Task { _ = await Api.it.call("/api/orders/\(t)/push", ["token": k, "lang": Locale.preferredLanguages.first?.hasPrefix("de") == true ? "de" : "en"]) } } }
    }
    func shown() { }
    func hidden() { }
}
