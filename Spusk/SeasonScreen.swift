import SpuskCore
import SwiftUI

/// All the days of a winter: totals, records and a table.
struct SeasonScreen: View {
    @State private var seasons: [Season] = []
    @State private var year = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                if seasons.count > 1 {
                    Picker("Сезон", selection: $year) {
                        ForEach(seasons, id: \.year) { Text($0.name) }
                    }
                    .pickerStyle(.segmented)
                }
                if let season = seasons.first(where: { $0.year == year }) {
                    totals(season)
                    records(season)
                    NumberTable(season: season)
                    TableNote(text: "Σ — всего за сезон, ⌀ — в среднем за запись. Скорость в км/ч.")
                }
            }
            .padding(.horizontal, 16)
        }
        .background(.black)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            seasons = Season.all(Sessions.list().map(\.stats))
            year = seasons.first?.year ?? 0
        }
    }

    private func totals(_ season: Season) -> some View {
        let all = season.totals
        return Panel {
            Text("Сезон \(season.name)").font(.subheadline).foregroundStyle(Color.dim)
            Text(Format.days(season.days)).font(.title2.weight(.semibold))
            StatRow("flag.checkered", .white, String(all.runs), plural(all.runs, "спуск", "спуска", "спусков"))
            StatRow("arrow.down", .vertical, Format.int(all.vertical) + " м", "перепад")
            StatRow("arrow.right", .blueAccent, Format.km(all.distance) + " км", "на спусках")
            StatRow("point.bottomleft.forward.to.point.topright.scurvepath", .turns, String(all.turns), "повороты")
            StatRow("clock", .time, Format.time(all.movingMs), "на спусках")
        }
    }

    private func records(_ season: Season) -> some View {
        Panel {
            Text("Рекорды").font(.title3.weight(.semibold))
            if let r = season.fastest {
                StatRow("speedometer", .speed, Format.speed(r.value) + " км/ч", Format.dayMonth(r.at))
            }
            if let r = season.biggestDay {
                StatRow("arrow.down", .vertical, Format.int(r.value) + " м", "за день, " + Format.dayMonth(r.at))
            }
            if let r = season.mostRuns {
                StatRow("flag.checkered", .white, Format.runs(Int(r.value)), "за день, " + Format.dayMonth(r.at))
            }
            if let r = season.longestRun {
                StatRow("arrow.right", .blueAccent, Format.km(r.value) + " км", "спуск, " + Format.dayMonth(r.at))
            }
        }
    }
}
