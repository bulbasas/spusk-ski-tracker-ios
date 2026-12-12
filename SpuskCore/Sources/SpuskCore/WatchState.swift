import Foundation

/// What the iPhone tells the watch once a second. The watch counts nothing: it shows this.
public struct WatchState: Equatable {
    public var recording: Bool
    public var at: Int64        // the clock of the iPhone, epoch ms
    public var phase: Phase
    public var speed: Double?   // m/s now; nil without a fresh GPS fix
    public var run: Int         // the run that `avg` and `max` belong to; 0 before the first one
    public var going: Bool      // that run is still going on
    public var avg: Double      // m/s, without stops
    public var max: Double      // m/s
    public var dayMax: Double   // m/s

    public init(
        recording: Bool, at: Int64, phase: Phase = .idle, speed: Double? = nil, run: Int = 0, going: Bool = false,
        avg: Double = 0, max: Double = 0, dayMax: Double = 0
    ) {
        self.recording = recording
        self.at = at
        self.phase = phase
        self.speed = speed
        self.run = run
        self.going = going
        self.avg = avg
        self.max = max
        self.dayMax = dayMax
    }

    /// For WatchConnectivity, which takes only property list values.
    public var message: [String: Any] {
        var m: [String: Any] = [
            "recording": recording, "at": at, "phase": phase.rawValue, "run": run, "going": going,
            "avg": avg, "max": max, "dayMax": dayMax,
        ]
        m["speed"] = speed
        return m
    }

    /// Nil for a message of another version of the app.
    public init?(message m: [String: Any]) {
        guard let recording = m["recording"] as? Bool, let at = m["at"] as? Int64,
              let phase = (m["phase"] as? Int).flatMap(Phase.init), let run = m["run"] as? Int,
              let going = m["going"] as? Bool, let avg = m["avg"] as? Double, let max = m["max"] as? Double,
              let dayMax = m["dayMax"] as? Double
        else { return nil }
        self.init(
            recording: recording, at: at, phase: phase, speed: m["speed"] as? Double, run: run, going: going,
            avg: avg, max: max, dayMax: dayMax
        )
    }
}
