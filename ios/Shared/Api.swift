import Foundation
import WebKit

/// Where our server is. Set when the app is built, see project.yml.
let base = URL(string: Bundle.main.object(forInfoDictionaryKey: "NDBase") as? String ?? "")!
func ours(_ u: URL?) -> Bool { u != nil && u?.scheme == base.scheme && u?.host == base.host && u?.port == base.port }
func say(_ key: String, _ args: CVarArg...) -> String { String(format: NSLocalizedString(key, comment: ""), arguments: args) }

/// Talks to the server with the sign in of the page: the app itself stores no password and no token.
@MainActor final class Api: NSObject, WKHTTPCookieStoreObserver {
    static let it = Api()
    private var cookie = ""
    private let net: URLSession = {
        let c = URLSessionConfiguration.ephemeral; c.httpShouldSetCookies = false; c.timeoutIntervalForRequest = 12; c.waitsForConnectivity = false
        return URLSession(configuration: c, delegate: Still(), delegateQueue: nil)
    }()

    /// Redirects are an answer too (signed out), they are not followed.
    private final class Still: NSObject, URLSessionTaskDelegate {
        func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest: URLRequest, completionHandler done: @escaping (URLRequest?) -> Void) { done(nil) }
    }

    func watch(_ store: WKHTTPCookieStore) { store.add(self); read(store) }
    nonisolated func cookiesDidChange(in store: WKHTTPCookieStore) { Task { @MainActor in read(store) } }
    func read(_ store: WKHTTPCookieStore) {
        store.getAllCookies { all in
            let mine = all.filter { c in base.host == c.domain || base.host?.hasSuffix(c.domain) == true }.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
            Task { @MainActor in self.cookie = mine }
        }
    }

    func request(_ path: String, _ body: [String: Any]? = nil) -> URLRequest {
        var r = URLRequest(url: URL(string: path, relativeTo: base)!); r.setValue("1", forHTTPHeaderField: "X-ND"); if !cookie.isEmpty { r.setValue(cookie, forHTTPHeaderField: "Cookie") }
        if let body { r.httpMethod = "POST"; r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.httpBody = try? JSONSerialization.data(withJSONObject: body) }
        return r
    }
    /// (status, answer). Status 0: no connection.
    func call(_ path: String, _ body: [String: Any]? = nil) async -> (Int, [String: Any]) {
        guard let (d, r) = try? await net.data(for: request(path, body)) else { return (0, [:]) }
        return ((r as? HTTPURLResponse)?.statusCode ?? 0, (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:])
    }
    func file(_ u: URL) async -> (URL, String)? {
        guard ours(u), let (tmp, r) = try? await net.download(for: request(u.absoluteString)), (r as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        let name = (r.suggestedFilename ?? u.lastPathComponent).replacingOccurrences(of: "/", with: "-"), to = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: to)
        guard (try? FileManager.default.moveItem(at: tmp, to: to)) != nil else { return nil }
        return (to, name)
    }
}
