import Observation
import SpuskCore
import WatchConnectivity

/// What the iPhone has told last. It records and counts; the watch only shows.
@Observable
final class Phone: NSObject, WCSessionDelegate {
    private(set) var state: WatchState?

    /// When `state` was true, by the clock of the watch if it came at once.
    private(set) var heardAt: Int64 = 0

    /// Nil in a UI test: the simulator has neither an iPhone nor Health.
    @ObservationIgnored let workout: Workout?

    override init() {
        let arguments = ProcessInfo.processInfo.arguments
        let demo = arguments.firstIndex(of: "-demo").map { arguments[$0 + 1] }
        workout = demo == nil ? Workout() : nil
        super.init()
        let sample = WatchState(
            recording: true, at: .nowMs, phase: .lift, speed: 47.3 / 3.6, run: 2, going: false,
            avg: 38.1 / 3.6, max: 52.6 / 3.6, dayMax: 61 / 3.6
        )
        switch demo {
        case "live":
            Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [unowned self] _ in
                var s = sample
                s.at = .nowMs
                take(s.message, live: true)
            }.fire()
        case "lost":
            var s = sample
            s.at -= 75_000
            take(s.message, live: false)
        case nil:
            workout?.authorize()
            WCSession.default.delegate = self
            WCSession.default.activate()
        default:
            break
        }
    }

    private func take(_ message: [String: Any], live: Bool) {
        guard let new = WatchState(message: message), new.at > state?.at ?? 0 else { return }
        state = new
        heardAt = live ? .nowMs : new.at
        if !new.recording {
            workout?.end()
        } else if live {
            workout?.start()
        }
    }

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        let context = session.receivedApplicationContext
        DispatchQueue.main.async { self.take(context, live: false) }
    }

    func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        DispatchQueue.main.async { self.take(context, live: false) }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        DispatchQueue.main.async { self.take(message, live: true) }
    }
}
