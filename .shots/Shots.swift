import XCTest
final class Shots: XCTestCase {
    var app = XCUIApplication()
    func snap(_ n: String) { sleep(1); try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/out/\(n).png")) }
    func open(dark: Bool = false, demo: String = "/tmp/demo.json", extra: [String] = []) {
        XCUIDevice.shared.appearance = dark ? .dark : .light
        app = XCUIApplication(); app.launchEnvironment["CUOTA_DEMO"] = demo; app.launchArguments = extra; app.launch()
    }
    func tour(_ p: String) {
        snap(p + "1-main")
        app.buttons["All"].tap(); snap(p + "2-all")
        app.buttons["Next up"].tap()
        app.swipeUp(); snap(p + "3-scrolled"); app.swipeDown()
        app.buttons["Totals and settings"].tap(); snap(p + "4-settings"); app.buttons["Done"].tap()
        app.buttons["Add subscription"].tap(); app.buttons["Save"].tap(); snap(p + "5-add"); app.swipeUp(); snap(p + "6-add-lower"); app.buttons["Cancel"].tap()
    }
    func testLight() { open(); tour("light-") }
    func testDark() { open(dark: true); tour("dark-") }
    func testMore() {
        open()
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'past due'")).firstMatch.tap(); snap("more-1-late-day")
        app.buttons["Mark Demo Gym paid"].tap(); snap("more-2-marked-paid")
        XCTAssert(app.buttons["Mark Demo Gym unpaid"].exists)
        app.buttons["Show all days"].tap()
        app.buttons["Next month"].tap(); snap("more-3-next-month")
        app.buttons["Today"].tap(); app.buttons["Previous month"].tap(); snap("more-4-previous-month")
        app.buttons["Today"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Demo News'")).firstMatch.tap(); snap("more-5-edit"); app.swipeUp(); app.swipeUp(); snap("more-6-edit-end")
        app.swipeDown(); app.swipeDown()
        app.buttons["Find the app’s icon"].tap(); sleep(4); snap("more-7-icons")
    }
    func themes(_ p: String, dark: Bool) {
        for t in ["Yellow", "Blue", "Green", "Pink", "Purple"] {
            open(dark: dark)
            app.buttons["Totals and settings"].tap(); app.buttons[t].tap(); snap("theme-\(p)-\(t)-settings"); app.buttons["Done"].tap(); snap("theme-\(p)-\(t)")
        }
        app.buttons["Totals and settings"].tap(); app.buttons["Coral"].tap(); app.buttons["Done"].tap(); snap("theme-\(p)-Coral")
    }
    func testThemesLight() { themes("light", dark: false) }
    func testThemesDark() { themes("dark", dark: true) }
    func testEmpty() { open(demo: "/tmp/none.json"); snap("empty") }
    func testBigText() { open(extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]); snap("bigtext-1"); app.swipeUp(); snap("bigtext-2") }
}
