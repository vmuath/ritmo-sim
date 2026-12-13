import XCTest

/// Now step 5 (1.63.0), checked on a simulated iPhone 16 Pro as a Home Screen app (pages/now5 on localhost:8000,
/// empty diary, like production).
/// 1. Lunch: search "koshari" (nothing saved); "Not here?" offers New dish “koshari”; it opens named Koshari.
/// 2. Add ingredient: USDA common foods found by typing ("rice", "lentils"), added as parts marked USDA.
/// 3. ½ flat plate: the plate holds 190 g; Add to Lunch logs it (saved for next time, the switch's default).
/// 4. Home shows Koshari; at Dinner it comes back from Saved as a plate with a stepper per part.
final class NowStep5Tests: SimTestCase {
    let url = URL(string: "http://localhost:8000/now5/")!
    var results: [String] = []

    func check(_ name: String, _ ok: Bool, _ info: String = "") {
        let line = "\(ok ? "PASS" : "FAIL") \(name)\(info.isEmpty ? "" : " — \(info)")"
        results.append(line); log("CHECK " + line)
    }

    func any(_ format: String, _ args: CVarArg..., timeout: TimeInterval = 6) -> XCUIElement? {
        let q = web.descendants(matching: .any).matching(NSPredicate(format: format, argumentArray: args))
        let end = Date().addingTimeInterval(timeout)
        repeat { if let e = q.allElementsBoundByIndex.first(where: { $0.exists && $0.frame.height > 4 }) { return e }; usleep(250_000) } while Date() < end
        return nil
    }

    func button(_ format: String, _ args: CVarArg..., timeout: TimeInterval = 6) -> XCUIElement? {
        let q = web.buttons.matching(NSPredicate(format: format, argumentArray: args))
        let end = Date().addingTimeInterval(timeout)
        repeat { if let e = q.allElementsBoundByIndex.first(where: { $0.exists && $0.frame.height > 4 }) { return e }; usleep(250_000) } while Date() < end
        return nil
    }

    /// Scrolls the form until the element is on screen above the keyboard-free bottom bar, then taps it.
    func reachAndTap(_ e: XCUIElement, _ what: String) {
        for _ in 0..<6 where !(e.isHittable && e.frame.maxY < 720) { web.swipeUp(velocity: .slow); sleep(1) }
        log("tap \(what) at \(e.frame)"); e.tap()
    }

    func searchBox() -> XCUIElement? {
        for q in [web.searchFields, web.textFields] { let e = q.firstMatch; if e.waitForExistence(timeout: 4) { return e } }
        return nil
    }

    func addIngredient(_ typed: String, _ name: String) {
        guard let add = button("label BEGINSWITH 'Add ingredient'", timeout: 6) else { check("Add ingredient row (\(typed))", false); return }
        reachAndTap(add, "Add ingredient"); sleep(2)
        let field = web.searchFields.matching(NSPredicate(format: "label == 'Search foods'")).firstMatch
        guard field.waitForExistence(timeout: 4) else { check("ingredient search (\(typed))", false); keep("no-pick-search-\(typed)", tree: web); return }
        field.tap(); sleep(1); web.typeText(typed); sleep(2)
        keep("pick-\(typed)", tree: web)
        let row = button("label CONTAINS %@ AND label CONTAINS 'USDA'", name, timeout: 4)
        check("typing “\(typed)” finds \(name) from USDA", row != nil, row?.label ?? "")
        if let row { row.tap(); sleep(2) } else if let back = button("label BEGINSWITH 'Koshari'", timeout: 2) { back.tap(); sleep(2) }
    }

