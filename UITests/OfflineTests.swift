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
        check("connection \(what)", out.contains("reachable: True") == (what == "on"))
    }
    /// Closes the app and opens it from its icon; true when RITMO itself shows (not Safari's error page).
    func open(_ icon: String, _ tag: String, wait: UInt32 = 20) -> Bool {
        web.terminate(); sleep(2); XCUIDevice.shared.press(.home); sleep(2)
        let i = springboard.icons[icon]
        for _ in 0..<4 where i.exists && !i.isHittable { springboard.swipeLeft(); sleep(1) }
        guard i.exists && i.isHittable else { check("icon \(icon)", false); return false }
        i.tap(); sleep(wait)
        let error = web.staticTexts.matching(NSPredicate(format: "label CONTAINS 'open the page'")).count > 0
        let app = web.descendants(matching: .any).matching(NSPredicate(format: "label == 'Home' OR label == 'Create account' OR label BEGINSWITH 'Add to '")).count > 0
        keep("\(tag)", tree: web)
        return app && !error
    }
    func run(_ url: String, _ icon: String, _ text: String, _ tag: String) {
        addToHomeScreen(URL(string: url)!, pageText: text, tag: tag)
        check("\(tag): opens the first time", open(icon, "\(tag)-first", wait: 30))
        net("off"); check("\(tag): opens with no connection 30 s after its first opening", open(icon, "\(tag)-off-early")); net("on")
        check("\(tag): opens again", open(icon, "\(tag)-again")); sleep(180)
        net("off"); check("\(tag): opens with no connection after 3 more minutes", open(icon, "\(tag)-off-late")); net("on")
    }
    func testOffline() throws {
        run("https://ritmoapp.pages.dev/", "RITMO", "Today", "live")
        run("https://preview.ritmoapp.pages.dev/", "RITMO Dev", "Create your account", "dev")
        let a = XCTAttachment(string: results.joined(separator: "\n")); a.name = "zz-results.txt"; a.lifetime = .keepAlways; add(a)
        saveLog()
    }
}
