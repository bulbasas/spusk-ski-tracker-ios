import SwiftUI

@main
struct SpuskApp: App {
    @State private var recorder = Recorder()
    @Environment(\.scenePhase) private var scene

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(recorder)
                .preferredColorScheme(.dark)
                .tint(.blueAccent)
        }
        .onChange(of: scene, initial: true) {
            // The system or a swipe closed the app during a recording: go on with the same track.
            if scene == .active { recorder.resumeInterrupted() }
        }
    }
}

private struct RootView: View {
    @Environment(Recorder.self) private var recorder
    @State private var path = NavigationPath()

    var body: some View {
        if let state = recorder.state {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                RecordScreen(state: state, now: max(.nowMs, state.lastFixAt))
            }
        } else {
            NavigationStack(path: $path) {
                StartScreen()
                    .navigationDestination(for: Session.self) { SessionScreen(session: $0) }
                    .navigationDestination(for: Route.self) { _ in SeasonScreen() }
            }
            .onAppear {
                guard let session = recorder.finished else { return }
                recorder.finished = nil
                path = NavigationPath([session])
            }
        }
    }
}

/// Screens that are opened without a value.
enum Route {
    case season
}
