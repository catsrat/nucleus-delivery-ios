import Foundation

/// Turn by turn: where on the way, what comes next, what is said and when. The same rules as static/js/guide.js and Guide.java, for the time when the screen is off.
/// Nothing from the iPhone in here, so it can be tested alone (tests/guide_gold.mjs).
final class Guide {
    struct Step { let at: Double, de: String, en: String }
    private struct Spot { var d = 0.0, at = 0.0, cost = 0.0 }
    private static let R = 111195.0, K = 0.6409

    private(set) var leg = ""
    private var name = "", way: [[Double]] = [], along: [Double] = [], steps: [Step] = [], maybe: [Spot]?, said = Set<String>()
    private var done = 0.0, speed = 4.5, top = 4.5, gap = 0.0, last: (lon: Double, lat: Double, t: Double)?, left = 0.0, to = 0.0, off = 0, again = false, away = false, next: Step?, then: Step?

    private static func dist(_ a: [Double], _ b: [Double]) -> Double { let x = (a[0] - b[0]) * R * K, y = (a[1] - b[1]) * R; return (x * x + y * y).squareRoot() }

    /// A fresh way for the same ride is only taken when the rider has left the old one.
    func take(_ leg: String, _ path: [[Double]], _ steps: [Step], _ name: String) {
        let fresh = leg != self.leg
        if path.count < 2 || (!fresh && off < 2) { return }
        self.leg = leg; self.name = name; way = path; self.steps = steps; along = [0]
        for i in 1..<path.count { along.append(along[i - 1] + Guide.dist(path[i - 1], path[i])) }
        done = 0; maybe = nil; off = 0; said = fresh ? [] : ["start"]; again = !fresh
        if fresh { last = nil; speed = 4.5; top = 4.5; gap = 0 }
    }
    func stop() { leg = ""; way = [] }

    @discardableResult func move(_ lat: Double, _ lon: Double, _ t: Double) -> Bool {
        if way.isEmpty { return false }
        let p = [lon, lat], fresh = last == nil || t > last!.t, K = Guide.K
        if let l = last, t > l.t { let v = Guide.dist([l.lon, l.lat], p) / (t - l.t); if v < 15 { speed = speed * 0.7 + v * 0.3 }; gap = min(10, max(t - l.t, gap * 0.6)); top = max(speed, top * 0.93) }
        var near: [Spot] = []
        for i in 0..<(way.count - 1) {
            let a = way[i], b = way[i + 1], x = (b[0] - a[0]) * K, y = b[1] - a[1], l = x * x + y * y
            let k = l > 0 ? max(0, min(1, ((lon - a[0]) * K * x + (lat - a[1]) * y) / l)) : 0, q = [a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k]
            near.append(Spot(d: Guide.dist(p, q), at: along[i] + Guide.dist(a, q)))
        }
        near = Guide.sorted(near) { $0.d }
        let closest = near[0].d; var some: [Spot] = []
        for c in near { if some.count > 7 || c.d > closest + 45 { break }; if !some.contains(where: { abs($0.at - c.at) < 14 }) { some.append(c) } }
        let step = last.map { min(60, max(0, t - $0.t)) * speed } ?? 0, old = maybe ?? [Spot()]
        for i in some.indices { let c = some[i]; some[i].cost = old.map { $0.cost + min(8, abs(c.at - $0.at - step) / 14) }.min()! + min(6, (c.d / 13) * (c.d / 13) / 2) }
        some = Guide.sorted(some) { $0.cost }
        let best = some[0].cost; for i in some.indices { some[i].cost -= best }
        if fresh { maybe = Array(some.prefix(5)); off = closest > 38 ? off + 1 : 0; last = (lon, lat, t) }
        away = closest > 38; if !away { done = some[0].at }
        left = max(0, along.last! - done); next = nil; then = nil
        if let k = steps.firstIndex(where: { $0.at > done + 4 }) { next = steps[k]; if k + 1 < steps.count, steps[k + 1].at - steps[k].at < 45 { then = steps[k + 1] } }
        to = next.map { $0.at - done } ?? left
        return true
    }
    /// Keeps the order of equal ones, like the other two languages.
    private static func sorted(_ a: [Spot], _ by: (Spot) -> Double) -> [Spot] { a.enumerated().sorted { by($0.element) != by($1.element) ? by($0.element) < by($1.element) : $0.offset < $1.offset }.map { $0.element } }

    private static func whole(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }
    private static func round(_ m: Double) -> Int { m < 100 ? max(10, whole(m / 10) * 10) : m < 1000 ? whole(m / 50) * 50 : whole(m / 100) * 100 }
    private static func km(_ m: Double, _ de: Bool) -> String { let r = round(m) / 100, s = r % 10 == 0 ? "\(r / 10)" : "\(r / 10).\(r % 10)"; return de ? s.replacingOccurrences(of: ".", with: ",") : s }

    /// The sentences for this moment, each only once.
    func say(_ de: Bool) -> [String] {
        var out: [String] = []
        if way.isEmpty || last == nil || away { return out }
        if again { again = false; out.append(de ? "Neue Route." : "New route.") }
        if said.insert("start").inserted {
            let far = left < 975 ? "\(Guide.round(left)) \(de ? "Meter" : "metres")" : "\(Guide.km(left, de)) \(de ? "Kilometer" : "kilometres")"
            out.append(de ? "Los geht's, \(far) bis \(name)." : "Let's go, \(far) to \(name).")
        }
        if left < 25 { if said.insert("there").inserted { out.append(de ? "Du bist da." : "You have arrived.") }; return out }
        guard let n = next else { return out }
        let key = "\(Guide.whole(n.at))", text = de ? n.de : n.en, near = max(28, speed * 6.5, gap > 2 ? top * (gap + 2.5) + 10 : 0)
        if to <= near {
            said.insert("far" + key)
            if said.insert("near" + key).inserted {
                let more = then.map { (de ? ", und gleich danach " : ", and right after that ") + (de ? $0.de : $0.en).components(separatedBy: ",")[0] } ?? ""
                let when = to > 60 ? "In \(Guide.round(to)) \(de ? "Metern" : "metres")" : de ? "Jetzt" : "Now"; out.append("\(when) \(text)\(more).")
            }
            if let t = then { said.insert("far\(Guide.whole(t.at))") }
        } else if to <= 230, to > near + 35, said.insert("far" + key).inserted { out.append("In \(Guide.round(to)) \(de ? "Metern" : "metres") \(text).") }
        return out
    }
}
