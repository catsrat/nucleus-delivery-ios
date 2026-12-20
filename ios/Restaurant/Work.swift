import AVFoundation
import UIKit
import UserNotifications

/// Restaurant app. As long as it is open it rings like an alarm clock until somebody answers, also when the iPad is switched to silent, and the screen stays on.
/// iOS does not let an app wait for orders in the background. When our server can send messages through Apple, the closed app rings with those; until then it says clearly that it has to stay open.
@MainActor final class Work: NSObject {
    static let name = "NucleusKitchen", bridge = "NDKitchen", home = "/restaurant", offers = ["start", "stop", "look"], goesBack = false
    static let launch: UIColor = .white      // until the page is there
    static func link(_ u: URL) -> String? { nil }

    private unowned let shell: Shell
    private var on = false, push = false, rung = "", lostAt: Date?, told = false, loop: Task<Void, Never>?
    private let bell = Work.sound("ring", -1), warn = Work.sound("warn", 2)

    init(_ s: Shell) { shell = s; super.init() }
    private static func sound(_ n: String, _ loops: Int) -> AVAudioPlayer? {
        guard let u = Bundle.main.url(forResource: n, withExtension: "wav"), let p = try? AVAudioPlayer(contentsOf: u) else { return nil }
        p.numberOfLoops = loops; p.prepareToPlay(); return p
    }
    func asked(_ n: String, _ a: [Any]) {
        switch n {
        case "start": begin()
        case "look": Task { try? await Task.sleep(nanoseconds: 300_000_000); await look() }      // the order was just answered on the screen: be quiet at once
        default: end()
        }
    }
    func shown() { Push.clear(["closed"]); if on { UIApplication.shared.isIdleTimerDisabled = true; run() } }
    func hidden() {
        guard on else { return }
        loop?.cancel(); hush(); if !push { Push.local("closed", say("closed_app"), say("closed_app_text"), sound: .default, after: 4, urgent: true) }
    }

    private func begin() {
        if on { return }
        on = true; UIApplication.shared.isIdleTimerDisabled = true; try? AVAudioSession.sharedInstance().setCategory(.playback); run(); shell.note("kitchen on")
        Task {
            let can = await Push.possible(), may = await Push.allowed(); push = can && may; shell.js("window.ndRings&&ndRings(\(push ? "true" : "'open'"))")
            if can { await Push.start { t in Task { _ = await Api.it.call("/api/push", ["token": t, "lang": Locale.preferredLanguages.first?.hasPrefix("de") == true ? "de" : "en"]) } } }
        }
    }
    private func end() {
        if !on { return }
        on = false; loop?.cancel(); hush(); UIApplication.shared.isIdleTimerDisabled = false; shell.note("kitchen off")
    }
    private func run() { loop?.cancel(); loop = Task { while !Task.isCancelled { await look(); try? await Task.sleep(nanoseconds: 5_000_000_000) } } }

    private func look() async {
        let (c, j) = await Api.it.call("/api/r/live"); guard on, !Task.isCancelled else { return }
        if [301, 302, 401, 403].contains(c) { return end() }
        guard c == 200, let os = j["orders"] as? [[String: Any]] else {
            if lostAt == nil { lostAt = Date() }      // counted in seconds, not in tries, because a try can take long
            if !told, Date().timeIntervalSince(lostAt!) > 25 { told = true; play(warn); shell.note("offline") }
            return
        }
        lostAt = nil; if told { told = false; warn?.stop() }
        let now = (j["now"] as? NSNumber)?.doubleValue ?? 0
        let want = os.filter { o in
            let st = o["status"] as? String; if st == "placed" { return true }
            return st == "accepted" && (o["again"] as? Int ?? 0) > 0 && now - ((o["accepted"] as? NSNumber)?.doubleValue ?? 0) < 60      // lost on the way, has to be cooked again
        }.compactMap { $0["id"] as? Int }
        if want.isEmpty { return hush() }
        let w = want.map(String.init).joined(separator: " "); if rung != w { rung = w; shell.note("ring \(want.count)") }
        if UIApplication.shared.applicationState == .active, bell?.isPlaying != true { play(bell) }
    }
    private func play(_ p: AVAudioPlayer?) { try? AVAudioSession.sharedInstance().setActive(true); p?.volume = 1; p?.currentTime = 0; p?.play() }
    private func hush() {
        if !rung.isEmpty { rung = ""; shell.note("quiet") }
        if bell?.isPlaying == true { bell?.stop(); try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }
}
