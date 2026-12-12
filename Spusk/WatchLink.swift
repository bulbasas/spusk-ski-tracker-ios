import HealthKit
import OSLog
import SpuskCore
import WatchConnectivity

/// Tells the watch what the recording screen shows. The watch only displays it.
final class WatchLink: NSObject, WCSessionDelegate {
    private let log = Logger(subsystem: "app.spusk", category: "watch")
    private let session = WCSession.isSupported() ? WCSession.default : nil
    private let health = HKHealthStore()
    private var opening = false
    private var context: [Int] = []

    override init() {
        super.init()
        session?.delegate = self
        session?.activate()
    }

    private var installed: Bool { session?.activationState == .activated && session?.isWatchAppInstalled == true }

    /// Opens the app on the watch. There it starts a workout, which keeps it on the screen with the wrist down.
    func open() {
        opening = !installed
        guard installed, HKHealthStore.isHealthDataAvailable() else { return }
        let workout = HKWorkoutConfiguration()
        workout.activityType = .downhillSkiing
        workout.locationType = .outdoor
        health.startWatchApp(with: workout) { [log] _, error in
            if let error { log.warning("cannot open the watch app: \(error)") }
        }
    }

    func send(_ state: WatchState) {
        guard installed, let session else { return }
        if session.isReachable { session.sendMessage(state.message, replyHandler: nil) }
        // The context waits for the watch app to be opened: it needs only what changes rarely.
        let now = [state.recording ? 1 : 0, state.run, state.going ? 1 : 0]
        guard now != context else { return }
        do {
            try session.updateApplicationContext(state.message)
            context = now
        } catch {
            log.warning("no context for the watch: \(error)")
        }
    }

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        // A recording that began before the session was ready.
        DispatchQueue.main.async { if self.opening { self.open() } }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        session.activate() // another watch has been paired
    }
}
