import UIKit
import WebKit
import BackgroundTasks
import UserNotifications

// Northlane for iPhone and iPad: shows the portal that is packed inside the app.
// The jobs and accounts live on the Northlane server.
let home = "northlane://app/portal/index.html"
let api = "https://xrstsspzhcfptkxgbxgo.supabase.co", publicKey = "sb_publishable_Cc3rJAiDxasclUUWDEYfmg__NrK954X"
let newsTask = "com.northlanejobs.app.news"

// MARK: the packed files

final class Files: NSObject, WKURLSchemeHandler {
    let root = Bundle.main.resourceURL!.appendingPathComponent("site").standardizedFileURL
    let types = ["html": "text/html; charset=utf-8", "jpg": "image/jpeg", "png": "image/png", "svg": "image/svg+xml", "css": "text/css", "js": "text/javascript", "webmanifest": "application/manifest+json"]
    func webView(_ w: WKWebView, start t: WKURLSchemeTask) {
        guard let u = t.request.url else { return }
        let f = root.appendingPathComponent(u.path).standardizedFileURL
        guard f.path.hasPrefix(root.path + "/"), let d = try? Data(contentsOf: f) else {
            t.didFailWithError(URLError(.fileDoesNotExist)); return
        }
        let h = ["Content-Type": types[f.pathExtension.lowercased()] ?? "application/octet-stream", "Content-Length": String(d.count), "Cache-Control": "no-cache"]
        t.didReceive(HTTPURLResponse(url: u, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: h)!)
        t.didReceive(d); t.didFinish()
    }
    func webView(_ w: WKWebView, stop t: WKURLSchemeTask) {}
}

// MARK: alerts

// The app keeps a key that can only ask the server "when was the newest answer, applicant or job to approve?".
enum News {
    static let d = UserDefaults.standard
    static let kinds: [(id: String, page: String, text: String)] = [
        ("answer", "applications", "An employer has answered your application."),
        ("applicant", "employers", "You have a new applicant."),
        ("review", "desk", "A job is waiting for your approval.")]
    static var key: String? { get { d.string(forKey: "bell") } set { d.set(newValue, forKey: "bell") } }

    static func latest() async -> [String: Double]? {
        guard let k = key, let u = URL(string: api + "/rest/v1/rpc/ring") else { return nil }
        var r = URLRequest(url: u, timeoutInterval: 20); r.httpMethod = "POST"
        r.setValue(publicKey, forHTTPHeaderField: "apikey"); r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["t": k])
        guard let (b, a) = try? await URLSession.shared.data(for: r), (a as? HTTPURLResponse)?.statusCode == 200, key == k else { return nil }
        guard let o = (try? JSONSerialization.jsonObject(with: b, options: .fragmentsAllowed)) as? [String: NSNumber] else { key = nil; return nil } // the server no longer knows the key
        return o.mapValues { $0.doubleValue }
    }
    static func seen(_ n: [String: Double]) { for k in kinds { d.set(max(d.double(forKey: "seen." + k.id), n[k.id] ?? 0), forKey: "seen." + k.id) } }
    static func forget() { key = nil; kinds.forEach { d.removeObject(forKey: "seen." + $0.id) } }

    /// `quietly`: the person is looking at the app, so nothing needs a notice.
    static func check(quietly: Bool) async {
        guard let n = await latest() else { return }
        if !quietly {
            for k in kinds where (n[k.id] ?? 0) > d.double(forKey: "seen." + k.id) {
                let c = UNMutableNotificationContent(); c.title = "Northlane"; c.body = k.text; c.sound = .default; c.userInfo = ["page": k.page]
                try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: k.id, content: c, trigger: nil))
            }
        }
        seen(n)
    }
    static func plan() {
        guard key != nil else { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: newsTask); return }
        let r = BGAppRefreshTaskRequest(identifier: newsTask); r.earliestBeginDate = Date(timeIntervalSinceNow: 30 * 60)
        try? BGTaskScheduler.shared.submit(r)
    }
    static func state() async -> String {
        let s = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        return s == .denied ? "blocked" : key != nil && s != .notDetermined ? "on" : "off"
    }
}

