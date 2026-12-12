import XCTest

/// The simulator has no iPhone: `-demo` makes the app show a sample of what the iPhone would tell.
final class WatchUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
    }

    func testPagesDuringARecording() {
        launch("live")
        XCTAssertEqual(text("speed"), "47,3")
        XCTAssertEqual(text("status"), "км/ч")
        sleep(7) // the sample goes on coming, so it does not get old
        XCTAssertEqual(text("status"), "км/ч")
        shot("watch-1-speed")

        turnThePage()
        XCTAssertEqual(text("max"), "52,6")
        XCTAssertEqual(text("avg"), "38,1")
        XCTAssertEqual(text("day"), "за день 61,0 км/ч")
        shot("watch-2-run")
    }

    func testIPhoneOutOfReach() {
        launch("lost")
        XCTAssertEqual(text("speed"), "47,3")
        XCTAssertEqual(text("status"), "нет связи · 1 мин")
        shot("watch-3-lost")
    }

    func testNoRecording() {
        launch("none")
        XCTAssertTrue(app.staticTexts["Начните запись на iPhone"].waitForExistence(timeout: 20))
        shot("watch-4-idle")
        turnThePage()
        XCTAssertEqual(text("day"), "Спусков ещё не было")
        XCTAssertEqual(text("max"), "—")
        shot("watch-5-no-runs")
    }

    private func launch(_ demo: String) {
        app.launchArguments = ["-demo", demo]
        app.launch()
    }

    /// An app that has just been opened may lose the first swipe.
    private func turnThePage() {
        for _ in 0..<3 where !app.staticTexts["day"].waitForExistence(timeout: 3) {
            app.swipeUp()
        }
    }

    private func text(_ id: String) -> String {
        let element = app.staticTexts[id]
        return element.waitForExistence(timeout: 20) ? element.label : ""
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }
}
