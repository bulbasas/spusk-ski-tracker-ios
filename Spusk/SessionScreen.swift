import SpuskCore
import SwiftUI

/// A finished recording, seen four ways: cards, a table, the map and the charts. GPX export.
struct SessionScreen: View {
    @State var session: Session

    @Environment(\.dismiss) private var dismiss
    @AppStorage("dayView") private var view = DayView.cards
    @State private var gpx: URL?
    @State private var track: TrackData?
    @State private var confirm = false

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Format.day(session.startedAt)).font(.title3.weight(.semibold))
                    Text("\(Format.clock(session.startedAt)) – \(Format.clock(session.endedAt))")
                        .font(.subheadline).foregroundStyle(Color.dim)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Picker("Вид", selection: $view) {
                    ForEach(DayView.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)
                switch view {
                case .cards: cards
                case .table:
                    NumberTable(runs: session.runs)
                    TableNote(text: "Σ — всего за день, ⌀ — в среднем за спуск. Скорость в км/ч, без остановок.")
                case .map:
                    if let track { TrackMap(parts: track.parts) } else { ProgressView().frame(height: 440) }
                case .chart:
                    if let track {
                        ProfileCharts(points: track.profile, runs: session.runs)
                    } else {
                        ProgressView().frame(height: 440)
                    }
                }
                if session.rides > 0 {
                    TableNote(text: "Поездка на машине или автобусе не считается спуском.")
                }
                HStack(spacing: 12) {
                    ShareLink(item: gpx ?? session.file) {
                        Text("Отправить GPX")
                            .foregroundStyle(Color.blueAccent)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color.blueAccent.opacity(0.2), in: Capsule())
                    }
                    .disabled(gpx == nil)
                    Pill(color: .stop) { confirm = true } label: { Text("Удалить").foregroundStyle(Color.stop) }
                }
                .frame(height: 56)
                .padding(.vertical, 8)
            }
            .padding(.horizontal, 16)
        }
        .background(.black)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: session.runs) {
            // again after a run is removed: the map colours only the runs
            let session = session
            let made = await Task.detached { (try? session.gpx(), TrackData(session)) }.value
            gpx = made.0
            track = made.1
        }
        .alert("Удалить запись?", isPresented: $confirm) {
            Button("Удалить", role: .destructive) {
                Sessions.delete(session)
                dismiss()
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Трек хранится только в этом телефоне. Вернуть его будет нельзя.")
        }
    }

    @ViewBuilder private var cards: some View {
        let all = Totals(session.runs)
        Panel {
            Text(Format.runs(all.runs)).font(.title2.weight(.semibold))
            StatRow("speedometer", .speed, Format.speed(all.maxSpeed) + " км/ч", "максимальная")
            StatRow("arrow.down", .vertical, Format.int(all.vertical) + " м", "перепад всех спусков")
            StatRow("arrow.right", .blueAccent, Format.km(all.distance) + " км", "длина всех спусков")
            StatRow("point.bottomleft.forward.to.point.topright.scurvepath", .turns, String(all.turns), "повороты")
            StatRow("clock", .time, Format.time(all.movingMs), "на спусках")
            StatRow("clock", .time, Format.time(session.liftMs), "на подъёмах")
        }
        ForEach(session.runs.reversed()) { run in
            RunPanel(run: run).contextMenu {
                Button("Не считать спуск", systemImage: "eye.slash") { count(without: session.hidden + [run.start]) }
            }
        }
        if session.hidden.isEmpty {
            TableNote(text: "Лишний спуск можно убрать: нажмите на него и подержите.")
        } else {
            Button("Вернуть убранные спуски: \(session.hidden.count)") { count(without: []) }
                .padding(.vertical, 6)
        }
    }

    /// The track stays as it is, only the summary changes, so a removed run can come back.
    private func count(without hidden: [Int64]) {
        if let counted = Sessions.summarize(session.file, hidden: hidden) { session = counted }
    }
}

private enum DayView: String, CaseIterable {
    case cards = "Спуски"
    case table = "Таблица"
    case map = "Карта"
    case chart = "График"
}

/// What the map and the charts draw, made from the track once.
private struct TrackData {
    let parts: [TrackPart]
    let profile: [ProfilePoint]

    init(_ session: Session) {
        let samples = Sessions.read(session.file)
        parts = Track.parts(samples, runs: session.runs)
        profile = Track.profile(samples)
    }
}

private struct RunPanel: View {
    let run: RunStats

    var body: some View {
        let d = Format.distance(run.distance)
        Panel {
            HStack {
                Text("Спуск \(run.number)").fontWeight(.medium)
                Spacer()
                Text(Format.clock(run.start)).font(.subheadline).foregroundStyle(Color.dim)
            }
            Text("средняя \(Format.speed(run.avgSpeed)) · макс \(Format.speed(run.maxSpeed)) км/ч")
                .fontWeight(.semibold).foregroundStyle(Color.speed)
            Text("↓ \(Format.int(run.vertical)) м · \(d.text) \(d.unit) · \(Format.turns(run.turns)) · \(Format.time(run.movingMs))")
                .font(.subheadline).foregroundStyle(Color.dim)
        }
    }
}
