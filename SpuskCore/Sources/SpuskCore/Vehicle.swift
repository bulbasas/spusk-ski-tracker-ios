import Foundation

/// Finds rides in a car, a bus or a train. They are not runs, however far down they go.
///
/// A minute and a half at 50 km/h or more on a grade below 6 % is a road, not a slope: no skier keeps
/// that speed on such a flat, and no lift is that fast. The ride lasts from stop to stop, so the steep
/// part of the road before it belongs to the ride too.
public final class VehicleDetector {
    private static let window: Int64 = 90_000
    private static let speed = 14.0     // m/s, average over the window
    private static let grade = 0.06
    private static let stopSpeed = 1.0  // m/s

    public private(set) var rides: [ClosedRange<Int64>] = []
    /// A ride is going on now.
    public private(set) var riding = false
    /// Where the ride that is going on began.
    public private(set) var origin: Sample?

    /// The last fix without movement.
    public private(set) var lastStop: Sample?

    private var recent: [Sample] = []

    public init() {}

    public func add(_ s: Sample) {
        if s.acc > RunDetector.maxAccuracy || s.t <= (recent.last?.t ?? 0) { return }
        recent.append(s)
        while recent.count > 2, recent[1].t <= s.t - Self.window { recent.removeFirst() }
        if s.speed < Self.stopSpeed {
            lastStop = s
            riding = false
            origin = nil
        } else if riding {
            rides[rides.count - 1] = rides[rides.count - 1].lowerBound...s.t
        } else if isRoad(), let from = lastStop ?? recent.first {
            rides.append(from.t...s.t)
            riding = true
            origin = from
        }
    }

    private func isRoad() -> Bool {
        guard let first = recent.first, let last = recent.last, last.t - first.t >= Self.window else { return false }
        var distance = 0.0
        for i in 1..<recent.count { distance += haversine(recent[i - 1], recent[i]) }
        // GPS altitude when a part of the window has no barometer: the two do not mix
        let barometer = recent.allSatisfy { $0.baro != nil }
        let heights = recent.map { barometer ? $0.baro ?? $0.alt : $0.alt }
        let climb = (heights.max() ?? 0) - (heights.min() ?? 0)
        return distance / (Double(last.t - first.t) / 1000) >= Self.speed && climb < Self.grade * distance
    }
}
