import XCTest
@testable import SpuskCore

final class CoreTests: XCTestCase {

    private func near(_ expected: Double, _ actual: Double, _ tolerance: Double, line: UInt = #line) {
        XCTAssertEqual(expected, actual, accuracy: tolerance, line: line)
    }

    func testDayWithBarometer() {
        let d = SkiDay().stand(60)
            .lift(300).stand(40).run(300, 120, 12, turns: 40).stand(90)
            .lift(300).stand(10).run(300, 60, 22, turns: 12).stand(30)
            .detect()
        XCTAssertEqual(d.runs.count, 2)
        guard d.runs.count == 2 else { return }
        let (a, b) = (d.runs[0], d.runs[1])
        near(300, a.vertical, 8)
        near(12, a.avgSpeed, 0.5)
        near(120, Double(a.movingMs) / 1000, 6)
        near(1440, a.distance, 60)
        near(40, Double(a.turns), 2)
        near(22, b.avgSpeed, 0.8)
        near(22.5, b.maxSpeed, 0.6)
        near(12, Double(b.turns), 1)
    }

    func testDayWithoutBarometerAnyNoise() {
        for seed in UInt64(1)...40 {
            let d = SkiDay(barometer: false, seed: seed).stand(120)
                .lift(250).stand(60).run(250, 100, 13).stand(120)
                .lift(250).stand(60).run(250, 80, 16).stand(60)
                .detect()
            XCTAssertEqual(d.runs.count, 2, "seed \(seed)")
            guard let first = d.runs.first else { continue }
            near(250, first.vertical, 25)
            near(13, first.avgSpeed, 1)
        }
    }

    func testSmallHillWithATow() {
        let day = SkiDay()
        for _ in 0..<10 { day.lift(45, speed: 2.5, climb: 0.6).stand(8).run(45, 35, 8, turns: 10).stand(45) }
        let d = day.detect()
        XCTAssertEqual(d.runs.count, 10)
        for run in d.runs {
            near(45, run.vertical, 4)
            near(8, run.avgSpeed, 0.6)
            near(10, Double(run.turns), 2)
        }
    }

    func testRunIsAnnouncedSoonAfterTheLiftStarts() throws {
        var finished: RunStats?
        let d = RunDetector { finished = $0 }
        SkiDay().lift(200).run(200, 100, 12).stand(120).samples.forEach(d.add)
        XCTAssertNil(finished)
        let d2 = RunDetector { finished = $0 }
        SkiDay().lift(200).run(200, 100, 12).stand(120).lift(20).samples.forEach(d2.add)
        near(12, try XCTUnwrap(finished).avgSpeed, 0.5)
        XCTAssertEqual(d2.phase, .lift)
    }

    func testARestAndASmallClimbDoNotCutTheRun() throws {
        let d = SkiDay().lift(300).run(150, 60, 12).stand(400).run(-6, 8, 4).run(150, 60, 12).detect()
        XCTAssertEqual(d.runs.count, 1)
        let run = try XCTUnwrap(d.runs.first)
        near(294, run.vertical, 10)
        near(11.5, run.avgSpeed, 0.7) // the rest is not counted
    }

    func testWeatherWalkingAndOneBadSpeedDoNotCount() throws {
        let d = SkiDay()
            .stand(3600, drift: -0.006)   // pressure rises for an hour in a cafe
            .walk(120, climb: -0.15)      // 18 m down on foot
            .lift(200).run(200, 60, 15).spike(60).run(50, 20, 15)
            .stand(3600, drift: 0.006)
            .detect()
        XCTAssertEqual(d.runs.count, 1)
        near(15.5, try XCTUnwrap(d.runs.first).maxSpeed, 0.6)
    }

    func testFixesWithBadAccuracyAreIgnored() {
        let d = RunDetector()
        for var s in SkiDay().lift(200).run(200, 60, 15).samples {
            s.acc = 80
            d.add(s)
        }
        d.finish()
        XCTAssertEqual(d.runs.count, 0)
    }

