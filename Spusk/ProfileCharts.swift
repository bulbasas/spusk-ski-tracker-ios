import Charts
import SpuskCore
import SwiftUI

/// Altitude and speed over the day. The runs are the green bands.
struct ProfileCharts: View {
    let points: [ProfilePoint]
    let runs: [RunStats]

    var body: some View {
        Panel {
            Text("Высота, м").font(.subheadline).foregroundStyle(Color.dim)
            chart(.vertical) { $0.altitude }
            Text("Скорость, км/ч").font(.subheadline).foregroundStyle(Color.dim).padding(.top, 8)
            chart(.speed) { $0.speed * 3.6 }
            Text("Зелёные полосы — спуски.").font(.footnote).foregroundStyle(Color.dim)
        }
    }

    private func chart(_ color: Color, _ value: @escaping (ProfilePoint) -> Double) -> some View {
        let values = points.map(value)
        let low = values.min() ?? 0
        let high = max(values.max() ?? 0, low + 1)
        let margin = (high - low) * 0.05
        return Chart {
            ForEach(runs) { run in
                RectangleMark(xStart: .value("Начало", Date(ms: run.start)), xEnd: .value("Конец", Date(ms: run.end)))
                    .foregroundStyle(Color.vertical.opacity(0.2))
            }
            ForEach(points, id: \.t) { point in
                LineMark(x: .value("Время", Date(ms: point.t)), y: .value("Значение", value(point)))
                    .foregroundStyle(color)
            }
        }
        .chartYScale(domain: (low - margin)...(high + margin))
        .environment(\.locale, Locale(identifier: "ru_RU")) // the axes speak Russian like the rest of the app
        .frame(height: 150)
    }
}
