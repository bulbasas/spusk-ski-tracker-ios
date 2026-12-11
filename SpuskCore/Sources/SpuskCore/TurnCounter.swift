import Foundation

/// Counts turns from the heading. A turn is a swing of at least `minSwing` degrees to one side;
/// the next one is counted when the heading has swung back by the same amount.
///
/// The heading is relative: the gyroscope rate around the vertical axis is integrated. A slow gyro
/// drift does not matter, because only swings of a few seconds are compared. How the phone lies in
/// the pocket does not matter either: the rate is projected on the vertical.
public final class TurnCounter {
    public private(set) var count = 0

    private let minSwing: Double
    private var heading = 0.0
    private var high = 0.0
    private var low = 0.0
    private var side = 0            // +1 left, -1 right, 0 not known yet
    private var lastBearing: Double?

    public init(minSwing: Double = 20) {
        self.minSwing = minSwing
    }

    /// `rate` is the rotation around the vertical, rad/s; `dt` is the time since the previous call, s.
    public func addRate(_ rate: Double, dt: Double) {
        move(rate * dt * 180 / .pi)
    }

    /// Fallback without a gyroscope: GPS course, degrees 0..<360. Sees only long turns.
    public func addBearing(_ bearing: Double) {
        if let lastBearing {
            move((bearing - lastBearing + 540).truncatingRemainder(dividingBy: 360) - 180)
        }
        lastBearing = bearing
    }

    /// Call while standing or moving slowly: looking around is not a turn.
    public func idle() {
        high = heading
        low = heading
        side = 0
        lastBearing = nil
    }

    private func move(_ degrees: Double) {
        heading += degrees
        high = max(high, heading)
        low = min(low, heading)
        if side <= 0, heading - low >= minSwing {
            side = 1
            high = heading
            count += 1
        } else if side >= 0, high - heading >= minSwing {
            side = -1
            low = heading
            count += 1
        }
    }
}

/// Rotation rate around the vertical, rad/s. `up` is any vector that points up in the axes of the phone.
public func verticalRate(rotation: SIMD3<Double>, up: SIMD3<Double>) -> Double {
    let norm = (up * up).sum().squareRoot()
    return norm > 0.1 ? (rotation * up).sum() / norm : 0
}
