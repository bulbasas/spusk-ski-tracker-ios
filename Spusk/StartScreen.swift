import CoreMotion
import SpuskCore
import SwiftUI
import UniformTypeIdentifiers

struct StartScreen: View {
    @Environment(Recorder.self) private var recorder
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scene
    @AppStorage("voice") private var voice = false
    @AppStorage("voiceTurns") private var voiceTurns = false
    @State private var sessions: [Session] = []
    @State private var announcer = Announcer()
    @State private var hasVoice = true // until the phone says otherwise
    @State private var importing = false
    @State private var imported: Int?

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
                        if hasVoice {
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
                if let season = Season.all(sessions.map(\.stats)).first {
                    NavigationLink(value: Route.season) {
                        Panel {
                            HStack {
                                Text("Сезон \(season.name)").fontWeight(.medium).foregroundStyle(Color.blueAccent)
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(Color.dim)
                            }
                            Text("\(Format.days(season.days)) · \(Format.int(season.totals.vertical)) м · макс \(Format.speed(season.totals.maxSpeed)) км/ч")
                                .font(.subheadline).foregroundStyle(Color.dim)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("season")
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
                transfer
            }
            .padding(.horizontal, 16)
        }
        .background(.black)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { sessions = Sessions.list() }
        // again when the user comes back from the settings, where a voice can be downloaded
        .onChange(of: voice, initial: true) { checkVoice() }
        .onChange(of: scene) { if scene == .active { checkVoice() } }
        .fileImporter(isPresented: $importing, allowedContentTypes: Self.tracks, allowsMultipleSelection: true) { picked in
            guard case .success(let files) = picked else { return }
            imported = Sessions.add(files)
            sessions = Sessions.list()
        }
        .alert(imported.map { $0 > 0 ? "Добавлено записей: \($0)" : "Новых записей нет" } ?? "", isPresented: wasImported) {
            Button("Хорошо", role: .cancel) {}
        } message: {
            Text(imported == 0 ? "В файлах нет трека со временем, или эти дни уже есть в истории." : "Спуски посчитаны заново по треку.")
        }
        .alert("Нужна точная геолокация", isPresented: $recorder.needsPermission) {
            Button("Открыть настройки", action: openSettings)
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Без неё скорость не измерить. В настройках приложения откройте «Геопозиция», выберите «При использовании» и включите «Точная геопозиция».")
        }
    }

    /// There is no cloud, so the history moves to another phone by hand.
    private var transfer: some View {
        Panel {
            Text("Треки хранятся только в этом телефоне. Сохраните их перед сменой телефона. Импорт принимает их обратно, а ещё GPX из других приложений.")
                .font(.subheadline).foregroundStyle(Color.dim)
            HStack(spacing: 12) {
                ShareLink(items: sessions.map(\.file)) {
                    Text("Сохранить все")
                        .foregroundStyle(Color.blueAccent)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.blueAccent.opacity(0.2), in: Capsule())
                }
                .disabled(sessions.isEmpty)
                Pill(color: .blueAccent) { importing = true } label: { Text("Импорт").foregroundStyle(Color.blueAccent) }
            }
            .frame(height: 48)
        }
    }

    /// Tracks of this app are CSV. GPX has no type of its own in iOS.
    private static let tracks = [UTType.commaSeparatedText, .xml, UTType(filenameExtension: "gpx") ?? .xml]

    private var wasImported: Binding<Bool> {
        Binding { imported != nil } set: { if !$0 { imported = nil } }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }

    private func checkVoice() {
        if voice { Announcer.lookUp { hasVoice = $0 } }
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
