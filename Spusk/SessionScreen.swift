import SpuskCore
import SwiftUI

/// A finished recording: totals, the list of runs, GPX export.
struct SessionScreen: View {
    let session: Session

    @Environment(\.dismiss) private var dismiss
    @State private var gpx: URL?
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
                totals
                ForEach(session.runs.reversed()) { RunPanel(run: $0) }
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
        .task {
            let session = session
            gpx = await Task.detached { try? session.gpx() }.value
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

    private var totals: some View {
        let runs = session.runs
        let km = Format.distance(runs.sum(\.distance))
        return Panel {
            Text(Format.runs(runs.count)).font(.title2.weight(.semibold))
            row("speedometer", .speed, Format.speed(runs.map(\.maxSpeed).max() ?? 0) + " км/ч", "максимальная")
            row("arrow.down", .vertical, Format.int(runs.sum(\.vertical)) + " м", "перепад всех спусков")
            row("arrow.right", .blueAccent, "\(km.text) \(km.unit)", "длина всех спусков")
            row("point.bottomleft.forward.to.point.topright.scurvepath", .turns, String(runs.sum(\.turns)), "повороты")
            row("clock", .time, Format.time(runs.sum(\.movingMs)), "на спусках")
            row("clock", .time, Format.time(session.liftMs), "на подъёмах")
        }
    }

    private func row(_ icon: String, _ color: Color, _ text: String, _ label: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 17, weight: .semibold)).frame(width: 24)
            Text(text).font(.title3.weight(.semibold).monospacedDigit())
            Text(label).font(.subheadline).foregroundStyle(Color.dim)
        }
        .foregroundStyle(color)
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
