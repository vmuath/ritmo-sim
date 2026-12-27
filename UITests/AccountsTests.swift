import XCTest

/// Accounts on RITMO Dev, as a Home Screen app on a simulated iPhone, with a throwaway account that is deleted after the
/// run (another device made it and approves this one):
/// 1. sign in with email and password; the diary made on the other device arrives; log a food; Settings says Synced;
/// 2. connection cut (tools/net.py): log a food, close the app, open it still offline; connection back: Synced;
/// 3. close the app; while it is closed the sign-in is made a day older on the server; open it: still signed in, syncs.
final class AccountsTests: SimTestCase {
    let url = URL(string: "https://preview.ritmoapp.pages.dev/")!
    let email = "ritmo-check@example.com", password = "Sim-e5319a4f341ffaaf86"
    var results: [String] = []

    func check(_ name: String, _ ok: Bool, _ info: String = "") {
        let line = "\(ok ? "PASS" : "FAIL") \(name)\(info.isEmpty ? "" : " — \(info)")"
        results.append(line); log("CHECK " + line)
    }
    func find(_ q: XCUIElementQuery, _ format: String, _ timeout: TimeInterval) -> XCUIElement? {
        let m = q.matching(NSPredicate(format: format)); let end = Date().addingTimeInterval(timeout)
        repeat { if let e = m.allElementsBoundByIndex.first(where: { $0.exists && $0.frame.height > 4 }) { return e }; usleep(250_000) } while Date() < end
        return nil
    }
    func text(_ format: String, _ timeout: TimeInterval = 6) -> XCUIElement? { find(web.descendants(matching: .any), format, timeout) }
    func button(_ format: String, _ timeout: TimeInterval = 6) -> XCUIElement? { find(web.buttons, format, timeout) }

    /// The Mac's helper that cuts the connection (plain socket: the test bundle may not load http pages).
    func net(_ what: String) {
        let s = socket(AF_INET, SOCK_STREAM, 0); defer { close(s) }
        var a = sockaddr_in(); a.sin_family = sa_family_t(AF_INET); a.sin_port = UInt16(8001).bigEndian; a.sin_addr.s_addr = inet_addr("127.0.0.1")
        let ok = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(s, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        guard ok == 0 else { check("connection \(what)", false, "helper not running"); return }
        let q = "GET /\(what) HTTP/1.0\r\n\r\n"; _ = q.withCString { send(s, $0, strlen($0), 0) }
        var out = "", buf = [UInt8](repeating: 0, count: 2048)
        while true { let n = recv(s, &buf, buf.count, 0); if n <= 0 { break }; out += String(decoding: buf[0..<n], as: UTF8.self) }
        let reachable = out.contains("reachable: True")
        check("connection \(what)", reachable == (what == "on"), "server reachable from the Mac: \(reachable)")
    }

    func log(food: String, meal: String) {
        guard let add = button("label BEGINSWITH 'Add to \(meal)' OR (label BEGINSWITH '\(meal)' AND label CONTAINS 'Add more')", 10) else { check("open \(meal)", false); keep("no-\(meal)", tree: web); return }
        add.tap(); sleep(2)
        let box = web.searchFields.firstMatch.waitForExistence(timeout: 4) ? web.searchFields.firstMatch : web.textFields.firstMatch
        box.tap(); sleep(1); web.typeText("1 \(food)"); sleep(2); keep("typed-\(food)"); web.typeText("\n"); sleep(3)
        check("logged \(food)", text("label CONTAINS[c] '\(food)'", 4) != nil); keep("logged-\(food)", tree: web)
    }

    /// Me → Settings: what the account card says, waiting for `want`; then back Home.
    @discardableResult
    func settings(_ tag: String, want: String, _ timeout: TimeInterval) -> String {
        button("label == 'Me'")?.tap(); sleep(2)
        button("label == 'Settings'")?.tap(); sleep(2)
        let hit = text("label CONTAINS '\(want)'", timeout)
        keep("settings-\(tag)", tree: web)
        let says = hit?.label ?? text("label CONTAINS 'Sync' OR label CONTAINS 'Offline' OR label CONTAINS 'Signed out' OR label CONTAINS 'Sign in'", 2)?.label ?? "nothing about syncing"
        check("Settings says \(want) (\(tag))", hit != nil, says.replacingOccurrences(of: email, with: "account"))
        button("label == 'Home'")?.tap(); sleep(2)
        return says
    }

    func relaunch(_ tag: String) -> Bool { web.terminate(); sleep(3); let ok = openIcon("RITMO Dev", tag: tag); sleep(3); return ok }

    func testAccounts() throws {
        addToHomeScreen(url, pageText: "Create your account", tag: "safari")
        guard openIcon("RITMO Dev", tag: "first") else { check("RITMO icon", false); finish(); return }
        sleep(3)

        // 1. Sign in; the other device approves.
        button("label == 'Sign in'")?.tap(); sleep(2)
        keep("sign-in-page", tree: web)
        guard let mail = find(web.textFields, "label == 'Email'", 5), let pass = find(web.secureTextFields, "label == 'Password'", 5) else { check("sign-in fields", false); finish(); return }
        mail.tap(); sleep(1); web.typeText(email); pass.tap(); sleep(1); web.typeText(password); sleep(1); keep("filled")
        web.typeText("\n"); sleep(3); keep("submitted", tree: web)
        for app in [springboard, web] { if let e = find(app.buttons, "label == 'Not Now'", 2) { log("dismiss Not Now"); e.tap() } }
        if text("label CONTAINS 'Confirm it'", 2) == nil, let b = button("label == 'Sign in'", 1) { b.tap(); sleep(3); keep("submitted-2", tree: web) }
        check("a new device needs a second step", text("label CONTAINS 'Confirm it'", 6) != nil)
        let step = text("label CONTAINS 'Log in faster' OR label CONTAINS 'Your diary is'", 180)
        check("approved on the other device", step != nil); keep("approved", tree: web)
        if let no = button("label == 'Not now'", 3) { no.tap(); sleep(2) }
        check("the diary comes down", text("label CONTAINS 'Your diary is'", 40) != nil); keep("set-up", tree: web)
        button("label == 'Continue'")?.tap(); sleep(3)
        check("food from the other device is here", text("label CONTAINS[c] 'egg'", 10) != nil); keep("home", tree: web)
        log(food: "apple", meal: "Dinner")
        settings("online", want: "Synced", 30)

        // 2. No connection.
        net("off")
        log(food: "banana", meal: "Dinner")
        settings("no-connection", want: "waiting", 25)
        check("opens with no connection", relaunch("offline-open"))
        check("the offline food is still here", text("label CONTAINS[c] 'banana'", 8) != nil); keep("offline-home", tree: web)
        net("on")
        settings("connection-back", want: "Synced", 90)

        // 3. Closed; made a day older on the server meanwhile.
        check("still signed in after closing", relaunch("reopen") && button("label == 'Create account'", 2) == nil)
        settings("reopened", want: "Synced", 30)
        web.terminate(); log("closed; waiting while the sign-in is made a day older"); sleep(300)
        check("opens a day later", openIcon("RITMO Dev", tag: "next-day")); sleep(3)
        check("still signed in a day later", button("label == 'Create account' OR label == 'Sign in'", 3) == nil); keep("next-day-home", tree: web)
        log(food: "orange", meal: "Dinner")
        settings("next-day", want: "Synced", 40)
        finish()
    }

    func finish() {
        let a = XCTAttachment(string: results.joined(separator: "\n")); a.name = "zz-results.txt"; a.lifetime = .keepAlways; add(a)
        saveLog()
    }
}
