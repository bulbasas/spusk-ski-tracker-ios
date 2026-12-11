import SpuskCore
import SwiftUI

struct Value {
    var text: String
    var unit = ""
    var label: String
}

/// One coloured row. The user picks which of `values` is the main one; the others open under it.
struct Metric: Identifiable {
    var id: String
    var title: String
    var color: Color
    var icon: String
    var values: [Value]

    static let none = "—"

    static func list(_ s: TrackState, now: Int64) -> [Metric] {
        let run = s.shown
        let all = s.allRuns
        let fresh = now - s.lastFixAt < 5000
        func distance(_ m: Double?, _ label: String) -> Value {
            guard let m else { return Value(text: none, unit: "м", label: label) }
            let d = Format.distance(m)
            return Value(text: d.text, unit: d.unit, label: label)
        }
        return [
            Metric(id: "speed", title: "Скорость", color: .speed, icon: "speedometer", values: [
                Value(text: run.map { Format.speed($0.avgSpeed) } ?? none, unit: "км/ч", label: "средняя"),
                Value(text: run.map { Format.speed($0.maxSpeed) } ?? none, unit: "км/ч", label: "максимальная"),
                Value(text: fresh ? Format.speed(s.speed) : none, unit: "км/ч", label: "сейчас"),
                Value(text: all.map(\.maxSpeed).max().map(Format.speed) ?? none, unit: "км/ч", label: "макс. за день"),
            ]),
            Metric(id: "vertical", title: "Перепад", color: .vertical, icon: "arrow.down", values: [
                Value(text: run.map { Format.int($0.vertical) } ?? none, unit: "м", label: "спуск"),
                Value(text: Format.int(all.sum(\.vertical)), unit: "м", label: "за день"),
                Value(text: s.altitude.map(Format.int) ?? none, unit: "м", label: "высота сейчас"),
            ]),
            Metric(id: "distance", title: "Дистанция", color: .blueAccent, icon: "arrow.right", values: [
                distance(run?.distance, "спуск"),
                distance(all.sum(\.distance), "за день"),
            ]),
            Metric(id: "turns", title: "Повороты", color: .turns, icon: "point.bottomleft.forward.to.point.topright.scurvepath", values: [
                Value(text: run.map { String($0.turns) } ?? none, label: "спуск"),
                Value(text: run.map { Format.one($0.turnsPerMinute) } ?? none, label: "в минуту"),
                Value(text: String(all.sum(\.turns)), label: "за день"),
            ]),
            Metric(id: "time", title: "Время", color: .time, icon: "clock", values: [
                Value(text: run.map { Format.time($0.movingMs) } ?? none, label: "спуск"),
                Value(text: Format.time(all.sum(\.movingMs)), label: "на спусках за день"),
                Value(text: Format.time(s.liftMs), label: "на подъёмах"),
                Value(text: Format.time(now - s.startedAt), label: "вся запись"),
            ]),
        ]
    }
}

extension [RunStats] {
    func sum<T: AdditiveArithmetic>(_ value: (RunStats) -> T) -> T { reduce(.zero) { $0 + value($1) } }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255
        )
    }

    static let speed = Color(hex: 0x62E3E0)
    static let vertical = Color(hex: 0x9BE870)
    static let blueAccent = Color(hex: 0x5EB1FF)
    static let turns = Color(hex: 0xFF9D5C)
    static let time = Color(hex: 0xFFE155)
    static let stop = Color(hex: 0xFF6B5C)
    static let dim = Color(hex: 0x9A9EA6)
    static let panel = Color(hex: 0x15181D)
}
