import Foundation

/// One recording as the season sees it.
public struct DayStats: Equatable {
    public var start: Int64
    public var runs: [RunStats]

    public init(start: Int64, runs: [RunStats]) {
        self.start = start
        self.runs = runs
    }
}

public struct Record: Equatable {
    public var value: Double
    public var at: Int64
}

/// A winter: July to June, so that it is not cut in two at the New Year.
public struct Season: Equatable {
    public var year: Int              // 2026 is the winter 2026/27
    public var recordings: [DayStats] // the newest first
    public var days: Int              // calendar days with at least one run
    public var totals: Totals
    public var fastest: Record?       // m/s, one run
    public var longestRun: Record?    // m
    public var biggestDay: Record?    // m of vertical in one calendar day
    public var mostRuns: Record?      // runs in one calendar day

    public var name: String { "\(year)/\(String(format: "%02d", (year + 1) % 100))" }

    /// The seasons of all the recordings, the newest first.
    public static func all(_ recordings: [DayStats], calendar: Calendar = .current) -> [Season] {
        Dictionary(grouping: recordings) { year(of: $0.start, calendar: calendar) }
            .map { Season(year: $0.key, recordings: $0.value, calendar: calendar) }
            .sorted { $0.year > $1.year }
    }

    public static func year(of t: Int64, calendar: Calendar = .current) -> Int {
        let c = calendar.dateComponents([.year, .month], from: Date(timeIntervalSince1970: Double(t) / 1000))
        return (c.year ?? 0) - ((c.month ?? 7) < 7 ? 1 : 0)
    }

    private init(year: Int, recordings: [DayStats], calendar: Calendar) {
        self.year = year
        self.recordings = recordings.sorted { $0.start > $1.start }
        let runs = recordings.flatMap(\.runs)
        let byDay = Dictionary(grouping: runs) {
            calendar.startOfDay(for: Date(timeIntervalSince1970: Double($0.start) / 1000))
        }
        func best(_ value: (RunStats) -> Double) -> Record? {
            runs.max { value($0) < value($1) }.map { Record(value: value($0), at: $0.start) }
        }
        func bestDay(_ value: ([RunStats]) -> Double) -> Record? {
            byDay.values.max { value($0) < value($1) }.map { Record(value: value($0), at: $0[0].start) }
        }
        days = byDay.count
        totals = Totals(runs)
        fastest = best(\.maxSpeed)
        longestRun = best(\.distance)
        biggestDay = bestDay { Totals($0).vertical }
        mostRuns = bestDay { Double($0.count) }
    }
}
