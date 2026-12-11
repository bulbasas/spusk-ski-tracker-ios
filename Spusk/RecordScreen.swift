import SpuskCore
import SwiftUI

/// The watch-like screen: coloured rows, one of them is open. Tap a row or swipe up and down to open
/// another one, tap a small value to make it the main one.
struct RecordScreen: View {
    let state: TrackState
    let now: Int64

    @Environment(Recorder.self) private var recorder
    @AppStorage("selected") private var selected = 0
    @AppStorage("voice") private var voice = false
    @State private var confirm = false
    @State private var swiped: CGFloat = 0

    var body: some View {
        let metrics = Metric.list(state, now: now)
        let open = metrics[min(max(selected, 0), metrics.count - 1)]
        GeometryReader { area in
            // Sizes follow the height of the phone, not the system font size: everything must fit.
            let k = min(max(area.size.height / 760, 0.6), 1.15)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    PhaseBadge(phase: state.phase, size: 62 * k)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 0) {
                        Line(Format.clock(now), 36 * k, .white, .medium)
                        Line(open.title, 24 * k, open.color, .medium)
                    }
                }
                Spacer(minLength: 0)
                Line(now - state.lastFixAt > 10_000 ? "Ищу GPS…" : state.title, 21 * k, .dim, .medium)
                    .accessibilityIdentifier("title")
                    .padding(.bottom, 8 * k)
                ForEach(Array(metrics.enumerated()), id: \.element.id) { i, m in
                    MetricRow(metric: m, open: m.id == open.id, k: k) { select(i, of: metrics.count) }
                }
                HStack(spacing: 12) {
                    Pill(color: .speed) { voice.toggle() } label: {
                        Image(systemName: voice ? "speaker.wave.2" : "speaker.slash")
                            .font(.system(size: 24 * k, weight: .medium))
                            .foregroundStyle(voice ? Color.speed : .dim)
                    }
                    .frame(width: 84 * k)
                    .accessibilityLabel(voice ? "Голос включён" : "Голос выключен")
                    Pill(color: .stop) { confirm = true } label: { Line("Закончить", 22 * k, .stop) }
                }
                .frame(height: 60 * k)
                .padding(.top, 18 * k)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 10 * k)
            .background(alignment: .topLeading) {
                Image(systemName: open.icon)
                    .resizable().scaledToFit()
                    .fontWeight(.semibold)
                    .frame(width: 210 * k, height: 210 * k)
                    .foregroundStyle(.white.opacity(0.07))
                    .offset(x: -40 * k, y: -10 * k)
                    .accessibilityHidden(true)
            }
        }
        .background {
            RadialGradient(colors: [open.color.opacity(0.3), .clear], center: .topLeading, startRadius: 0, endRadius: 650)
                .background(.black)
                .ignoresSafeArea()
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 20)
                .onChanged { drag in
                    let moved = drag.translation.height - swiped
                    guard abs(moved) > 56 else { return }
                    swiped = drag.translation.height
                    select(selected + (moved > 0 ? 1 : -1), of: metrics.count)
                }
                .onEnded { _ in swiped = 0 }
        )
        .animation(.easeOut(duration: 0.2), value: selected)
        .alert("Закончить запись?", isPresented: $confirm) {
            Button("Закончить") { recorder.stop() }
            Button("Продолжить", role: .cancel) {}
        }
    }

    private func select(_ i: Int, of count: Int) {
        selected = min(max(i, 0), count - 1)
    }
}

/// One line of text that never wraps.
struct Line: View {
    private let text: String
    private let size: CGFloat
    private let color: Color
    private let weight: Font.Weight

    init(_ text: String, _ size: CGFloat, _ color: Color, _ weight: Font.Weight = .semibold) {
        self.text = text
        self.size = size
        self.color = color
        self.weight = weight
    }

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: weight).monospacedDigit())
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
    }
}

private struct PhaseBadge: View {
    let phase: Phase
    let size: CGFloat

    var body: some View {
        let (icon, color, text) = switch phase {
        case .run: ("arrow.down", Color.vertical, "Спуск")
        case .lift: ("arrow.up", Color.blueAccent, "Подъём")
        case .idle: ("pause", Color.dim, "Ожидание")
        }
        Image(systemName: icon)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.22), in: Circle())
            .accessibilityLabel(text)
            .accessibilityIdentifier("phase")
    }
}

private struct MetricRow: View {
    let metric: Metric
    let open: Bool
    let k: CGFloat
    let onOpen: () -> Void

    @AppStorage private var chosen: Int

    init(metric: Metric, open: Bool, k: CGFloat, onOpen: @escaping () -> Void) {
        self.metric = metric
        self.open = open
        self.k = k
        self.onOpen = onOpen
        _chosen = AppStorage(wrappedValue: 0, metric.id)
    }

    var body: some View {
        let primary = min(max(chosen, 0), metric.values.count - 1)
        let main = metric.values[primary]
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Image(systemName: metric.icon)
                    .font(.system(size: (open ? 28 : 23) * k, weight: .semibold))
                    .foregroundStyle(metric.color)
                    .frame(width: 40 * k)
                    .accessibilityLabel(metric.title)
                if open {
                    Line(main.text, 68 * k, metric.color)
                        .accessibilityIdentifier("main")
                    // the unit and the label share one column, or "максимальная" does not fit in the row
                    VStack(alignment: .leading, spacing: 0) {
                        if !main.unit.isEmpty { Line(main.unit, 26 * k, metric.color) }
                        Line(main.label, 18 * k, .dim, .regular)
                    }
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 6 * k) {
                        Line(main.text, 35 * k, metric.color)
                        if !main.unit.isEmpty { Line(main.unit, 22 * k, metric.color) }
                        Line(main.label, 18 * k, .dim, .regular)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpen)
            if open {
                HStack(spacing: 14) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(metric.color.opacity(0.45))
                        .frame(width: 3)
                        .padding(.vertical, 6)
                        .frame(width: 40 * k)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(metric.values.enumerated()), id: \.element.label) { i, v in
                            if i != primary {
                                HStack(alignment: .firstTextBaseline, spacing: 6 * k) {
                                    Line(v.text, 27 * k, .white)
                                    if !v.unit.isEmpty { Line(v.unit, 18 * k, .white) }
                                    Line(v.label, 19 * k, .dim, .regular)
                                }
                                .padding(.vertical, 3 * k)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                                .onTapGesture { chosen = i }
                            }
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, (open ? 3 : 4) * k)
    }
}

struct Pill<Label: View>: View {
    let color: Color
    let action: () -> Void
    @ViewBuilder let label: Label

    var body: some View {
        Button(action: action) {
            label
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(color.opacity(0.2), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
