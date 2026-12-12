import Foundation

/// One GPS fix plus what the other sensors knew at that moment. One line of the track file.
public struct Sample: Equatable {
    public var t: Int64         // epoch ms
    public var lat: Double
    public var lon: Double
    public var alt: Double      // GPS altitude above sea level, m
    public var baro: Double?    // barometric altitude, m; nil when there is no barometer
    public var speed: Double    // m/s
    public var acc: Double      // horizontal accuracy, m
    public var turns: Int       // turn counter since the start of the recording

    public init(t: Int64, lat: Double, lon: Double, alt: Double, baro: Double?, speed: Double, acc: Double, turns: Int) {
        self.t = t
        self.lat = lat
        self.lon = lon
        self.alt = alt
        self.baro = baro
        self.speed = speed
        self.acc = acc
        self.turns = turns
    }
}

public enum Phase: Int { case idle, run, lift }

public struct RunStats: Codable, Equatable, Identifiable {
    public var number: Int
    public var start: Int64
    public var end: Int64
    public var distance: Double   // m, only while moving
    public var movingMs: Int64    // time without stops
    public var maxSpeed: Double   // m/s
    public var vertical: Double   // m
    public var turns: Int

    public init(
        number: Int, start: Int64, end: Int64, distance: Double, movingMs: Int64, maxSpeed: Double, vertical: Double, turns: Int
    ) {
        self.number = number
        self.start = start
        self.end = end
        self.distance = distance
        self.movingMs = movingMs
        self.maxSpeed = maxSpeed
        self.vertical = vertical
        self.turns = turns
    }

    public var id: Int { number }

    /// Average speed without stops, m/s.
    public var avgSpeed: Double { movingMs > 0 ? distance / (Double(movingMs) / 1000) : 0 }
    public var turnsPerMinute: Double { movingMs > 0 ? Double(turns) / (Double(movingMs) / 60_000) : 0 }
}

/// The sums of several runs: a day or a season.
public struct Totals: Equatable {
    public var runs: Int
    public var distance: Double   // m
    public var movingMs: Int64
    public var vertical: Double   // m
    public var turns: Int
    public var maxSpeed: Double   // m/s, the fastest run

    public init(_ runs: [RunStats]) {
        self.runs = runs.count
        distance = runs.reduce(0) { $0 + $1.distance }
        movingMs = runs.reduce(0) { $0 + $1.movingMs }
        vertical = runs.reduce(0) { $0 + $1.vertical }
        turns = runs.reduce(0) { $0 + $1.turns }
        maxSpeed = runs.map(\.maxSpeed).max() ?? 0
    }

    /// Average speed without stops, m/s.
    public var avgSpeed: Double { movingMs > 0 ? distance / (Double(movingMs) / 1000) : 0 }
}

/// Barometric altitude in the standard atmosphere, m. Only differences matter to the detector.
public func pressureToAltitude(hPa: Double) -> Double {
    44330 * (1 - pow(hPa / 1013.25, 1 / 5.255))
}

/// Distance between two fixes, m.
public func haversine(_ a: Sample, _ b: Sample) -> Double {
    let rad = Double.pi / 180
    let dLat = (b.lat - a.lat) * rad
    let dLon = (b.lon - a.lon) * rad
    let x = pow(sin(dLat / 2), 2) + cos(a.lat * rad) * cos(b.lat * rad) * pow(sin(dLon / 2), 2)
    return 2 * 6_371_000 * asin(sqrt(x))
}

/// Russian plural: 1 поворот, 2 поворота, 5 поворотов.
public func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
    if (11...14).contains(n % 100) { return many }
    switch n % 10 {
    case 1: return one
    case 2...4: return few
    default: return many
    }
}
