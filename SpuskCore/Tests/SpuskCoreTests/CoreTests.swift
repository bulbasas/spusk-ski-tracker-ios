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
        XCTAssertTrue(runPhrase(run, withTurns: false, record: true).hasSuffix("в час. Рекорд сезона."))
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

    // MARK: - Rides

    func testTheRoadToTheMountainAndHomeIsNotCounted() throws {
        var said: [Int] = []
        let live = DayDetector { said.append($0.number) }
        let samples = SkiDay().drive(600, speed: 20).stand(60)
            .lift(300).stand(40).run(300, 120, 12).stand(90)
            .lift(300).stand(10).run(300, 60, 22).stand(120)
            .drive(60, speed: 12, climb: -1)   // a steep road: it would be a run
            .drive(600, speed: 22).stand(30)
            .samples
        samples.forEach(live.add)
        XCTAssertEqual(said, [1, 2])
        XCTAssertEqual(live.runs.count, 2)

        let day = try XCTUnwrap(Day(samples))
        XCTAssertEqual(day.rides, 2)
        XCTAssertEqual(day.runs.map(\.number), [1, 2])
        near(300, day.runs[1].vertical, 8)
        near(22.5, day.runs[1].maxSpeed, 0.6)
        near(900, Double(day.end - day.start) / 1000, 3)
        near(300, Double(day.liftMs) / 1000, 15)
    }

    func testABusBetweenTwoLiftsEndsTheRun() throws {
        let day = try XCTUnwrap(Day(
            SkiDay().lift(300).stand(20).run(300, 120, 12).stand(30)
                .drive(300, speed: 18, climb: -0.3).stand(30)
                .lift(300).stand(10).run(300, 60, 22).stand(60)
                .samples
        ))
        XCTAssertEqual(day.rides, 1)
        XCTAssertEqual(day.runs.count, 2)
        near(300, try XCTUnwrap(day.runs.first).vertical, 8)
        near(1440, try XCTUnwrap(day.runs.first).distance, 60)
    }

    func testFastSkiingIsNotARide() {
        let day = SkiDay().lift(600).stand(10).run(300, 60, 22).run(300, 40, 30).stand(20).lift(100)
        let vehicle = VehicleDetector()
        day.samples.forEach(vehicle.add)
        XCTAssertEqual(vehicle.rides, [])
        // the same answer as without the search for rides
        XCTAssertEqual(Day(day.samples)?.runs, day.detect().runs)
    }

    func testRemovedRun() throws {
        let samples = SkiDay().lift(200).run(200, 60, 15).stand(60).lift(200).run(200, 50, 18).stand(60).lift(50).samples
        let all = try XCTUnwrap(Day(samples)).runs
        XCTAssertEqual(all.count, 2)
        let left = try XCTUnwrap(Day(samples, hidden: [all[0].start])).runs
        XCTAssertEqual(left.count, 1)
        XCTAssertEqual(left[0].number, 1)
        XCTAssertEqual(left[0].start, all[1].start)
    }

    // MARK: - Totals and the season

    private func ski(_ day: Int, month: Int = 12, year: Int = 2026, vertical: Double, maxSpeed: Double) -> RunStats {
        let start = DateComponents(calendar: utc, year: year, month: month, day: day, hour: 10).date ?? .distantPast
        return RunStats(
            number: 1, start: Int64(start.timeIntervalSince1970 * 1000), end: 0, distance: 1000, movingMs: 100_000,
            maxSpeed: maxSpeed, vertical: vertical, turns: 10
        )
    }

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    func testTotals() {
        let t = Totals([ski(1, vertical: 300, maxSpeed: 15), ski(1, vertical: 200, maxSpeed: 20)])
        XCTAssertEqual(t.runs, 2)
        near(500, t.vertical, 1e-6)
        near(2000, t.distance, 1e-6)
        near(10, t.avgSpeed, 1e-6)
        near(20, t.maxSpeed, 1e-6)
        XCTAssertEqual(t.turns, 20)
        XCTAssertEqual(Totals([]).avgSpeed, 0)
    }

    func testSeasonsRunFromJulyToJune() throws {
        func recording(_ runs: RunStats...) -> DayStats { DayStats(start: runs[0].start, runs: runs) }
        let seasons = Season.all([
            recording(ski(20, vertical: 300, maxSpeed: 15), ski(20, vertical: 300, maxSpeed: 21)),
            recording(ski(20, vertical: 100, maxSpeed: 12)),   // the same day after the lunch
            recording(ski(5, month: 3, year: 2027, vertical: 500, maxSpeed: 18)),
            recording(ski(5, month: 3, year: 2026, vertical: 400, maxSpeed: 25)),
        ], calendar: utc)
        XCTAssertEqual(seasons.map(\.name), ["2026/27", "2025/26"])
        let s = try XCTUnwrap(seasons.first)
        XCTAssertEqual(s.days, 2)
        XCTAssertEqual(s.recordings.count, 3)
        XCTAssertEqual(s.recordings[0].start, ski(5, month: 3, year: 2027, vertical: 0, maxSpeed: 0).start)
        XCTAssertEqual(s.totals.runs, 4)
        near(21, try XCTUnwrap(s.fastest).value, 1e-6)
        near(700, try XCTUnwrap(s.biggestDay).value, 1e-6)
        near(3, try XCTUnwrap(s.mostRuns).value, 1e-6)
        XCTAssertEqual(Season.year(of: ski(30, month: 6, year: 2027, vertical: 0, maxSpeed: 0).start, calendar: utc), 2026)
        XCTAssertEqual(Season.year(of: ski(1, month: 7, year: 2027, vertical: 0, maxSpeed: 0).start, calendar: utc), 2027)
    }

    // MARK: - The map, the charts, the import

    func testTrackIsCutByRunsAndSpeed() throws {
        let day = SkiDay().lift(300).stand(20).run(300, 100, 12).stand(60).lift(60)
        let parts = Track.parts(day.samples, runs: day.detect().runs)
        XCTAssertNil(try XCTUnwrap(parts.first).band)   // the lift
        XCTAssertNil(try XCTUnwrap(parts.last).band)
        XCTAssertEqual(parts.compactMap(\.band).max(), 1) // 43 km/h
        for (a, b) in zip(parts, parts.dropFirst()) { XCTAssertEqual(a.places.last, b.places.first) }
        XCTAssertLessThan(parts[0].places.count, 120)   // 220 fixes, a point per 10 m
        let fast = try XCTUnwrap(parts.first { $0.band == 1 })
        XCTAssertGreaterThan(fast.places.count, 85)     // 12 m between the fixes: all are kept
        XCTAssertLessThan(fast.places.count, 105)
    }

    func testProfile() throws {
        let day = SkiDay().stand(30).lift(300).stand(20).run(300, 100, 12).stand(60)
        let profile = Track.profile(day.samples, count: 50)
        XCTAssertLessThanOrEqual(profile.count, 50)
        XCTAssertGreaterThan(profile.count, 40)
        near(1500, try XCTUnwrap(profile.first).altitude, 6)   // the barometer says 1537
        near(1800, profile.map(\.altitude).max() ?? 0, 6)
        near(12.5, profile.map(\.speed).max() ?? 0, 1)
        XCTAssertEqual(Track.profile([]), [])
    }

    func testGPXOfAnotherApp() throws {
        let day = SkiDay(barometer: false).stand(120)
            .lift(250).stand(60).run(250, 100, 13).stand(120)
            .lift(250).stand(60).run(250, 80, 16).stand(60)
        let samples = TrackFormat.fromGPX(TrackFormat.gpx(day.samples, name: "Test"))
        XCTAssertEqual(samples.count, day.samples.count)
        let runs = try XCTUnwrap(Day(samples)).runs
        XCTAssertEqual(runs.count, 2)
        near(13, try XCTUnwrap(runs.first).avgSpeed, 1)
        near(250, try XCTUnwrap(runs.first).vertical, 25)

        let other = TrackFormat.fromGPX("""
            <trkpt lon='11.8' lat='46.5'><ele> 1500.5 </ele><time>2026-12-12T09:30:00.250Z</time></trkpt>
            <trkpt lat="46.5001" lon="11.8"><time>2026-12-12T09:30:02Z</time></trkpt>
            <trkpt lat="46.5002" lon="11.8"></trkpt>
            """)
        XCTAssertEqual(other.count, 2)
        XCTAssertEqual(other[0].t, 1_797_067_800_250)
        near(1500.5, other[0].alt, 1e-6)
        near(6.35, other[1].speed, 0.05)   // 11.1 m in 1.75 s
    }

    func testWatchMessage() throws {
        let state = WatchState(
            recording: true, at: 1_797_067_800_250, phase: .lift, speed: 13.14, run: 3, going: false,
            avg: 10.58, max: 14.6, dayMax: 17
        )
        // WatchConnectivity carries the message as a property list
        let data = try PropertyListSerialization.data(fromPropertyList: state.message, format: .binary, options: 0)
        let received = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        XCTAssertEqual(WatchState(message: received), state)

        let noFix = WatchState(recording: true, at: 5)
        XCTAssertNil(noFix.message["speed"])
        XCTAssertEqual(WatchState(message: noFix.message), noFix)
        XCTAssertNil(WatchState(message: ["recording": true]))
    }
}
