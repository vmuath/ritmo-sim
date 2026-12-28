import XCTest

/// Opening the Home Screen app with no connection to the server (tools/net.py), on the live app and on RITMO Dev:
/// soon after the first opening (30 s), and after it has been open for 3 more minutes. No account is used.
final class OfflineTests: SimTestCase {
    var results: [String] = []
    func check(_ name: String, _ ok: Bool, _ info: String = "") {
        let line = "\(ok ? "PASS" : "FAIL") \(name)\(info.isEmpty ? "" : " — \(info)")"
        results.append(line); log("CHECK " + line)
    }
    func net(_ what: String) {
        let s = socket(AF_INET, SOCK_STREAM, 0); defer { close(s) }
        var a = sockaddr_in(); a.sin_family = sa_family_t(AF_INET); a.sin_port = UInt16(8001).bigEndian; a.sin_addr.s_addr = inet_addr("127.0.0.1")
        let ok = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(s, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        guard ok == 0 else { check("connection \(what)", false, "helper not running"); return }
        let q = "GET /\(what) HTTP/1.0\r\n\r\n"; _ = q.withCString { send(s, $0, strlen($0), 0) }
        var out = "", buf = [UInt8](repeating: 0, count: 2048)
        while true { let n = recv(s, &buf, buf.count, 0); if n <= 0 { break }; out += String(decoding: buf[0..<n], as: UTF8.self) }
        guard what == "on" || what == "off" else { log("asked the helper: \(what)"); return }
        check("connection \(what)", out.contains("reachable: True") == (what == "on"))
    }
    /// Closes the app and opens it from its icon; true when RITMO itself shows (not Safari's error page).
    func open(_ icon: String, _ tag: String, wait: UInt32 = 20) -> Bool {
        XCUIDevice.shared.press(.home); sleep(2); net("kill"); sleep(3)
        let i = springboard.icons[icon]
        for _ in 0..<4 where i.exists && !i.isHittable { springboard.swipeLeft(); sleep(1) }
        guard i.exists && i.isHittable else { check("icon \(icon)", false); return false }
        i.tap(); sleep(wait)
        let error = web.staticTexts.matching(NSPredicate(format: "label CONTAINS 'open the page'")).count > 0
        let app = web.descendants(matching: .any).matching(NSPredicate(format: "label == 'Home' OR label == 'Create account' OR label BEGINSWITH 'Add to '")).count > 0
        keep("\(tag)", tree: web)
        return app && !error
    }
    /// What is kept on disk after 15, 60 and 150 s open, then: opening with no connection, twice, and once more after reconnecting.
    func run(_ url: String, _ icon: String, _ text: String, _ tag: String) {
        addToHomeScreen(URL(string: url)!, pageText: text, tag: tag)
        check("\(tag): opens the first time", open(icon, "\(tag)-first", wait: 15)); net("sw")
        sleep(45); net("sw"); keep("\(tag)-after-60s", tree: web); sleep(90); net("sw"); net("log")
        net("off"); check("\(tag): opens with no connection", open(icon, "\(tag)-off")); net("sw"); net("log")
        check("\(tag): opens with no connection again", open(icon, "\(tag)-off-2")); net("on")
        check("\(tag): opens when connected", open(icon, "\(tag)-again")); net("sw"); sleep(20)
        net("off"); check("\(tag): opens with no connection after that", open(icon, "\(tag)-off-3")); net("on")
    }
    func lines(_ tag: String, _ app: XCUIApplication, _ start: String) {
        let q = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", start))
        for i in 0..<min(q.count, 14) { log("\(tag) says: \(q.element(boundBy: i).label)") }
    }
    /// The same question for a tiny page with a service worker of its own: Safari, then its Home Screen app, then with its server stopped.
    func testControl() throws {
        // Safari alone first: what it keeps on disk, asked before the share sheet (which can hang the test on a slow Mac).
        safari.launch(); XCUIDevice.shared.system.open(URL(string: "http://localhost:8000/swcontrol/")!); sleep(25); lines("safari", safari, "SWC"); net("sw")
        addToHomeScreen(URL(string: "http://localhost:8000/swcontrol/")!, pageText: "SW control page", tag: "control")
                _ = open("SW control", "control-first", wait: 15); lines("home screen", web, "SWC")
        _ = open("SW control", "control-second", wait: 10); lines("home screen, second time", web, "SWC"); net("sw")
        net("webstop"); _ = open("SW control", "control-off", wait: 12); lines("home screen, server stopped", web, "SWC")
        check("control page opens with its server stopped", web.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'SWC'")).count > 0); net("webstart")
        // What the real app says about itself: Settings, Help and fixes.
        addToHomeScreen(URL(string: "https://ritmoapp.pages.dev/")!, pageText: "Today", tag: "live")
        check("live: opens", open("RITMO", "live-first", wait: 60))
        for b in ["Me", "Settings", "Help and fixes"] { let e = web.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", b)).firstMatch; log("\(b) there: \(e.waitForExistence(timeout: 5))"); if e.exists { e.tap() }; sleep(3) }
        lines("live help", web, ""); keep("live-help", tree: web); net("sw"); net("log")
        saveLog()
    }
    /// Safari only (no share sheet): does it keep a service worker for the real app, as it does for the control page? Then opened with no connection.
    func testSafari() throws {
        safari.launch()
        for (tag, url, text) in [("control", "http://localhost:8000/swcontrol/", "SWC"), ("live", "https://ritmoapp.pages.dev/", "Today"), ("dev", "https://preview.ritmoapp.pages.dev/", "Create your account")] {
            XCUIDevice.shared.system.open(URL(string: url)!)
            let seen = safari.webViews.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch.waitForExistence(timeout: 90)
            check("\(tag): opens in Safari", seen); sleep(15); net("sw"); if tag != "control" { sleep(45); net("sw") }
        }
        net("off")
        for (tag, url, text) in [("live", "https://ritmoapp.pages.dev/?again=1", "Today"), ("dev", "https://preview.ritmoapp.pages.dev/?again=1", "Create your account")] {
            XCUIDevice.shared.system.open(URL(string: url)!); sleep(20)
            check("\(tag): opens in Safari with no connection", safari.webViews.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", text)).count > 0)
            keep("\(tag)-safari-off", tree: safari)
        }
        net("on"); net("log"); saveLog()
    }
    /// The real files with some headers left out (tools/headers_server.py): which of them stops the service worker?
    func testHeaders() throws {
        safari.launch()
        for v in ["live-none", "live-all", "live-csp", "live-nocsp", "dev-notrusted", "dev-all"] {
            XCUIDevice.shared.system.open(URL(string: "http://localhost:8002/\(v)/status.html")!)
            let done = safari.webViews.staticTexts["SWS finished"].waitForExistence(timeout: 90)
            log("\(v) finished: \(done)"); lines(v, safari, "SWS"); sleep(2)
        }
        net("sw"); saveLog()
    }
    /// Which half fails on iOS 27: the app's own way of registering (localhost), or the https address (a plain page that registers)?
    func testWhere() throws {
        safari.launch()
        func page(_ tag: String, _ url: String, _ wait: UInt32 = 0) {
            XCUIDevice.shared.system.open(URL(string: url)!)
            if wait > 0 { sleep(wait); return }
            log("\(tag) finished: \(safari.webViews.staticTexts["SWS finished"].waitForExistence(timeout: 90))"); lines(tag, safari, "SWS"); sleep(2)
        }
        page("plain page", "http://localhost:8002/plain/swcheck.html")
        page("app with the fix", "http://localhost:8002/dev-all/", 50); page("app with the fix", "http://localhost:8002/dev-all/swcheck.html?look")
        page("https app with the fix", "https://preview.ritmoapp.pages.dev/", 50); page("https app with the fix", "https://preview.ritmoapp.pages.dev/swcheck.html?look")
        net("off"); page("https app with the fix, no connection", "https://preview.ritmoapp.pages.dev/?again=1", 15)
        check("RITMO Dev opens with no connection", safari.webViews.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Create your account'")).count > 0); net("on")
        page("page that asks for an update at once", "http://localhost:8002/asks-at-once/swcheck.html?update=1")
        page("page that asks after 1.5 s", "http://localhost:8002/asks-early/swcheck.html?update=1500")
        page("live app", "http://localhost:8002/live-all/", 50); page("live app", "http://localhost:8002/live-all/swcheck.html?look")
        saveLog()
    }
    func testOffline() throws {
        run("https://ritmoapp.pages.dev/", "RITMO", "Today", "live")
        run("https://preview.ritmoapp.pages.dev/", "RITMO Dev", "Create your account", "dev")
        let a = XCTAttachment(string: results.joined(separator: "\n")); a.name = "zz-results.txt"; a.lifetime = .keepAlways; add(a)
        saveLog()
    }
}
