import XCTest

/// Same force, same result? (Page motion, 2 Dec.) One scripted flick at fixed speeds, first in iOS Settings
/// (General → back), then in RITMO Dev (Me → Habits → back) in Safari. The screen recording is measured afterwards.
final class FlickTests: SimTestCase {
    let speeds: [CGFloat] = [900, 1800, 3200]

    func flick(_ app: XCUIApplication, _ v: CGFloat, from x: CGFloat) {
        let w = app.coordinate(withNormalizedOffset: .zero)
        let start = w.withOffset(CGVector(dx: x, dy: 450)), end = w.withOffset(CGVector(dx: x + 170, dy: 450))
        log("FLICK \(Int(v)) from \(Int(x))")
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: XCUIGestureVelocity(v), thenHoldForDuration: 0)
    }

    func testSettings() throws {
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.launch(); sleep(2)
        for v in speeds {
            let general = settings.staticTexts["General"].firstMatch
            guard general.waitForExistence(timeout: 5) else { log("no General"); break }
            general.tap(); sleep(2)
            flick(settings, v, from: 12); sleep(2)
            if !settings.staticTexts["General"].firstMatch.isHittable { log("still on General: edge swipe failed"); settings.navigationBars.buttons.firstMatch.tap(); sleep(1) }
        }
        keep("settings-end")
        saveLog()
    }

    func testRitmo() throws {
        safari.launch()
        let me = safari.webViews.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Me'")).firstMatch
        for attempt in 1...4 where !me.exists {
            XCUIDevice.shared.system.open(URL(string: "https://preview.ritmoapp.pages.dev/")!)
            _ = me.waitForExistence(timeout: 40)
            log("load attempt \(attempt): \(me.exists)")
        }
        guard me.exists else { log("no Me tab"); keep("ritmo-no-me", tree: safari); saveLog(); return }
        sleep(2)
        for t in ["Continue", "Not Now", "Close"] { if let e = element(t, in: safari, timeout: 1) { e.tap() } }
        me.tap(); sleep(2)
        for v in speeds {
            let goals = safari.webViews.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Habits'")).firstMatch
            guard goals.waitForExistence(timeout: 8) else { log("no Habits row"); keep("ritmo-no-habits", tree: safari); break }
            goals.tap(); sleep(2)
            flick(safari, v, from: 120); sleep(3)
        }
        sleep(4); keep("ritmo-end")
        saveLog()
    }
}
