import Foundation

/// Runs and lifts of a whole day. A ride in a car or a bus cuts the track in two: it ends the run
/// before it at the last stop and is not counted at all, and the detection starts anew after it.
public final class DayDetector {
    public let vehicle = VehicleDetector()

    private let onRunFinished: (RunStats) -> Void
    private var done: [RunStats] = []    // runs of the parts that are over
    private var doneLiftMs: Int64 = 0
    private var live = RunDetector()     // sees every fix of this part at once
    // A ride is noticed a minute and a half after it began, so this one sees the fixes only at the
    // next stop, when it is clear that they were not a ride.
    private var settled = RunDetector()
    private var pending: [Sample] = []   // seen by `live` only
    private var reported = 0             // runs of this part that `onRunFinished` knows

    public init(onRunFinished: @escaping (RunStats) -> Void = { _ in }) {
        self.onRunFinished = onRunFinished
    }

    public var runs: [RunStats] { (done + live.runs).numbered() }
    public var phase: Phase { vehicle.riding ? .idle : live.phase }
    public var liftMs: Int64 { doneLiftMs + live.liftMs }

    /// The run that is going on now, or nil.
    public var current: RunStats? {
        var run = live.current
        run?.number += done.count
        return run
    }

    public func add(_ s: Sample) {
        let wasRiding = vehicle.riding
        vehicle.add(s)
        if vehicle.riding {
            if !wasRiding { endPart(settled) }
            return
        }
        live.add(s)
        report(live.runs)
        pending.append(s)
        if vehicle.lastStop?.t == s.t {
            pending.forEach(settled.add)
            pending = []
        }
    }

    /// Call when the recording stops: closes the run that is still going on.
    public func finish() {
        reported = .max // nobody waits for the news any more
        endPart(live)
    }

    private func endPart(_ detector: RunDetector) {
        detector.finish()
        report(detector.runs)
        done += detector.runs
        doneLiftMs += detector.liftMs
        live = RunDetector()
        settled = RunDetector()
        pending = []
        reported = 0
    }

    private func report(_ finished: [RunStats]) {
        for (i, var run) in finished.enumerated().dropFirst(reported) {
            run.number = done.count + i + 1
            onRunFinished(run)
        }
        reported = max(reported, finished.count)
    }
}

extension [RunStats] {
    func numbered() -> [RunStats] {
        var runs = self
        for i in runs.indices { runs[i].number = i + 1 }
        return runs
    }
}

/// A finished recording, counted from its track.
public struct Day: Equatable {
    public var start: Int64
    public var end: Int64
    public var liftMs: Int64
    public var runs: [RunStats]
    public var rides: Int   // rides in a car or a bus that were left out

    /// Nil when the track is empty. `hidden` holds the start times of the runs that the user removed.
    public init?(_ samples: [Sample], hidden: Set<Int64> = []) {
        guard let first = samples.first, let last = samples.last else { return nil }
        let detector = DayDetector()
        samples.forEach(detector.add)
        detector.finish()
        let rides = detector.vehicle.rides
        let all = detector.runs
        // The road to the mountain and the road home are not a part of the day.
        let road = all.first.flatMap { run in rides.last { $0.upperBound <= run.start } }
        let home = rides.first { $0.lowerBound >= all.last?.end ?? .min }
        start = road?.upperBound ?? first.t
        end = home?.lowerBound ?? last.t
        liftMs = detector.liftMs
        runs = all.filter { !hidden.contains($0.start) }.numbered()
        self.rides = rides.count
    }
}
