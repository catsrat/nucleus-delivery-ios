import QuickLook
import UIKit
import WebKit

/// Shows our page and nothing else. Payment pages and other websites open in Safari, posters and invoices in the viewer of the phone.
final class Shell: UIViewController, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, QLPreviewControllerDataSource {
    static weak var now: Shell?
    private(set) var web: WKWebView!
    private(set) var work: Work!
    private let broken = UIStackView()
    private var first: String?, file: URL?
#if DEBUG
    private let seen = UILabel()      // what the tests read: the last things the app said or did
#endif

    override func viewDidLoad() {
        super.viewDidLoad(); Shell.now = self; view.backgroundColor = Work.launch; overrideUserInterfaceStyle = .light
        let c = WKWebViewConfiguration(); c.allowsInlineMediaPlayback = true; c.mediaTypesRequiringUserActionForPlayback = []; c.applicationNameForUserAgent = "Version/18.0 Mobile/15E148 Safari/604.1 \(Work.name)/1"
        // the same names as in the Android apps, so the page does not care which phone it runs on
        let offers = Work.offers.map { "\($0): (...a) => p('\($0)', ...a)" }.joined(separator: ", ")
        c.userContentController.addUserScript(WKUserScript(source: "(() => { const p = (n, ...a) => webkit.messageHandlers.nd.postMessage([n, ...a]); window.\(Work.bridge) = { \(offers) }; })()", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        c.userContentController.add(Weak(self), name: "nd")
        web = WKWebView(frame: .zero, configuration: c); web.navigationDelegate = self; web.uiDelegate = self; web.allowsBackForwardNavigationGestures = Work.goesBack; web.scrollView.bounces = false; web.isOpaque = false; web.backgroundColor = .clear; web.scrollView.backgroundColor = .clear
        web.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(web); let g = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([web.topAnchor.constraint(equalTo: g.topAnchor), web.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor), web.leadingAnchor.constraint(equalTo: g.leadingAnchor), web.trailingAnchor.constraint(equalTo: g.trailingAnchor)])
#if DEBUG
        if #available(iOS 16.4, *) { web.isInspectable = true }
        seen.accessibilityIdentifier = "seen"; seen.isAccessibilityElement = true; seen.accessibilityLabel = "-"; seen.backgroundColor = .white; seen.frame = CGRect(x: 0, y: 0, width: 6, height: 6); view.addSubview(seen)
#endif
        noPage(); Api.it.watch(c.websiteDataStore.httpCookieStore); work = Work(self); load(first ?? Work.home)
    }
    override var preferredStatusBarStyle: UIStatusBarStyle { .darkContent }

    /// The colour of the start is over: the page says so, or it is there for a while already.
    func calm() { view.backgroundColor = .white; web.isOpaque = true; web.backgroundColor = .white; web.scrollView.backgroundColor = .white }

    private func load(_ path: String) { if let u = URL(string: path, relativeTo: base)?.absoluteURL, ours(u) { web.load(URLRequest(url: u)) } }
    func open(path: String) {
        guard path.hasPrefix("/"), !path.hasPrefix("//") else { return }
        if web == nil { first = path } else { load(path) }
    }
    func js(_ code: String) { web?.evaluateJavaScript(code) }
    func note(_ text: String) {
#if DEBUG
        seen.accessibilityLabel = String(((seen.accessibilityLabel ?? "") + " | " + text).suffix(1800))
#endif
    }

    // ---- the page asks for something: only our own page may
    private final class Weak: NSObject, WKScriptMessageHandler {
        weak var to: Shell?
        init(_ s: Shell) { to = s }
        func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { to?.userContentController(c, didReceive: m) }
    }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        let o = m.frameInfo.securityOrigin
        guard m.frameInfo.isMainFrame, o.host == base.host, o.protocol == base.scheme, let a = m.body as? [Any], let n = a.first as? String, Work.offers.contains(n) else { return }
        work.asked(n, Array(a.dropFirst()))
    }

    // ---- where links go
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler done: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let u = a.request.url else { return done(.cancel) }
        if a.shouldPerformDownload, ours(u) { save(u); return done(.cancel) }
        if ours(u) || u.absoluteString == "about:blank" || a.targetFrame?.isMainFrame == false { return done(.allow) }
        if ["https", "tel", "mailto"].contains(u.scheme ?? "") { UIApplication.shared.open(u) }
        done(.cancel)
    }
    func webView(_ w: WKWebView, decidePolicyFor r: WKNavigationResponse, decisionHandler done: @escaping (WKNavigationResponsePolicy) -> Void) {
        let attached = ((r.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition") ?? "").hasPrefix("attachment")
        if r.isForMainFrame, attached || !r.canShowMIMEType || r.response.mimeType == "application/pdf", let u = r.response.url { save(u); return done(.cancel) }
        done(.allow)
    }
    /// Links that would open a new window stay in this one.
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures f: WKWindowFeatures) -> WKWebView? {
        if let u = a.request.url { if ours(u) { w.load(a.request) } else if u.scheme == "https" { UIApplication.shared.open(u) } }
        return nil
    }

    // ---- posters, invoices, tables: the viewer of the phone can print, share and save them
    private func save(_ u: URL) {
        Task { @MainActor in
            guard let (f, n) = await Api.it.file(u) else { return }
            file = f; let q = QLPreviewController(); q.dataSource = self; present(q, animated: true); note("file \(n)")
        }
    }
    func numberOfPreviewItems(in c: QLPreviewController) -> Int { file == nil ? 0 : 1 }
    func previewController(_ c: QLPreviewController, previewItemAt i: Int) -> QLPreviewItem { file! as NSURL }

    // ---- no internet when opening
    private func noPage() {
        broken.axis = .vertical; broken.alignment = .center; broken.spacing = 16; broken.isHidden = true; broken.translatesAutoresizingMaskIntoConstraints = false
        let a = UILabel(), b = UILabel(), r = UIButton(configuration: .filled())
        a.text = say("no_page"); a.font = .preferredFont(forTextStyle: .title2); a.textColor = .black; b.text = say("no_page_text"); b.numberOfLines = 0; b.textAlignment = .center; b.textColor = .darkGray
        r.setTitle(say("retry"), for: .normal); r.tintColor = .black; r.addAction(UIAction { [weak self] _ in self?.again() }, for: .touchUpInside)
        [a, b, r].forEach(broken.addArrangedSubview); view.addSubview(broken)
        NSLayoutConstraint.activate([broken.centerYAnchor.constraint(equalTo: view.centerYAnchor), broken.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor), broken.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor)])
    }
    private func again() { if web.url == nil || !ours(web.url) { load(Work.home) } else { web.reload() } }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) {
        let c = (e as NSError).code; if c != NSURLErrorCancelled && c != 102 { calm(); broken.isHidden = false; web.isHidden = true }      // 102: we took the file ourselves
    }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) { broken.isHidden = true; web.isHidden = false; DispatchQueue.main.asyncAfter(deadline: .now() + 5.6) { [weak self] in self?.calm() }; Api.it.read(w.configuration.websiteDataStore.httpCookieStore) }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { again() }      // iOS took the memory of the page: bring it back
}
