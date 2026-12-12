import Foundation

public struct Place: Equatable {
    public var lat: Double
    public var lon: Double
}

/// A piece of the track that the map draws in one colour.
public struct TrackPart: Equatable {
    public var band: Int?   // the speed band inside a run, nil on lifts and on foot
    public var places: [Place]
}

/// One point of the altitude and speed charts.
public struct ProfilePoint: Equatable {
    public var t: Int64
    public var altitude: Double   // m above sea level
    public var speed: Double      // m/s
}

public enum Track {
    /// The borders of the speed bands, m/s: 30, 50 and 70 km/h.
    public static let bands = [30 / 3.6, 50 / 3.6, 70 / 3.6]

    /// Cuts the track where the colour changes and leaves one point per 10 m.
    public static func parts(_ samples: [Sample], runs: [RunStats]) -> [TrackPart] {
        var parts: [TrackPart] = []
        var runs = runs[...]
        var kept: Sample?
        var speed = 0.0
        for s in samples where s.acc <= RunDetector.maxAccuracy {
            while let run = runs.first, run.end < s.t { runs.removeFirst() }
            speed += 0.3 * (s.speed - speed) // or the colour would flicker at a border
            let inRun = runs.first.map { $0.start <= s.t } ?? false
            let band = inRun ? bands.filter { speed >= $0 }.count : nil
            let place = Place(lat: s.lat, lon: s.lon)
            if parts.isEmpty || parts[parts.count - 1].band != band {
                // starts where the previous part ended, so the line has no gaps
                let joint = parts.last?.places.last.map { [$0] } ?? []
                parts.append(TrackPart(band: band, places: joint + [place]))
                kept = s
            } else if let last = kept, haversine(last, s) >= 10 {
                parts[parts.count - 1].places.append(place)
                kept = s
            }
        }
        return parts
    }

    /// The day in at most `count` points: the mean altitude and the top speed of each slice of time.
    public static func profile(_ samples: [Sample], count: Int = 240) -> [ProfilePoint] {
        let good = samples.filter { $0.acc <= RunDetector.maxAccuracy }
        guard let first = good.first, let last = good.last else { return [] }
        // The barometer is smooth but knows only differences: it is put at the mean GPS altitude.
        let both = good.filter { $0.baro != nil }
        let shift = both.reduce(0) { $0 + $1.alt - ($1.baro ?? 0) } / Double(max(both.count, 1))
        let slice = max(1000, (last.t - first.t) / Int64(count) + 1)
        var out: [ProfilePoint] = []
        var n = 0.0
        for s in good {
            let t = first.t + (s.t - first.t) / slice * slice
            let h = s.baro.map { $0 + shift } ?? s.alt
            if out.isEmpty || out[out.count - 1].t != t {
                out.append(ProfilePoint(t: t, altitude: h, speed: s.speed))
                n = 1
            } else {
                n += 1
                out[out.count - 1].altitude += (h - out[out.count - 1].altitude) / n
                out[out.count - 1].speed = max(out[out.count - 1].speed, s.speed)
            }
        }
        return out
    }
}