@main final class AppDelegate: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        BGTaskScheduler.shared.register(forTaskWithIdentifier: newsTask, using: nil) { t in
            News.plan()
            let work = Task { await News.check(quietly: false); t.setTaskCompleted(success: !Task.isCancelled) }
            t.expirationHandler = { work.cancel() }
        }
        return true
    }
    func application(_ a: UIApplication, configurationForConnecting s: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let c = UISceneConfiguration(name: "Main", sessionRole: s.role); c.delegateClass = SceneDelegate.self; return c
    }
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        if let p = r.notification.request.content.userInfo["page"] as? String { Portal.open(p) }
        done()
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ s: UIScene, willConnectTo: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let s = s as? UIWindowScene else { return }
        let w = UIWindow(windowScene: s); w.overrideUserInterfaceStyle = .light
        w.rootViewController = Portal(); w.makeKeyAndVisible(); window = w
    }
    func sceneDidBecomeActive(_ s: UIScene) {
        (window?.rootViewController as? Portal)?.tellAlerts()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        Task { await News.check(quietly: true) }
    }
    func sceneDidEnterBackground(_ s: UIScene) {
        let a = UIApplication.shared; var id = UIBackgroundTaskIdentifier.invalid
        let end = { if id != .invalid { a.endBackgroundTask(id); id = .invalid } }
        id = a.beginBackgroundTask(expirationHandler: end)
        News.plan()
        Task { @MainActor in await News.check(quietly: true); end() }
    }
}

// MARK: the portal

final class Portal: UIViewController, WKNavigationDelegate, WKScriptMessageHandler {
    static weak var shown: Portal?
    static var start = ""
    var web: WKWebView!, ready = false, asking = false

    static func open(_ page: String) {
        guard let p = shown, p.ready else { start = page; return }
        p.web.evaluateJavaScript("location.href='\(home)#\(page)'")
    }
    override func viewDidLoad() {
        super.viewDidLoad(); view.backgroundColor = .white
        let c = WKWebViewConfiguration()
        c.setURLSchemeHandler(Files(), forURLScheme: "northlane")
        c.userContentController.add(Weak(self), name: "nl")
        web = WKWebView(frame: .zero, configuration: c)
        web.navigationDelegate = self; web.allowsBackForwardNavigationGestures = true; web.allowsLinkPreview = false
        web.scrollView.keyboardDismissMode = .interactive
        web.scrollView.contentInsetAdjustmentBehavior = .never; web.isOpaque = false; web.backgroundColor = .white
        web.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(web)
        var top = view.safeAreaLayoutGuide.topAnchor
        if #available(iOS 26.0, *) { top = view.layoutGuide(for: .safeArea(cornerAdaptation: .vertical)).topAnchor } // below the iPad window buttons
        NSLayoutConstraint.activate([web.topAnchor.constraint(equalTo: top), web.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                                     web.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor), web.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor)])
        Portal.shown = self
        web.load(URLRequest(url: URL(string: home)!))
    }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        ready = true
        if !Portal.start.isEmpty { let p = Portal.start; Portal.start = ""; Portal.open(p) }
    }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { ready = false; w.reload() }
    // Links to other sites open in the browser.
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler d: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let u = a.request.url else { return d(.cancel) }
        if u.scheme == "northlane" { return d(.allow) }
        if ["https", "mailto", "tel"].contains(u.scheme ?? ""), a.navigationType == .linkActivated { UIApplication.shared.open(u) }
        d(.cancel)
    }
    func tellAlerts() {
        guard !asking else { return } // the permission question is open: the new key is not stored yet
        Task { @MainActor in let k = News.key, s = await News.state(); guard ready, !asking, k == News.key else { return }; _ = try? await web.evaluateJavaScript("window.nlSet&&nlSet('\(s)');0") }
    }
    // What the page may ask the phone to do.
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        guard m.frameInfo.isMainFrame, m.frameInfo.securityOrigin.protocol == "northlane", let b = m.body as? [String: Any], let k = b["k"] as? String else { return }
        switch k {
        case "hello": ready = true; tellAlerts()
        case "copy": if let t = b["text"] as? String { UIPasteboard.general.string = t }
        case "tap": // a light touch under the finger
            if b["s"] as? String == "select" { UISelectionFeedbackGenerator().selectionChanged() } else { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        case "settings": if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
        case "share":
            guard let s = b["url"] as? String, let u = URL(string: s) else { return }
            let v = UIActivityViewController(activityItems: [(b["title"] as? String) ?? "Northlane", u], applicationActivities: nil)
            v.popoverPresentationController?.sourceView = view; v.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 80, width: 1, height: 1)
            present(v, animated: true)
        case "alerts":
            guard b["on"] as? Bool == true, let t = b["t"] as? String else {
                let was = News.key != nil; News.forget(); News.plan(); if was { tellAlerts() }; return
            }
            asking = true
            Task { @MainActor in
                let ok = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
                if ok { News.forget(); News.key = t }
                asking = false
                if ok { await News.check(quietly: true); News.plan() }
                tellAlerts()
            }
        default: break
        }
    }
}

/// The web view keeps its message handler alive; this keeps it from keeping the screen alive too.
final class Weak: NSObject, WKScriptMessageHandler {
    weak var to: Portal?
    init(_ p: Portal) { to = p }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { to?.userContentController(c, didReceive: m) }
}
