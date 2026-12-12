import CoreLocation
import XCTest

/// A short ski day through the real GPS path of iOS: the simulator gets a fix every second. It has no
/// barometer and no gyroscope, so this checks the GPS-only mode: 15 m down start a run, 20 m up end it.
final class SkiDayUITests: XCTestCase {
    private let app = XCUIApplication()
    private var lat = 46.5
    private var alt = 1500.0
    private var next = Date.now

    override func setUp() {
        continueAfterFailure = false
    }

    func testSkiDay() throws {
        app.launch()
        // A simulator that has just booted may lose the first tap.
        let voice = app.switches["voice"].switches.firstMatch
        for _ in 0..<3 where voice.value as? String != "1" {
            voice.tap()
            sleep(2)
        }
        XCTAssertTrue(app.buttons["Проверить голос"].exists, "the voice is on")
        shot("1-start")

        app.buttons["Начать запись"].tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow While Using App"]
        XCTAssertTrue(allow.waitForExistence(timeout: 20), "iOS asks for the location")
        shot("2-permission")
        allow.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 10))

        ride(5, speed: 0, climb: 0)
        ride(20, speed: 5, climb: 2)
        ride(15, speed: 0, climb: 0)
        ride(40, speed: 12, climb: -3, turnEvery: 5)
        shot("3-run")
        ride(15, speed: 0, climb: 0)
        ride(25, speed: 5, climb: 2.5)
        expectTitle("Спуск 1 · последний")
        XCTAssertEqual(try main(), 43.2, accuracy: 2)
        shot("4-lift")

        // the second run with the phone in the pocket
        XCUIDevice.shared.press(.home)
        ride(15, speed: 0, climb: 0)
        ride(30, speed: 20, climb: -4, turnEvery: 10)
        ride(15, speed: 0, climb: 0)
        ride(25, speed: 5, climb: 2.5)
        app.activate()
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        expectTitle("Спуск 2 · последний")
        XCTAssertEqual(try main(), 72, accuracy: 4)

        app.staticTexts["максимальная"].tap()
        XCTAssertEqual(try main(), 72, accuracy: 4)
        shot("5-max-speed")
        drag(from: 0.5, to: 0.6)
        XCTAssertTrue(app.staticTexts["Перепад"].waitForExistence(timeout: 5), "a swipe down opens the next row")
        shot("6-swiped")
        drag(from: 0.6, to: 0.5)
        XCTAssertTrue(app.staticTexts["Скорость"].waitForExistence(timeout: 5), "a swipe up goes back")

        // closed from the app switcher in the middle of the recording
        app.terminate()
        app.launch()
        XCTAssertTrue(title.waitForExistence(timeout: 10), "the recording goes on")
        ride(3, speed: 5, climb: 2)
        expectTitle("Спуск 2 · последний")

        app.buttons["Закончить"].tap()
        app.alerts.buttons["Закончить"].tap()
        XCTAssertTrue(app.staticTexts["2 спуска"].waitForExistence(timeout: 10))
        let share = app.buttons["Отправить GPX"]
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        shot("7-session")

        // the same day as a table, on the map and as charts
        app.buttons["Таблица"].tap()
        XCTAssertTrue(app.staticTexts["Σ"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["время"].exists)
        shot("10-table")
        app.buttons["Карта"].tap()
        XCTAssertTrue(app.staticTexts["подъём"].waitForExistence(timeout: 10))
        sleep(6) // the map loads
        shot("11-map")
        app.buttons["График"].tap()
        XCTAssertTrue(app.staticTexts["Высота, м"].waitForExistence(timeout: 5))
        shot("12-chart")
        app.buttons["Спуски"].tap()

        // a run that should not count goes away and comes back
        app.staticTexts["Спуск 2"].press(forDuration: 1.5)
        app.buttons["Не считать спуск"].tap()
        XCTAssertTrue(app.staticTexts["1 спуск"].waitForExistence(timeout: 5))
        shot("13-removed")
        app.buttons["Вернуть убранные спуски: 1"].tap()
        XCTAssertTrue(app.staticTexts["2 спуска"].waitForExistence(timeout: 5))

        share.tap()
        sleep(4)
        shot("8-share")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["Начать запись"].waitForExistence(timeout: 10))
        shot("9-history")

        app.buttons["season"].tap()
        XCTAssertTrue(app.staticTexts["1 день"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Рекорды"].exists)
        XCTAssertTrue(app.staticTexts["дата"].exists)
        shot("14-season")
        app.navigationBars.buttons.firstMatch.tap()

        // iOS shows its own window to pick the files
        app.buttons["Импорт"].tap()
        sleep(4)
        shot("15-import")
        XCTAssertFalse(app.buttons["Начать запись"].isHittable, "the file picker covers the screen")
    }

    /// Heights are parts of the screen.
    private func drag(from: Double, to: Double) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to)))
    }

    private var title: XCUIElement { app.staticTexts["title"] }

    /// The screen follows the recorder within a moment, later on a busy runner. Not over 6 s:
    /// after 10 s without a fix the title says that the GPS is lost.
    private func expectTitle(_ text: String) {
        let shown = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", text), object: title)
        _ = XCTWaiter.wait(for: [shown], timeout: 6)
        XCTAssertEqual(title.label, text)
    }

    private func main() throws -> Double {
        try XCTUnwrap(Double(app.staticTexts["main"].label.replacingOccurrences(of: ",", with: ".")))
    }

    /// One fix per second. `turnEvery` seconds the course swings from one side to the other.
    private func ride(_ seconds: Int, speed: Double, climb: Double, turnEvery: Int = 0) {
        next = max(next, .now)
        for s in 0..<seconds {
            lat += speed / 111_195
            alt += climb
            let course = turnEvery > 0 && s / turnEvery % 2 == 1 ? 45.0 : 315.0
            XCUIDevice.shared.location = XCUILocation(location: CLLocation(
                coordinate: CLLocationCoordinate2D(latitude: lat, longitude: 11.8), altitude: alt,
                horizontalAccuracy: 5, verticalAccuracy: 4, course: course, courseAccuracy: 5,
                speed: speed, speedAccuracy: 0.5, timestamp: .now
            ))
            next += 1
            Thread.sleep(forTimeInterval: max(0, next.timeIntervalSinceNow))
        }
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }
}
