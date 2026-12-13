import XCTest

/// Now step 4 (1.62.0), the owner's phone check run on a simulated iPhone 16 Pro, as a Home Screen app.
/// The 1.62.0 build is served by the runner (pages/now4 on localhost:8000), so it opens straight to Home with an
/// empty diary, like production (RITMO Dev's account gate is not part of 1.62.0).
/// 1. Type a whole meal in one line; the unknown dish is "Nutrition unknown"; the button counts it apart.
/// 2. One tap logs it and closes the sheet; Home says what went in.
/// 3. Home says the dish has no nutrition yet; Fix opens it; calories entered; the line goes away.
/// 4. The sheet opened again at Breakfast starts with "Usual at breakfast".
/// 5. Search a word that matches nothing; "Log “…” as typed" logs it.
final class NowStep4Tests: SimTestCase {
    let url = URL(string: "http://localhost:8000/now4/")!
    var results: [String] = []

    func check(_ name: String, _ ok: Bool, _ info: String = "") {
        let line = "\(ok ? "PASS" : "FAIL") \(name)\(info.isEmpty ? "" : " — \(info)")"
        results.append(line); log("CHECK " + line)
    }

    func text(_ contains: String, timeout: TimeInterval = 6) -> XCUIElement? {
        let q = web.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", contains))
        let end = Date().addingTimeInterval(timeout)
        repeat { if let e = q.allElementsBoundByIndex.first(where: { $0.exists }) { return e }; usleep(250_000) } while Date() < end
        return nil
    }

    func button(_ format: String, _ args: CVarArg..., timeout: TimeInterval = 6) -> XCUIElement? {
        let q = web.buttons.matching(NSPredicate(format: format, argumentArray: args))
        let end = Date().addingTimeInterval(timeout)
        repeat { if let e = q.allElementsBoundByIndex.first(where: { $0.exists && $0.frame.height > 4 }) { return e }; usleep(250_000) } while Date() < end
        return nil
    }

    func searchBox() -> XCUIElement? {
        for q in [web.searchFields, web.textFields] { let e = q.firstMatch; if e.waitForExistence(timeout: 4) { return e } }
        return nil
    }

    func testNowStep4() throws {
        log("screen \(XCUIScreen.main.screenshot().image.size) url \(url)")
        addToHomeScreen(url, pageText: "Today", tag: "now4")
        guard openIcon("RITMO 4", tag: "now4") else { saveLog(); XCTFail("RITMO 4 icon not found"); return }
        sleep(4)
        keep("home-empty", tree: web)

        // 1. Breakfast: a whole meal on one line.
        guard let add = button("label BEGINSWITH 'Add to Breakfast'", timeout: 10) else { check("open Breakfast", false); keep("no-breakfast", tree: web); finish(); return }
        let t0 = Date()
        add.tap(); sleep(2)
        guard let box = searchBox() else { check("search box", false); keep("no-box", tree: web); finish(); return }
        box.tap(); sleep(1)
        web.typeText("2 eggs, 1 cup milk, grandma's stew")
        sleep(2)
        keep("typed", tree: web)
        check("unknown dish shows Nutrition unknown", text("Nutrition unknown", timeout: 4) != nil)
        let cta = button("label BEGINSWITH 'Add 3 foods'", timeout: 4)
        check("button counts the unknown apart", cta?.label.contains("+ 1 unknown") ?? false, cta?.label ?? "no 'Add 3 foods' button")

        // 2. One tap logs the meal and closes the sheet. The keyboard covers the Add button (run 1, 13 Dec), so the tap
        // is the keyboard's Return key ("done" once every line is ready).
        keep("keyboard-before-return")
        web.typeText("\n"); sleep(3)
        log("typed meal logged after \(String(format: "%.1f", Date().timeIntervalSince(t0))) s (script pace, includes typing)")
        keep("after-log", tree: web)
        check("sheet closed after one tap", !(web.searchFields.firstMatch.exists && web.searchFields.firstMatch.isHittable))
        check("Home says what went in", text("added to Breakfast", timeout: 3) != nil)

        // 3. Home: no nutrition yet → Fix → calories.
        sleep(5)   // let the Undo note go
        let note = text("no nutrition yet", timeout: 6)
        check("Home: no nutrition yet", note != nil, note?.label ?? "")
        keep("home-note", tree: web)
        if let fix = button("label == 'Fix'", timeout: 4) {
            fix.tap(); sleep(2)
            keep("fix", tree: web)
            check("Edit entry says Nutrition unknown", text("Logged as typed", timeout: 4) != nil)
            let kcal = web.textFields.matching(NSPredicate(format: "label BEGINSWITH 'Calories'")).firstMatch
            if kcal.waitForExistence(timeout: 4) {
                kcal.tap(); sleep(1); web.typeText("350"); sleep(1)
                // The number pad has no Return and covers Save changes (run 2): put it away with the bar's ✓ first.
                keep("fix-typed", tree: web)
                if let ok = button("label == 'Done'", timeout: 2) { log("keyboard Done at \(ok.frame)"); ok.tap() } else { tapPoint(360, 537, "keyboard ✓ (position)") }
                sleep(2)
                if let save = button("label == 'Save changes'", timeout: 3) { save.tap(); sleep(3) } else { log("no Save changes") }
            } else { log("no Calories field") }
            keep("after-fix", tree: web)
            let home = text("Today's food", timeout: 4) != nil
            check("filled in: back on Home and the note goes away", home && text("no nutrition yet", timeout: 2) == nil, home ? "" : "still on Edit entry")
        } else { check("Fix button", false) }

        // 4. Breakfast again: Usual at breakfast first.
        if let again = button("label BEGINSWITH 'Breakfast' AND label ENDSWITH 'Add more'", timeout: 6) {
            again.tap(); sleep(3)
            keep("usual", tree: web)
            check("Saved starts with Usual at breakfast", text("Usual at breakfast", timeout: 4) != nil)

            // 5. A word that matches nothing, logged as typed.
            if let box2 = searchBox() {
                box2.tap(); sleep(1); web.typeText("pigeon"); sleep(2)
                keep("pigeon", tree: web)
                if let typed = button("label BEGINSWITH 'Log “pigeon” as typed'", timeout: 4) ?? button("label CONTAINS 'as typed'", timeout: 2) {
                    typed.tap(); sleep(2)
                    keep("pigeon-added", tree: web)
                    check("Log as typed adds it", text("1 added", timeout: 3) != nil || text("added", timeout: 1) != nil)
                    if let done = button("label == 'Done'", timeout: 3) { done.tap(); sleep(3) }
                    keep("end", tree: web)
                    check("Home: Pigeon has no nutrition yet", text("Pigeon has no nutrition yet", timeout: 4) != nil)
                } else { check("Log as typed row", false) }
            }
        } else { check("Breakfast tile (Add more)", false); keep("no-tile", tree: web) }
        finish()
    }

    func finish() {
        let a = XCTAttachment(string: results.joined(separator: "\n"))
        a.name = "zz-results.txt"; a.lifetime = .keepAlways; add(a)
        saveLog()
    }
}
