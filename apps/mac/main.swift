import Cocoa
import WebKit

// Northlane for Mac: shows the portal that is packed inside the app.
// The jobs and accounts live on the Northlane server.
let home = URL(string: "northlane://app/portal/index.html")!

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

final class App: NSObject, NSApplicationDelegate, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    var win: NSWindow!, web: WKWebView!
    func applicationDidFinishLaunching(_ n: Notification) {
        let c = WKWebViewConfiguration()
        c.setURLSchemeHandler(Files(), forURLScheme: "northlane")
        c.userContentController.add(self, name: "nl")
        web = WKWebView(frame: .zero, configuration: c)
        web.navigationDelegate = self; web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1240, height: 820), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        win.title = "Northlane"; win.minSize = NSSize(width: 380, height: 560)
        win.contentView = web; win.center(); win.setFrameAutosaveName("main"); win.isReleasedWhenClosed = false
        menu(); web.load(URLRequest(url: home)); win.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows v: Bool) -> Bool { win.makeKeyAndOrderFront(nil); return true }
    // Links to other sites open in the normal browser.
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler d: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let u = a.request.url else { return d(.cancel) }
        if u.scheme == "northlane" { return d(.allow) }
        if u.scheme == "https" || u.scheme == "mailto", a.navigationType == .linkActivated || a.targetFrame == nil { NSWorkspace.shared.open(u) }
        d(.cancel)
    }
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures f: WKWindowFeatures) -> WKWebView? { nil }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { w.reload() }
    // The page asks the Mac to copy a link.
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        guard m.frameInfo.isMainFrame, let b = m.body as? [String: Any], b["k"] as? String == "copy", let t = b["text"] as? String else { return }
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(t, forType: .string)
    }
    @objc func go(_ s: NSMenuItem) { web.load(URLRequest(url: URL(string: home.absoluteString + "#" + (s.representedObject as! String))!)) }
    @objc func back() { web.goBack() }
    @objc func fwd() { web.goForward() }
    @objc func again() { web.reload() }
    func menu() {
        let bar = NSMenu()
        func add(_ t: String, _ items: [NSMenuItem]) { let i = NSMenuItem(), m = NSMenu(title: t); items.forEach(m.addItem); i.submenu = m; bar.addItem(i) }
        func it(_ t: String, _ a: Selector?, _ k: String = "", _ mine: Bool = false) -> NSMenuItem { let i = NSMenuItem(title: t, action: a, keyEquivalent: k); if mine { i.target = self }; return i }
        func page(_ t: String, _ p: String, _ k: String) -> NSMenuItem { let i = it(t, #selector(go(_:)), k, true); i.representedObject = p; return i }
        add("Northlane", [it("About Northlane", #selector(NSApplication.orderFrontStandardAboutPanel(_:))), .separator(), it("Hide Northlane", #selector(NSApplication.hide(_:)), "h"), it("Quit Northlane", #selector(NSApplication.terminate(_:)), "q")])
        add("Edit", [it("Undo", Selector(("undo:")), "z"), it("Redo", Selector(("redo:")), "Z"), .separator(), it("Cut", #selector(NSText.cut(_:)), "x"), it("Copy", #selector(NSText.copy(_:)), "c"), it("Paste", #selector(NSText.paste(_:)), "v"), it("Select All", #selector(NSText.selectAll(_:)), "a")])
        add("Go", [page("Find Jobs", "jobs", "1"), page("My Applications", "applications", "2"), page("My Jobs", "employers", "3"), page("My Account", "account", "4"), .separator(), it("Back", #selector(back), "[", true), it("Forward", #selector(fwd), "]", true), it("Reload", #selector(again), "r", true)])
        let w = [it("Close", #selector(NSWindow.performClose(_:)), "w"), it("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"), it("Zoom", #selector(NSWindow.performZoom(_:)))]
        add("Window", w); NSApp.mainMenu = bar; NSApp.windowsMenu = bar.items.last?.submenu
    }
}
let app = NSApplication.shared, me = App()
app.delegate = me; app.setActivationPolicy(.regular); app.run()
