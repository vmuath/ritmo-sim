import XCTest

/// Option B of the sheets decision (1 Dec): a scroll-snap sheet (the technique of pure-web-bottom-sheet and scrollsheet)
/// in a Home Screen app on iOS. Does a programmatic smooth scroll open it (WebKit 300086 / 245722 report bounce-backs
/// with scroll-snap on iOS), and what does focusing a field inside it do? The page writes its own measurements on screen.
final class SnapSheetTests: SimTestCase {
    func testSnapSheet() throws {
        log("screen \(XCUIScreen.main.screenshot().image.size)")
        addToHomeScreen(URL(string: "http://localhost:8000/snapsheet/")!, pageText: "Snap sheet test", tag: "snap")
        guard openIcon("Snap sheet", tag: "snap") else { saveLog(); return }
        sleep(3)
        for round in 1...2 {
            log("SEG open \(round)"); tapPoint(201, 380 + 62 + 26, "Open sheet"); sleep(2); keep("open-\(round)")
            log("SEG focus \(round)"); tapPoint(201, 874 - 640 + 20 + 50 + 40 + 22, "search field"); sleep(2); keep("typing-\(round)")
            XCUIDevice.shared.press(.home); sleep(2)
            openIcon("Snap sheet", tag: "back-\(round)"); sleep(2); keep("after-blur-\(round)")
            log("SEG close \(round)"); tapPoint(358, 874 - 640 + 20 + 22, "close"); sleep(2); keep("closed-\(round)")
        }
        saveLog()
    }
}