    func testLiftTime() {
        // the queue at the bottom is trimmed from the run and belongs to the lift
        let d = SkiDay().lift(150).run(150, 60, 12).stand(60).lift(300).run(300, 100, 12).detect()
        near(260, Double(d.liftMs) / 1000, 12)
    }

    func testTurnsByGyroscope() {
        let c = TurnCounter()
        func swing(_ degrees: Double) {
            for _ in 0..<50 { c.addRate(degrees * .pi / 180, dt: 0.02) }
        }
        swing(40); swing(-80); swing(80)
        XCTAssertEqual(c.count, 3)
        for _ in 0..<20 { swing(8); swing(-8) } // body sway
        XCTAssertEqual(c.count, 3)
        for _ in 0..<3000 { c.addRate(0.001, dt: 0.02) } // gyro drift for a minute
        XCTAssertEqual(c.count, 3)
    }

    func testTurnsByGPSCourseCrossNorth() {
        let c = TurnCounter()
        for bearing in [340, 350, 5, 20, 5, 350, 335, 350, 10] { c.addBearing(Double(bearing)) }
        XCTAssertEqual(c.count, 3)
    }

    func testRotationIsMeasuredAroundTheVerticalInAnyPocketPosition() {
        near(0.5, verticalRate(rotation: [0, 0, 0.5], up: [0, 0, 1]), 1e-6)
        near(0.5, verticalRate(rotation: [0, -0.5, 0], up: [0, -1, 0]), 1e-6)
        near(0, verticalRate(rotation: [0.5, 0, 0], up: [0, 0, 1]), 1e-6)
        near(0, verticalRate(rotation: [0.5, 0, 0], up: [0, 0, 0]), 1e-6)
    }

    func testTrackFileGivesTheSameRunsAfterARestart() throws {
        let day = SkiDay().lift(200).run(200, 60, 15, turns: 20).stand(60).lift(100)
        let text = TrackFormat.header + "\n" + day.samples.map(TrackFormat.line).joined(separator: "\n") + "\n17650"
        let d = RunDetector()
        TrackFormat.read(text).forEach(d.add)
        d.finish()
        let direct = day.detect()
        XCTAssertEqual(d.runs.count, direct.runs.count)
        let (a, b) = (try XCTUnwrap(direct.runs.first), try XCTUnwrap(d.runs.first))
        near(a.avgSpeed, b.avgSpeed, 0.01)
        XCTAssertEqual(a.turns, b.turns)
    }

    func testTrackFileOfTheAndroidApp() {
        let s = TrackFormat.parse("1765000001000,46.5,11.8,1500.12,,0.25,5.0,3")
        XCTAssertEqual(s, Sample(t: 1_765_000_001_000, lat: 46.5, lon: 11.8, alt: 1500.12, baro: nil, speed: 0.25, acc: 5, turns: 3))
    }

    func testPhrase() {
        let run = RunStats(number: 3, start: 0, end: 0, distance: 1280, movingMs: 120_000, maxSpeed: 17, vertical: 240, turns: 42)
        XCTAssertEqual(runPhrase(run, withTurns: false), "Спуск 3. Средняя скорость 38, максимальная 61 километр в час.")
        XCTAssertEqual(
            runPhrase(run, withTurns: true), "Спуск 3. Средняя скорость 38, максимальная 61 километр в час. 42 поворота."
        )
    }

    func testPlurals() {
        func p(_ n: Int) -> String { plural(n, "поворот", "поворота", "поворотов") }
        XCTAssertEqual(p(21), "поворот")
        XCTAssertEqual(p(42), "поворота")
        XCTAssertEqual(p(11), "поворотов")
        XCTAssertEqual(p(0), "поворотов")
        XCTAssertEqual(p(112), "поворотов")
    }

    func testGPX() {
        let out = TrackFormat.gpx(SkiDay().stand(2).samples, name: "Test")
        XCTAssertTrue(out.hasPrefix("<?xml"))
        XCTAssertTrue(out.contains("<trkpt lat=\"46.5\" lon=\"11.8\"><ele>"))
        XCTAssertTrue(out.contains("<time>2025-12-06T05:46:41Z</time>"))
    }
}
