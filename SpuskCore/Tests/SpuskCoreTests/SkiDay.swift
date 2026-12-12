import Foundation
@testable import SpuskCore

/// A seeded generator: every test run sees the same noise.
private struct Noise {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    private mutating func uniform() -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
    }

    mutating func gaussian() -> Double {
        (-2 * log(1 - uniform())).squareRoot() * cos(2 * .pi * uniform())
    }
}

/// A made-up ski day, 1 fix per second, with noise like that of a real phone.
final class SkiDay {
    private(set) var samples: [Sample] = []
    private let barometer: Bool
    private let gpsAltNoise = 3.0
    private var noise: Noise
    private let counter = TurnCounter()
    private var t: Int64 = 1_765_000_000_000
    private var y = 0.0
    private var alt = 1500.0
    private var altWander = 0.0

    init(barometer: Bool = true, seed: UInt64 = 1) {
        self.barometer = barometer
        noise = Noise(seed: seed)
    }

    private func step(_ speed: Double, climb: Double, yaw: (Double) -> Double = { _ in 0 }) {
        for i in 0..<50 {
            if speed >= 2 {
                counter.addRate(yaw(Double(i) / 50) + noise.gaussian() * 0.3, dt: 0.02)
            } else {
                counter.idle()
            }
        }
        t += 1000
        y += speed
        alt += climb
        altWander = altWander * 0.98 + noise.gaussian() * gpsAltNoise * 0.2
        samples.append(Sample(
            t: t,
            lat: 46.5 + y / 111_195,
            lon: 11.8,
            alt: alt + altWander + noise.gaussian() * gpsAltNoise * 0.3,
            baro: barometer ? alt + 37 + noise.gaussian() * 0.4 : nil,
            speed: max(0, speed + noise.gaussian() * 0.25),
            acc: 5,
            turns: counter.count
        ))
    }

    @discardableResult func stand(_ seconds: Int, drift: Double = 0) -> SkiDay {
        for _ in 0..<seconds { step(0, climb: drift) }
        return self
    }

    @discardableResult func lift(_ vertical: Double, speed: Double = 5, climb: Double = 1.5) -> SkiDay {
        for _ in 0..<Int(vertical / climb) { step(speed, climb: climb) }
        return self
    }

    @discardableResult func walk(_ seconds: Int, climb: Double) -> SkiDay {
        for _ in 0..<seconds { step(1.3, climb: climb) }
        return self
    }

    /// A car or a bus.
    @discardableResult func drive(_ seconds: Int, speed: Double, climb: Double = 0) -> SkiDay {
        for _ in 0..<seconds { step(speed, climb: climb) }
        return self
    }

    /// `turns` full left or right arcs of +-45 degrees, evenly over the run.
    @discardableResult func run(_ vertical: Double, _ seconds: Int, _ speed: Double, turns: Int = 0) -> SkiDay {
        let w = Double.pi * Double(turns) / Double(seconds)
        for s in 0..<seconds {
            // heading = 45 * cos(w t): each half period is one turn
            step(speed, climb: -vertical / Double(seconds)) { f in -(Double.pi / 4) * w * sin(w * (Double(s) + f)) }
        }
        return self
    }

    @discardableResult func spike(_ speed: Double) -> SkiDay {
        samples[samples.count - 1].speed = speed
        return self
    }

    func detect() -> RunDetector {
        let d = RunDetector()
        samples.forEach(d.add)
        d.finish()
        return d
    }
}
