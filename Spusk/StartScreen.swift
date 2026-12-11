import CoreMotion
import SpuskCore
import SwiftUI

struct StartScreen: View {
    @Environment(Recorder.self) private var recorder
    @Environment(\.openURL) private var openURL
    @AppStorage("voice") private var voice = false
    @AppStorage("voiceTurns") private var voiceTurns = false
    @State private var sessions: [Session] = []
    @State private var announcer = Announcer()

    var body: some View {
        @Bindable var recorder = recorder
        ScrollView {
            VStack(spacing: 10) {
                Text("Спуск").font(.system(size: 34, weight: .bold))
                Pill(color: .blueAccent) { recorder.start() } label: {
                    Text("Начать запись").font(.system(size: 28, weight: .semibold)).foregroundStyle(Color.blueAccent)
                }
                .frame(height: 96)
                .padding(.vertical, 14)
                Panel {
                    Toggle(isOn: $voice) {
                        Text("Говорить скорость после спуска")
                        Text("Средняя и максимальная, когда начался подъём")
                    }
                    .accessibilityIdentifier("voice")
                    if voice {
                        Toggle("И число поворотов", isOn: $voiceTurns)
                        if Announcer.hasVoice {
                            Button("Проверить голос", action: testVoice)
                        } else {
                            Text("В телефоне нет русского голоса. Скачайте его в «Настройках»: «Универсальный доступ», «Устный контент», «Голоса».")
                                .font(.subheadline).foregroundStyle(Color.time)
                        }
                    }
                }
                if CMAltimeter.authorizationStatus() == .denied {
                    Button(action: openSettings) {
                        Panel {
                            Text("Нет доступа к датчику высоты").foregroundStyle(Color.time)
                            Text("Высота берётся по GPS, и конец спуска определяется позже. Нажмите и включите «Движение и фитнес».")
                                .font(.subheadline).foregroundStyle(Color.dim)
                        }
                    }
                    .buttonStyle(.plain)
                }
                ForEach(sessions) { s in
                    NavigationLink(value: s) {
                        Panel {
                            Text(Format.day(s.startedAt)).fontWeight(.medium)
                            Text("\(Format.runs(s.runs.count)) · \(Format.int(s.runs.sum(\.vertical))) м · макс \(Format.speed(s.runs.map(\.maxSpeed).max() ?? 0)) км/ч")
                                .font(.subheadline).foregroundStyle(Color.dim)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
        .background(.black)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { sessions = Sessions.list() }
        .alert("Нужна точная геолокация", isPresented: $recorder.needsPermission) {
            Button("Открыть настройки", action: openSettings)
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Без неё скорость не измерить. В настройках приложения откройте «Геопозиция», выберите «При использовании» и включите «Точная геопозиция».")
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }

    private func testVoice() {
        let run = RunStats(number: 3, start: 0, end: 0, distance: 1280, movingMs: 120_000, maxSpeed: 17, vertical: 240, turns: 42)
        announcer.say(runPhrase(run, withTurns: voiceTurns))
    }
}

/// A rounded card.
struct Panel<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color.panel, in: RoundedRectangle(cornerRadius: 20))
            .contentShape(Rectangle())
    }
}
