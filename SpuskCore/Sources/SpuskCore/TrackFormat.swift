import Foundation

/// The track file: one CSV line per GPS fix, appended as it arrives, so a crash loses nothing.
/// The same format as in the Android app.
public enum TrackFormat {
    public static let header = "time,lat,lon,alt,baro,speed,accuracy,turns"

    public static func line(_ s: Sample) -> String {
        let baro = s.baro.map { "\(round2($0))" } ?? ""
        return "\(s.t),\(s.lat),\(s.lon),\(round2(s.alt)),\(baro),\(round2(s.speed)),\(round2(s.acc)),\(s.turns)"
    }

    private static func round2(_ v: Double) -> Double { (v * 100).rounded() / 100 }

    /// Nil for the header and for a line cut off by a crash.
    public static func parse(_ line: some StringProtocol) -> Sample? {
        let f = line.split(separator: ",", omittingEmptySubsequences: false)
        guard f.count == 8, let t = Int64(f[0]), let lat = Double(f[1]), let lon = Double(f[2]), let alt = Double(f[3]),
              let speed = Double(f[5]), let acc = Double(f[6]), let turns = Int(f[7]) else { return nil }
        return Sample(t: t, lat: lat, lon: lon, alt: alt, baro: Double(f[4]), speed: speed, acc: acc, turns: turns)
    }

    public static func read(_ text: String) -> [Sample] {
        text.split(whereSeparator: \.isNewline).compactMap { parse($0) }
    }

    public static func gpx(_ samples: [Sample], name: String) -> String {
        var out = """
            <?xml version="1.0" encoding="UTF-8"?>
            <gpx version="1.1" creator="Spusk" xmlns="http://www.topografix.com/GPX/1/1">
            <trk><name>\(name)</name><trkseg>

            """
        for s in samples where s.acc <= RunDetector.maxAccuracy {
            let time = Date(timeIntervalSince1970: Double(s.t / 1000)).formatted(.iso8601)
            out += "<trkpt lat=\"\(s.lat)\" lon=\"\(s.lon)\"><ele>\(s.alt)</ele><time>\(time)</time></trkpt>\n"
        }
        return out + "</trkseg></trk></gpx>\n"
    }

    /// A track of another app. GPX has no speed: it is the distance from the previous point over the time.
    /// Points without a time are skipped.
    public static func fromGPX(_ text: String) -> [Sample] {
        var out: [Sample] = []
        for point in text.components(separatedBy: "<trkpt").dropFirst() {
            guard let lat = attribute("lat", point), let lon = attribute("lon", point),
                  let time = tag("time", point).flatMap(date) else { continue }
            let alt = tag("ele", point).flatMap { Double($0) } ?? 0
            var s = Sample(t: time.ms, lat: lat, lon: lon, alt: alt, baro: nil, speed: 0, acc: 10, turns: 0)
            if let last = out.last {
                if s.t <= last.t { continue }
                s.speed = haversine(last, s) / (Double(s.t - last.t) / 1000)
            }
            out.append(s)
        }
        return out
    }

    private static func attribute(_ name: String, _ point: String) -> Double? {
        guard let found = point.range(of: name + "=") else { return nil }
        return Double(point[found.upperBound...].dropFirst().prefix { $0 != "\"" && $0 != "'" })
    }

    private static func tag(_ name: String, _ point: String) -> String? {
        guard let open = point.range(of: "<\(name)>"),
              let close = point.range(of: "</\(name)>", range: open.upperBound..<point.endIndex) else { return nil }
        return point[open.upperBound..<close.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 2026-12-12T09:30:00Z, with or without parts of a second.
    private static func date(_ text: String) -> Date? {
        let f = ISO8601DateFormatter()
        if let date = f.date(from: text) { return date }
        f.formatOptions.insert(.withFractionalSeconds)
        return f.date(from: text)
    }
}

extension Date {
    var ms: Int64 { Int64((timeIntervalSince1970 * 1000).rounded()) }
}
