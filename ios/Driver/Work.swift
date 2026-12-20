import AVFoundation
import CoreLocation
import UIKit
import UserNotifications

/// Driver app. Only during a shift: sends the position, rings when a delivery is offered and says the turns, also with the phone in the pocket.
/// iOS lets an app go on in the background as long as it uses the location, and shows that at the top of the screen. The server decides whether the shift is running.
@MainActor final class Work: NSObject, CLLocationManagerDelegate, AVSpeechSynthesizerDelegate {
    static let name = "NucleusDriver", bridge = "NDApp", home = "/driver", offers = ["start", "stop", "voice"], goesBack = false
    static let launch: UIColor = .white      // until the page is there
    static func link(_ u: URL) -> String? { nil }

    private unowned let shell: Shell
    private let places = CLLocationManager(), guide = Guide(), voice = AVSpeechSynthesizer()
    private var wanted = false, on = false, last: CLLocation?, sent = Date.distantPast, rung = 0, loud = false, loop: Task<Void, Never>?
    private var talks = true, german = Locale.preferredLanguages.first?.hasPrefix("de") == true
    private static let bells = (0..<5).map { "offer\($0)" }

    init(_ s: Shell) {
        shell = s; super.init(); places.delegate = self; voice.delegate = self
        places.desiredAccuracy = kCLLocationAccuracyBestForNavigation; places.activityType = .otherNavigation; places.pausesLocationUpdatesAutomatically = false
    }
    func asked(_ n: String, _ a: [Any]) {
        switch n {
        case "start": wanted = true; begin()
        case "voice": talks = a.first as? Bool ?? true; german = a.dropFirst().first as? String == "de"; if !talks { voice.stopSpeaking(at: .immediate) }
        default: wanted = false; end()
        }
    }
    func shown() { Push.clear(Work.bells); loud = false; if wanted { begin() } }
    func hidden() { if on { Task { await look() } } }      // put away without an answer: an offer that still stands has to ring now

    private func page(_ state: String, _ l: CLLocation? = nil) { shell.js(String(format: "window.ndGps&&ndGps('%@',%.6f,%.6f)", locale: Locale(identifier: "en_US_POSIX"), state, l?.coordinate.latitude ?? 0, l?.coordinate.longitude ?? 0)) }

    private func begin() {
        switch places.authorizationStatus {
        case .notDetermined: places.requestWhenInUseAuthorization(); return
        case .denied, .restricted: page("no"); return
        default: break
        }
        if places.accuracyAuthorization == .reducedAccuracy { places.requestTemporaryFullAccuracyAuthorization(withPurposeKey: "Shift") }
        if on { return }
        on = true; page("ask"); places.allowsBackgroundLocationUpdates = true; places.showsBackgroundLocationIndicator = true; places.startUpdatingLocation(); shell.note("shift on")
        Task { _ = await Push.allowed() }
        loop = Task { while !Task.isCancelled { await look(); try? await Task.sleep(nanoseconds: 5_000_000_000) } }
    }
    private func end() {
        if !on { return }
        on = false; loop?.cancel(); places.stopUpdatingLocation(); places.allowsBackgroundLocationUpdates = false; last = nil; guide.stop(); quiet(); shell.note("shift off")
    }

    // ---- position
    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) { Task { @MainActor in if wanted { begin() } } }
    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError e: Error) { Task { @MainActor in page("weak") } }
    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations ls: [CLLocation]) {
        guard let l = ls.last, l.horizontalAccuracy >= 0, l.horizontalAccuracy < 150 else { return }
        Task { @MainActor in
            guard on else { return }
            last = l; page("ok", l); speak(l); if Date().timeIntervalSince(sent) >= 4 { await send() }
        }
    }
    private func send() async {
        guard let l = last else { return }
        sent = Date(); let (c, j) = await Api.it.call("/api/d/here", ["lat": l.coordinate.latitude, "lon": l.coordinate.longitude])
        if c == 400, j["error"] as? String == "bad_position" { page("away") }
    }

    // ---- what does the server say?
    private func look() async {
        let (c, j) = await Api.it.call("/api/d/state"); guard on else { return }
        if [301, 302, 401, 403].contains(c) { Push.local("out", say("app"), say("signed_out"), sound: .default); wanted = false; return end() }
        guard c == 200 else { return }      // no network: the next look tries again
        if j["shift"] == nil || j["shift"] is NSNull {      // over: ended by the driver, the office or, when nobody was there, by the server
            if let why = j["why"] as? String, why != "time" { Push.local("out", say("ask_ended"), say("ask_ended_text"), sound: .default) }
            wanted = false; return end()
        }
        let t = j["trip"] as? [String: Any], step = t?["trip"] as? String ?? "", shop = (t?["shop"] as? [String: Any])?["name"] as? String ?? "", id = t?["id"] as? Int ?? 0
        let ask = (j["ask"] as? [String: Any])?["kind"] as? String ?? ""
        if step == "offered" { ring(id, say("offer"), say("offer_text", shop)) }
        else if let n = ["there": -1, "stuck": -2, "away": -3][ask] { ring(n, say("ask_" + ask), say("ask_" + ask + "_text")) }
        else { quiet() }
        if step == "to_restaurant" || step == "to_guest" {
            if let w = t?["way"] as? [String: Any], let p = w["path"] as? [[NSNumber]], let q = w["steps"] as? [[String: Any]] {
                let steps = q.map { Guide.Step(at: ($0["d"] as? NSNumber)?.doubleValue ?? 0, de: $0["de"] as? String ?? "", en: $0["en"] as? String ?? "") }
                guide.take("\(id)\(step)", p.map { $0.map(\.doubleValue) }, steps, step == "to_restaurant" ? shop : t?["street"] as? String ?? ""); if let l = last { speak(l) }
            }
        } else { guide.stop() }
        if let l = last, Date().timeIntervalSince(sent) > 60, Date().timeIntervalSince(l.timestamp) < 600 { await send() }      // standing still inside a building: still here
    }
    /// No name and no address of the guest: it can be read on the locked screen.
    private func ring(_ id: Int, _ title: String, _ text: String) {
        if rung != id { rung = id; loud = false; shell.note("ring") }
        if loud || UIApplication.shared.applicationState == .active { return }      // the open page rings by itself
        loud = true
        for (i, b) in Work.bells.enumerated() { Push.local(b, title, text, sound: UNNotificationSound(named: UNNotificationSoundName("ring.wav")), after: 0.1 + Double(i) * 9, urgent: true) }
    }
    private func quiet() { if rung != 0 { rung = 0; loud = false; Push.clear(Work.bells) } }

    // ---- the voice: street names only, never the guest's name. Music becomes quieter for a moment.
    private func speak(_ l: CLLocation) {
        guard guide.move(l.coordinate.latitude, l.coordinate.longitude, l.timestamp.timeIntervalSince1970) else { return }
        for s in guide.say(german) {
            shell.note("say " + s); if !talks { continue }
            let a = AVAudioSession.sharedInstance(); try? a.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers]); try? a.setActive(true)
            let u = AVSpeechUtterance(string: s); u.voice = AVSpeechSynthesisVoice(language: german ? "de-DE" : "en-GB"); voice.speak(u)
        }
    }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        Task { @MainActor in if !voice.isSpeaking { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) } }
    }
}
