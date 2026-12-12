import SpuskCore
import SwiftUI

/// Two pages, turned with the crown or a swipe: the speed now, then the last run.
struct Pages: View {
    var body: some View {
        NavigationStack {
            TabView {
                SpeedPage()
                RunPage()
            }
            .tabViewStyle(.verticalPage)
        }
    }
}

private struct SpeedPage: View {
    @Environment(Phone.self) private var phone

    var body: some View {
        let state = phone.state.flatMap { $0.recording ? $0 : nil }
        TimelineView(.periodic(from: .now, by: 1)) { time in
            if let state {
                let silent = time.date.ms - phone.heardAt
                let lost = silent > 5000
                VStack(spacing: 0) {
                    Big(text: state.speed.map(Format.speed) ?? Big.none, color: lost ? .dim : .speed)
                        .accessibilityIdentifier("speed")
                    caption(
                        lost ? "нет связи · \(ago(silent))" : state.speed == nil ? "Ищу GPS…" : "км/ч",
                        lost ? .turns : .dim
                    )
                    .accessibilityIdentifier("status")
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "iphone")
                        .font(.system(size: 34, weight: .medium))
                        .foregroundStyle(Color.speed)
                    Text("Начните запись на iPhone")
                        .font(.system(size: 18, weight: .semibold))
                        .multilineTextAlignment(.center)
                }
            }
        }
        .page(title(state), color(state))
    }

    private func title(_ s: WatchState?) -> String {
        guard let s else { return "Спуск" }
        if s.going { return "Спуск \(s.run)" }
        return s.phase == .lift ? "Подъём" : "Ожидание"
    }

    private func color(_ s: WatchState?) -> Color {
        guard let s else { return .white }
        if s.going { return .vertical }
        return s.phase == .lift ? .blueAccent : .dim
    }

    /// 40 с, 12 мин, 3 ч.
    private func ago(_ ms: Int64) -> String {
        let s = ms / 1000
        return s < 60 ? "\(s) с" : s < 3600 ? "\(s / 60) мин" : "\(s / 3600) ч"
    }
}

/// The run that is going on, otherwise the last one. It stays here after the recording.
private struct RunPage: View {
    @Environment(Phone.self) private var phone

    var body: some View {
        let run = phone.state.flatMap { $0.run > 0 ? $0 : nil }
        VStack(spacing: 0) {
            // the labels stand over the small tenths, so the numbers get the whole height
            Big(text: run.map { Format.speed($0.max) } ?? Big.none, color: .speed)
                .accessibilityIdentifier("max")
                .overlay(alignment: .topTrailing) { caption("макс.").padding(.trailing, 12) } // clear of the page dots
            Big(text: run.map { Format.speed($0.avg) } ?? Big.none, color: .speed)
                .accessibilityIdentifier("avg")
                .overlay(alignment: .topTrailing) { caption("сред.").padding(.trailing, 12) } // "средняя" runs into the digits on a 40 mm watch
            caption(run.map { "за день \(Format.speed($0.dayMax)) км/ч" } ?? "Спусков ещё не было")
                .accessibilityIdentifier("day")
        }
        .page(run.map { "Спуск \($0.run)" } ?? "Спуски", run?.going == true ? .vertical : .white)
    }
}

/// A number as large as its place allows: 47 with ,3 at half the size.
private struct Big: View {
    let text: String
    let color: Color

    static let none = "—"

    var body: some View {
        GeometryReader { area in
            let size = area.size.height * 1.15 // digits are 0.7 of the font size high
            let comma = text.firstIndex(of: ",") ?? text.endIndex
            let tenths = Text(String(text[comma...])).font(.system(size: size / 2, weight: .semibold))
            Text("\(Text(String(text[..<comma])))\(tenths)")
                .font(.system(size: size, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(text == Self.none ? .dim : color)
                .lineLimit(1)
                .minimumScaleFactor(0.1)
                .frame(width: area.size.width, height: area.size.height)
        }
        .accessibilityElement()
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel(text)
    }
}

/// A small line next to a number.
private func caption(_ text: String, _ color: Color = .dim) -> some View {
    Text(text)
        .font(.system(size: 16, weight: .medium).monospacedDigit())
        .foregroundStyle(color)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
}

private extension View {
    /// The title next to the clock and the glow of the iPhone screen.
    func page(_ title: String, _ color: Color) -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle { Text(title).foregroundStyle(color) }
            .containerBackground(for: .tabView) {
                RadialGradient(
                    colors: [Color.speed.opacity(0.3), .clear], center: .topLeading, startRadius: 0, endRadius: 260
                )
                .background(.black)
            }
    }
}
