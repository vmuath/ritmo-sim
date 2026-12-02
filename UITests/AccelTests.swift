import XCTest

/// Which animations iOS 27.2's WebKit keeps running while the page's main thread is blocked (page motion decision,
/// 2 Dec): a linear() spring, the same spring as 30 keyframes, a cubic-bezier, and a JavaScript-driven control.
/// The page loops six runs; the screen recording shows which boxes freeze during "BLOCKED".
final class AccelTests: SimTestCase {
    func testAccel() throws {
        safari.launch()
        XCUIDevice.shared.system.open(URL(string: "http://localhost:8000/accel/")!)
        sleep(4)
        keep("accel-loaded", tree: safari)
        sleep(20)
        keep("accel-end")
        saveLog()
    }
}
