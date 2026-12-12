import Foundation
import SpuskCore

enum Format {
    private static let ru = Locale(identifier: "ru_RU")

    /// m/s to km/h, one decimal: 38,4.
    static func speed(_ metersPerSecond: Double) -> String { one(metersPerSecond * 3.6) }
    static func int(_ v: Double) -> String { String(Int(v.rounded())) }
    static func one(_ v: Double) -> String { String(format: "%.1f", locale: ru, v) }

    /// Value and unit: 850 м, 1,44 км.
    static func distance(_ m: Double) -> (text: String, unit: String) {
        m < 1000 ? (int(m), "м") : (String(format: "%.2f", locale: ru, m / 1000), "км")
    }

    static func km(_ m: Double) -> String { String(format: "%.2f", locale: ru, m / 1000) }

    /// 4:08, 2:45:08.
    static func time(_ ms: Int64) -> String {
        let s = ms / 1000
        return s < 3600
            ? String(format: "%lld:%02lld", s / 60, s % 60)
            : String(format: "%lld:%02lld:%02lld", s / 3600, s / 60 % 60, s % 60)
    }

    static func clock(_ t: Int64) -> String { clockFormat.string(from: Date(ms: t)) }
    static func day(_ t: Int64) -> String { dayFormat.string(from: Date(ms: t)) }
    /// 12 декабря.
    static func dayMonth(_ t: Int64) -> String { dayMonthFormat.string(from: Date(ms: t)) }
    /// 12.12.
    static func numeric(_ t: Int64) -> String { numericFormat.string(from: Date(ms: t)) }
    static func turns(_ n: Int) -> String { "\(n) \(plural(n, "поворот", "поворота", "поворотов"))" }
    static func runs(_ n: Int) -> String { "\(n) \(plural(n, "спуск", "спуска", "спусков"))" }
    static func days(_ n: Int) -> String { "\(n) \(plural(n, "день", "дня", "дней"))" }

    private static let clockFormat = formatter("HH:mm")
    private static let dayFormat = formatter("d MMMM yyyy, EEEE")
    private static let dayMonthFormat = formatter("d MMMM")
    private static let numericFormat = formatter("dd.MM")

    private static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = ru
        f.dateFormat = format
        return f
    }
}

extension TrackState {
    var title: String {
        if let current { return "Спуск \(current.number) · сейчас" }
        if !runs.isEmpty { return "Спуск \(runs.count) · последний" }
        return phase == .lift ? "Подъём" : "Спусков ещё не было"
    }
}
