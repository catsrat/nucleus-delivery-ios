import CoreLocation
import XCTest

/// The three apps on a virtual iPhone against a server on the same Mac (run.py on port 5130 with sample data, or the stand-in).
final class PhoneTests: XCTestCase {
    private let base = "http://localhost:5130", board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private lazy var office = Who(base, "Nucleus")
    private lazy var kitchen = Who(base, "Saigon Bowl")
    private lazy var guest = Who(base, nil)

    override func setUp() { continueAfterFailure = false; XCUIDevice.shared.orientation = .portrait }

    // ---- our server, as another person
    final class Who {
        private let base: String, net: URLSession
        init(_ b: String, _ pick: String?) {
            base = b; net = URLSession(configuration: .ephemeral); guard let pick else { return }
            let p = (self("/api/dev/people")["people"] as! [[String: Any]]).first { (($0["shop"] as? String) ?? ($0["name"] as! String)).contains(pick) }!; _ = self("/api/dev/enter", ["id": p["id"]!])
        }
        @discardableResult func callAsFunction(_ path: String, _ body: [String: Any]? = nil) -> [String: Any] {
            var r = URLRequest(url: URL(string: base + path)!); r.setValue("1", forHTTPHeaderField: "X-ND")
            if let body { r.httpMethod = "POST"; r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.httpBody = try! JSONSerialization.data(withJSONObject: body) }
            let done = DispatchSemaphore(value: 0); var out: [String: Any] = [:]
            net.dataTask(with: r) { d, _, _ in out = d.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] } ?? [:]; done.signal() }.resume(); _ = done.wait(timeout: .now() + 20); return out
        }
    }
    private func until(_ what: String, _ seconds: Double = 30, _ f: () -> Bool) { let end = Date().addingTimeInterval(seconds); while Date() < end { if f() { return }; Thread.sleep(forTimeInterval: 0.7) }; shot("failed"); XCTFail("did not happen: \(what)") }
    private func shot(_ n: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a) }
    private func seen(_ a: XCUIApplication) -> String { a.descendants(matching: .any)["seen"].firstMatch.label }
    private func button(_ a: XCUIApplication, _ words: String...) -> XCUIElement { a.webViews.buttons.matching(NSPredicate(format: words.map { _ in "label CONTAINS[c] %@" }.joined(separator: " OR "), argumentArray: words)).firstMatch }
    private func tap(_ e: XCUIElement, _ what: String) { XCTAssertTrue(e.waitForExistence(timeout: 30), "no button: \(what)"); if !e.isHittable { e.swipeUp() }; e.tap() }
    private func allow() { for t in ["Allow While Using App", "Allow", "Beim Verwenden der App erlauben", "Erlauben"] { let b = board.alerts.buttons[t]; if b.waitForExistence(timeout: t.hasSuffix("App") ? 8 : 2) { b.tap() } } }
    private func order(_ pickup: Bool, _ dish: Int = 1) -> String {
        let m = guest("/api/shop/saigon-bowl"), d = (m["dishes"] as! [[String: Any]])[dish]; var o: [String: Any] = ["shop": "saigon-bowl", "key": UUID().uuidString, "items": [["id": d["id"]!, "n": 2]], "name": "Mia Geheim", "phone": "0691234567", "email": "mia@example.com", "tip": 0]
        if pickup { o["pickup"] = true } else { o["street"] = "Eschersheimer Landstraße 60"; o["zip"] = "60322" }
        let t = guest("/api/orders", o)["token"] as! String; guest("/api/orders/\(t)/test-payment", ["ok": true]); return t
    }
    /// A message at the top of the screen, whatever kind of thing iOS makes of it.
    private func message(_ en: String, _ de: String) -> XCUIElement { board.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@ OR label CONTAINS[c] %@", en, de)).firstMatch }
    private func pocket(_ a: XCUIApplication) { until("app put away", 40) { XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 1.5); return a.state != .runningForeground } }
    private func first(_ status: String) -> Int { (kitchen("/api/r/live")["orders"] as? [[String: Any]] ?? []).first { $0["status"] as? String == status }?["id"] as? Int ?? 0 }
    private func lena() -> [String: Any] { (office("/api/o/track")["drivers"] as? [[String: Any]] ?? []).first { ($0["name"] as! String).hasPrefix("Lena") } ?? [:] }
    private func at(_ lat: Double, _ lon: Double) { XCUIDevice.shared.location = XCUILocation(location: CLLocation(coordinate: .init(latitude: lat, longitude: lon), altitude: 100, horizontalAccuracy: 6, verticalAccuracy: 6, timestamp: Date())) }

    /// The map in our app and in Safari on the same virtual phone. Where Safari cannot draw it either, the virtual phone is to blame and not the app.
    private func mapIn(_ a: XCUIApplication, _ name: String) -> Bool {
        let done = a.webViews.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Map drawn' OR label BEGINSWITH 'Map failed'")).firstMatch; let came = done.waitForExistence(timeout: 70); shot(name)
        print("SAID", name, a.webViews.staticTexts.allElementsBoundByIndex.prefix(8).map(\.label).joined(separator: " | ")); return came && done.label.hasPrefix("Map drawn")
    }
    func test0Map() throws {
        guard guest("/health")["stand_in"] != nil else { throw XCTSkip() }
        let s = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari"); s.launch(); s.open(URL(string: base + "/")!); let safari = mapIn(s, "m1_safari"); s.terminate()
        let a = XCUIApplication(bundleIdentifier: "app.nucleustech.delivery.guest"); a.launch(); let app = mapIn(a, "m2_app"); a.terminate(); print("SAID map in Safari:", safari, "map in our app:", app)
        XCTAssertTrue(app || !safari, "Safari draws the map, our app does not")
    }

    func test1Driver() {
        at(50.1205, 8.6810); let a = XCUIApplication(bundleIdentifier: "app.nucleustech.delivery.driver"); a.launch(); tap(button(a, "Lena"), "sign in"); shot("d1")
        tap(button(a, "Start shift", "Schicht starten"), "start"); allow(); until("shift on the server") { !(lena()["start"] is NSNull) && lena()["start"] != nil }; until("position arrives") { at(50.12051, 8.6810); return abs((lena()["lat"] as? Double ?? 0) - 50.1205) < 0.0004 }; allow(); shot("d2")
        // in the pocket: the app is not in front any more
        pocket(a); Thread.sleep(forTimeInterval: 12); until("position goes on in the background", 40) { at(50.1212, 8.6811); return abs((lena()["lat"] as? Double ?? 0) - 50.1212) < 0.0004 }
        let t = order(false); let i = first("placed"); kitchen("/api/r/orders/\(i)/accept", ["minutes": 10]); kitchen("/api/r/orders/\(i)/ready", [:])
        let note = message("New delivery", "Neue Lieferung"); until("rings in the background", 45) { at(50.1212, 8.6811 + Double.random(in: 0...0.00002)); return note.exists }; shot("d3"); XCTAssertFalse(note.label.contains("Geheim") || note.label.contains("Eschersheimer"), "guest on the locked screen")
        // opened, not answered, put away again: it has to go on ringing
        a.activate(); XCTAssertTrue(button(a, "Take it", "Übernehmen").waitForExistence(timeout: 30)); Thread.sleep(forTimeInterval: 6); pocket(a); until("rings again when put away without an answer", 25) { at(50.1212, 8.6811 + Double.random(in: 0...0.00002)); return note.exists }
        a.activate(); tap(button(a, "Take it", "Übernehmen"), "take it"); until("taken") { (lena()["trip"] as? [String: Any])?["trip"] as? String == "to_restaurant" }; until("says where to") { seen(a).contains("Saigon Bowl") }; shot("d4"); tap(button(a, "I have it", "Ich habe es"), "pick up"); until("picked up") { (lena()["trip"] as? [String: Any])?["trip"] as? String == "to_guest" }
        _ = a.webViews.staticTexts["Map drawn"].waitForExistence(timeout: 15); shot("d4_map")
        // ride along the way and listen, in the pocket again
        let me = Who(base, "Lena"), way = (me("/api/d/state")["trip"] as? [String: Any])?["way"] as? [String: Any], path = (way?["path"] as? [[NSNumber]] ?? []).map { $0.map(\.doubleValue) }; XCTAssertGreaterThan(path.count, 5); pocket(a)
        for (p, q) in zip(path, path.dropFirst()) { let m = max(1, Int(hypot((p[1] - q[1]) * 111195, (p[0] - q[0]) * 71265) / 22)); for k in 1...m { at(p[1] + (q[1] - p[1]) * Double(k) / Double(m), p[0] + (q[0] - p[0]) * Double(k) / Double(m)); Thread.sleep(forTimeInterval: 1) } }
        Thread.sleep(forTimeInterval: 4); a.activate(); let s = seen(a); print("SAID", s); XCTAssertTrue(s.contains("say Now") || s.contains("say Jetzt"), s); XCTAssertTrue(s.contains("You have arrived") || s.contains("Du bist da"), s); XCTAssertFalse(s.contains("Geheim")); shot("d5")
        tap(button(a, "at the door", "an der Tür"), "door"); let code = guest("/api/orders/\(t)")["handover"] as! String, f = a.webViews.textFields.firstMatch; XCTAssertTrue(f.waitForExistence(timeout: 15)); f.tap(); f.typeText(code); tap(button(a, "Delivered", "Geliefert"), "delivered"); until("delivered") { guest("/api/orders/\(t)")["status"] as? String == "delivered" }
        let id = lena()["id"] as! Int; office("/api/o/people/\(id)/stopshift", [:]); until("office ends the shift: app stops by itself", 30) { seen(a).contains("shift off") }; shot("d6"); a.terminate()
    }

    func test2Restaurant() {
        let a = XCUIApplication(bundleIdentifier: "app.nucleustech.delivery.restaurant"); a.launch(); tap(button(a, "Saigon Bowl"), "sign in"); allow(); until("ready for orders") { seen(a).contains("kitchen on") }; shot("k1")
        _ = order(true); until("rings") { seen(a).contains("ring 1") }; shot("k2"); tap(button(a, "Accept", "Annehmen"), "accept"); until("quiet once accepted", 8) { seen(a).hasSuffix("quiet") }
        _ = order(true); until("rings again") { seen(a).hasSuffix("ring 1") }; let j = first("placed"); kitchen("/api/r/orders/\(j)/reject", ["reason": "busy"]); until("answered somewhere else: quiet", 15) { seen(a).hasSuffix("quiet") }
        pocket(a); let note = message("Orders do not ring", "klingeln nicht"); until("says that it has to stay open", 20) { note.exists }; shot("k3")
        _ = order(true); a.activate(); until("rings when opened again", 15) { seen(a).hasSuffix("ring 1") }; kitchen("/api/r/orders/\(first("placed"))/reject", ["reason": "busy"])
        a.terminate(); a.launch(); until("still signed in after a restart") { seen(a).contains("kitchen on") }
    }

    func test3Guest() {
        let a = XCUIApplication(bundleIdentifier: "app.nucleustech.delivery.guest"); a.launch(); XCTAssertTrue(a.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'Frankfurt'")).firstMatch.waitForExistence(timeout: 30)); shot("g1")
        let t = order(true)
        a.open(URL(string: "nucleus-delivery://o/\(t)")!); for b in ["Open", "Öffnen"] where board.buttons[b].waitForExistence(timeout: 2) { board.buttons[b].tap() }
        XCTAssertTrue(a.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'Waiting for the restaurant' OR label CONTAINS[c] 'Warten auf das Restaurant'")).firstMatch.waitForExistence(timeout: 20), "link from the payment page"); until("follows the order") { seen(a).contains("follow") }; shot("g2")
        kitchen("/api/r/orders/\(first("placed"))/accept", ["minutes": 10]); XCTAssertTrue(a.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'being cooked' OR label CONTAINS[c] 'wird gekocht'")).firstMatch.waitForExistence(timeout: 20)); shot("g3")
        a.open(URL(string: "nucleus-delivery://o/..%2Foffice")!); for b in ["Open", "Öffnen"] where board.buttons[b].waitForExistence(timeout: 2) { board.buttons[b].tap() }
        XCTAssertTrue(a.webViews.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'Frankfurt' OR label CONTAINS[c] 'being cooked'")).firstMatch.waitForExistence(timeout: 30), "a made-up link leads nowhere else")
    }
}
