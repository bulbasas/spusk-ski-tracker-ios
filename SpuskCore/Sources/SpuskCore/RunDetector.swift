import Foundation

/// Splits a track into runs and lifts.
///
/// The altitude is followed as a zigzag. A run begins after a drop of `startDrop` from the last high
/// point, a lift begins after a rise of `liftRise` from the last low point. The borders are then moved
/// back to the real high and low points, so the run does not include the first metres of the lift or
/// the queue at the bottom. Short climbs inside a run are below the threshold and do not cut it.
///
/// With a barometer the thresholds are small. GPS altitude alone is noisy, so they are doubled.
public final class RunDetector {
    public static let maxAccuracy = 35.0     // m, worse fixes are ignored
    private static let movingSpeed = 1.0     // m/s, slower is a stop
    private static let stillSpeed = 0.7
    private static let runSpeed = 2.2        // m/s, faster than walking in ski boots

    private struct Point {
        let s: Sample
        let h: Double
    }

    public private(set) var runs: [RunStats] = []
    public private(set) var phase = Phase.idle

    private let onRunFinished: (RunStats) -> Void
    private var liftMsDone: Int64 = 0
    private var liftStart: Int64 = 0
    private var lastT: Int64 = 0

    // Run: points since its start. Otherwise: points since about the last high point.
    private var buf: [Point] = []
    private var h = Double.nan        // smoothed altitude
    private var baroMode = false
    private var extreme = 0.0         // highest point while not in a run, lowest point in a run
    private var extremeIdx = 0        // last point within 1 m of it
    private var stillSince: Int64 = 0

    private var startDrop: Double { baroMode ? 8 : 15 }
    private var liftRise: Double { baroMode ? 10 : 20 }
    private var last: Int { buf.count - 1 }

    public init(onRunFinished: @escaping (RunStats) -> Void = { _ in }) {
        self.onRunFinished = onRunFinished
    }

    /// Time spent on lifts, ms, including the lift that is going on now.
    public var liftMs: Int64 { liftMsDone + (phase == .lift ? lastT - liftStart : 0) }

    /// The run that is going on now, or nil.
    public var current: RunStats? { phase == .run ? stats(to: last) : nil }

    public func add(_ s: Sample) {
        if s.acc > Self.maxAccuracy || s.t <= lastT { return }
        let dt = Double(s.t - lastT) / 1000
        lastT = s.t

        let raw = s.baro ?? s.alt
        if h.isNaN || (s.baro != nil) != baroMode {
            // first point, or the altitude source changed: the old heights mean nothing now
            baroMode = s.baro != nil
            h = raw
            if phase == .lift { liftMsDone += s.t - liftStart }
            phase = .idle
            buf = [Point(s: s, h: h)]
            anchor()
            stillSince = s.t
            return
        }
        h += (1 - exp(-dt / (baroMode ? 2 : 5))) * (raw - h)
        buf.append(Point(s: s, h: h))
        if s.speed >= Self.stillSpeed { stillSince = s.t }

        if phase == .run { inRun(s) } else { outsideRun(s) }
    }

    private func outsideRun(_ s: Sample) {
        if h >= extreme - 1 {
            extreme = max(extreme, h)
            extremeIdx = last
        }
        // Standing still: pressure drifts with the weather, so forget the old high point.
        if s.t - stillSince > 30_000 { anchor() }

        if extreme - h >= startDrop {
            if maxSpeed(from: extremeIdx, to: last) >= Self.runSpeed { startRun() } else { anchor() } // walking down
        }
        if extremeIdx > 600 {
            buf.removeFirst(extremeIdx)
            extremeIdx = 0
        }
    }

    private func startRun() {
        var start = extremeIdx
        while start < last, buf[start].s.speed < Self.movingSpeed { start += 1 }
        if phase == .lift { liftMsDone += buf[start].s.t - liftStart }
        buf.removeFirst(start)
        phase = .run
        anchor()
    }

    private func inRun(_ s: Sample) {
        if h <= extreme + 1 {
            extreme = min(extreme, h)
            extremeIdx = last
        }
        let rise = h - extreme
        if rise >= liftRise {
            let seconds = Double(s.t - buf[extremeIdx].s.t) / 1000
            if rise / seconds >= 0.04 { finishRun() } else { anchor() } // slower than any lift: weather
        }
    }

    private func finishRun() {
        let end = trimmedEnd()
        let run = stats(to: end)
        liftStart = buf[end].s.t
        phase = .lift
        buf.removeFirst(extremeIdx)
        anchor()
        if run.vertical >= 8, run.distance >= 50 {
            runs.append(run)
            onRunFinished(run)
        }
    }

    /// Call when the recording stops: closes the run that is still going on.
    public func finish() {
        if phase == .run { finishRun() } else { liftMsDone = liftMs }
        phase = .idle
    }

    /// The run ends at the first stop at the bottom, or where the climb begins if there was none.
    private func trimmedEnd() -> Int {
        var i = buf.firstIndex { $0.h <= extreme + 2 } ?? extremeIdx
        while i < extremeIdx {
            var j = i
            while j <= extremeIdx, buf[j].s.speed < Self.movingSpeed { j += 1 }
            if j > i, buf[min(j, extremeIdx)].s.t - buf[i].s.t >= 3000 { return i }
            i = max(j, i + 1)
        }
        return extremeIdx
    }

    private func anchor() {
        extreme = h
        extremeIdx = last
    }

    private func stats(to: Int) -> RunStats {
        var distance = 0.0
        var moving: Int64 = 0
        for i in stride(from: 1, through: to, by: 1) {
            let a = buf[i - 1].s
            let b = buf[i].s
            let ms = b.t - a.t
            let d = ms > 5000 ? haversine(a, b) : (a.speed + b.speed) / 2 * Double(ms) / 1000
            if d / (Double(ms) / 1000) >= Self.movingSpeed {
                distance += d
                moving += ms
            }
        }
        let first = buf[0]
        let end = buf[to]
        return RunStats(
            number: runs.count + 1,
            start: first.s.t,
            end: end.s.t,
            distance: distance,
            movingMs: moving,
            maxSpeed: maxSpeed(from: 0, to: to),
            vertical: max(0, first.h - end.h),
            turns: end.s.turns - first.s.turns
        )
    }

    /// Median of three neighbours, so one wrong GPS speed cannot become the record.
    private func maxSpeed(from: Int, to: Int) -> Double {
        var top = 0.0
        for i in stride(from: from + 1, to: to, by: 1) {
            let a = buf[i - 1].s.speed
            let b = buf[i].s.speed
            let c = buf[i + 1].s.speed
            top = max(top, max(min(a, b), min(max(a, b), c)))
        }
        return top
    }
}
