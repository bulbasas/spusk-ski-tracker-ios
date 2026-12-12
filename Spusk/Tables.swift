import SpuskCore
import SwiftUI

/// A plain table of numbers: a header, the rows, and the sums and averages under a line.
/// All columns have the same width, so eight of them fit on the narrowest phone.
struct NumberTable: View {
    let header: [String]
    let rows: [[String]]
    let summary: [[String]]

    var body: some View {
        Grid(horizontalSpacing: 0, verticalSpacing: 10) {
            row(header, .dim)
            Divider().overlay(Color.dim)
            ForEach(rows.indices, id: \.self) { row(rows[$0], .white) }
            Divider().overlay(Color.dim)
            ForEach(summary.indices, id: \.self) { row(summary[$0], .vertical) }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 14)
        .background(Color.panel, in: RoundedRectangle(cornerRadius: 20))
    }

    private func row(_ cells: [String], _ color: Color) -> some View {
        GridRow {
            ForEach(cells.indices, id: \.self) { i in
                Text(cells[i])
                    .font(.system(size: 14, weight: color == .dim ? .regular : .medium).monospacedDigit())
                    .foregroundStyle(i == 0 ? Color.dim : color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }
}

extension NumberTable {
    /// A day: one row per run.
    init(runs: [RunStats]) {
        let all = Totals(runs)
        let n = Double(max(runs.count, 1))
        header = ["№", "старт", "ср.", "макс", "↓ м", "км", "пов.", "время"]
        rows = runs.map { run in
            [
                String(run.number), Format.clock(run.start), Format.speed(run.avgSpeed), Format.speed(run.maxSpeed),
                Format.int(run.vertical), Format.km(run.distance), String(run.turns), Format.time(run.movingMs),
            ]
        }
        summary = [
            [
                "Σ", "", "", Format.speed(all.maxSpeed), Format.int(all.vertical), Format.km(all.distance),
                String(all.turns), Format.time(all.movingMs),
            ],
            [
                "⌀", "", Format.speed(all.avgSpeed), Format.speed(runs.sum(\.maxSpeed) / n), Format.int(all.vertical / n),
                Format.km(all.distance / n), Format.int(Double(all.turns) / n), Format.time(all.movingMs / Int64(n)),
            ],
        ]
    }

    /// A season: one row per recording.
    init(season: Season) {
        let days = season.recordings.map { (start: $0.start, totals: Totals($0.runs)) }
        let all = season.totals
        let n = Double(max(days.count, 1))
        header = ["дата", "спуски", "↓ м", "км", "макс", "время"]
        rows = days.map { day in
            [
                Format.numeric(day.start), String(day.totals.runs), Format.int(day.totals.vertical),
                Format.km(day.totals.distance), Format.speed(day.totals.maxSpeed), Format.time(day.totals.movingMs),
            ]
        }
        summary = [
            [
                "Σ", String(all.runs), Format.int(all.vertical), Format.km(all.distance), Format.speed(all.maxSpeed),
                Format.time(all.movingMs),
            ],
            [
                "⌀", Format.one(Double(all.runs) / n), Format.int(all.vertical / n), Format.km(all.distance / n),
                Format.speed(days.reduce(0) { $0 + $1.totals.maxSpeed } / n), Format.time(all.movingMs / Int64(n)),
            ],
        ]
    }
}

/// What the signs of a table mean.
struct TableNote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote).foregroundStyle(Color.dim)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
    }
}

/// One line of the totals: an icon, a value and what it is.
struct StatRow: View {
    let icon: String
    let color: Color
    let text: String
    let label: String

    init(_ icon: String, _ color: Color, _ text: String, _ label: String) {
        self.icon = icon
        self.color = color
        self.text = text
        self.label = label
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 17, weight: .semibold)).frame(width: 24)
            Text(text).font(.title3.weight(.semibold).monospacedDigit())
            Text(label).font(.subheadline).foregroundStyle(Color.dim)
        }
        .foregroundStyle(color)
    }
}