    func testNowStep5() throws {
        log("screen \(XCUIScreen.main.screenshot().image.size) url \(url)")
        addToHomeScreen(url, pageText: "Today", tag: "now5")
        guard openIcon("RITMO 5", tag: "now5") else { saveLog(); XCTFail("RITMO 5 icon not found"); return }
        sleep(4)
        keep("home-empty", tree: web)

        // 1. New dish from search.
        guard let lunch = button("label BEGINSWITH 'Add to Lunch'", timeout: 10) else { check("open Lunch", false); keep("no-lunch", tree: web); finish(); return }
        let t0 = Date()
        lunch.tap(); sleep(2)
        guard let box = searchBox() else { check("search box", false); finish(); return }
        box.tap(); sleep(1); web.typeText("koshari"); sleep(3)
        keep("search", tree: web)
        guard let dish = button("label BEGINSWITH 'New dish'", timeout: 5) else { check("Not here? offers New dish", false); finish(); return }
        check("Not here? offers New dish", true, dish.label)
        reachAndTap(dish, "New dish"); sleep(3)
        keep("dish", tree: web)
        let named = web.textFields.matching(NSPredicate(format: "label == 'Food'")).firstMatch
        check("opens named Koshari", named.waitForExistence(timeout: 4) && ((named.value as? String) ?? "") == "Koshari", (named.value as? String) ?? "no Food field")

        // 2. Two USDA ingredients.
        addIngredient("rice", "White rice, cooked")
        addIngredient("lentils", "Lentils, cooked")
        keep("parts", tree: web)
        check("both parts are on the dish, marked USDA", any("label CONTAINS 'White rice, cooked'", timeout: 3) != nil && any("label CONTAINS 'Lentils, cooked'", timeout: 3) != nil)

        // 3. Half a flat plate.
        if let half = any("label BEGINSWITH '½ flat plate'", timeout: 4) {
            reachAndTap(half, "½ flat plate"); sleep(2)
            keep("plate", tree: web)
            let line = any("label BEGINSWITH '190 g on the plate'", timeout: 4)
            check("½ flat plate holds 190 g", line != nil, line?.label ?? "")
        } else { check("plate sizes shown", false); keep("no-plate", tree: web) }
        guard let addBtn = button("label BEGINSWITH 'Add to Lunch'", timeout: 4) else { check("Add to Lunch button", false); finish(); return }
        check("button shows the dish's kcal", addBtn.label.contains("kcal"), addBtn.label)
        addBtn.tap(); sleep(3)
        log("dish logged after \(String(format: "%.1f", Date().timeIntervalSince(t0))) s (script pace)")
        keep("logged", tree: web)
        check("added to Lunch", any("label CONTAINS 'Koshari added to Lunch'", timeout: 4) != nil || any("label CONTAINS 'added to Lunch'", timeout: 2) != nil)
        if let done = button("label == 'Done'", timeout: 3) { done.tap(); sleep(3) } else { web.swipeDown(); sleep(2) }

        // 4. Home, then next time from Saved.
        keep("home", tree: web)
        check("Koshari is on Home", any("label CONTAINS 'Koshari'", timeout: 4) != nil)
        if let dinner = button("label BEGINSWITH 'Add to Dinner'", timeout: 6) {
            dinner.tap(); sleep(2)
            if let box2 = searchBox() { box2.tap(); sleep(1); web.typeText("koshari"); sleep(2) }
            keep("dinner-search", tree: web)
            if let row = button("label CONTAINS 'Koshari' AND NOT (label BEGINSWITH 'New')", timeout: 4) {
                if web.keyboards.count > 0, let ok = button("label == 'Done' OR label == 'done'", timeout: 1) { ok.tap(); sleep(1) }
                row.tap(); sleep(3)
                keep("next-time", tree: web)
                check("next time: a plate with a stepper per part", button("label BEGINSWITH 'Less White rice'", timeout: 4) != nil && button("label BEGINSWITH 'Less Lentils'", timeout: 2) != nil)
            } else { check("Koshari in Saved at Dinner", false) }
        } else { check("Dinner tile", false) }
        finish()
    }

    func finish() {
        let a = XCTAttachment(string: results.joined(separator: "\n"))
        a.name = "zz-results.txt"; a.lifetime = .keepAlways; add(a)
        saveLog()
    }
}
