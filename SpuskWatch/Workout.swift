import HealthKit
import OSLog

/// A downhill skiing workout for as long as the iPhone records. It keeps the app on the screen with the
/// wrist down, and Health gets the ski day.
final class Workout: NSObject, HKWorkoutSessionDelegate {
    private let log = Logger(subsystem: "app.spusk", category: "workout")
    private let store = HKHealthStore()
    private var session: HKWorkoutSession?
    private var asking = false
    private var heard = Date.now
    private var watchdog: Timer?

    private static let silence = 20.0 * 60 // s: the iPhone is off or far away, the workout must not go on for ever

    private static var configuration: HKWorkoutConfiguration {
        let c = HKWorkoutConfiguration()
        c.activityType = .downhillSkiing
        c.locationType = .outdoor
        return c
    }

    /// Asks on the first launch. `start` runs once Health lets the app save workouts.
    func authorize(then start: @escaping () -> Void = {}) {
        guard HKHealthStore.isHealthDataAvailable(), !asking else { return }
        switch store.authorizationStatus(for: HKObjectType.workoutType()) {
        case .sharingAuthorized:
            start()
        case .sharingDenied:
            break
        default:
            asking = true
            let read: Set<HKObjectType> = [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned)]
            store.requestAuthorization(toShare: [HKObjectType.workoutType()], read: read) { _, error in
                if let error { self.log.warning("no access to Health: \(error)") }
                DispatchQueue.main.async {
                    self.asking = false
                    if self.store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized { start() }
                }
            }
        }
    }

    /// Called with every message of a recording iPhone.
    func start() {
        heard = .now
        guard session == nil else { return }
        authorize { [self] in
            guard session == nil else { return }
            do {
                let new = try HKWorkoutSession(healthStore: store, configuration: Self.configuration)
                adopt(new)
                new.startActivity(with: .now)
                new.associatedWorkoutBuilder().beginCollection(withStart: .now) { [log] _, error in
                    if let error { log.warning("the workout collects nothing: \(error)") }
                }
            } catch {
                log.error("no workout: \(error)")
            }
        }
    }

    /// The system closed the app in the middle of a workout and has opened it again.
    func recover() {
        store.recoverActiveWorkoutSession { session, _ in
            DispatchQueue.main.async { if let session, self.session == nil { self.adopt(session) } }
        }
    }

    func end() {
        session?.end()
    }

    private func adopt(_ new: HKWorkoutSession) {
        new.delegate = self
        new.associatedWorkoutBuilder().dataSource = HKLiveWorkoutDataSource(
            healthStore: store, workoutConfiguration: Self.configuration
        )
        session = new
        heard = .now
        watchdog = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [unowned self] _ in
            if -heard.timeIntervalSinceNow > Self.silence { end() }
        }
    }

    private func forget(_ old: HKWorkoutSession) {
        DispatchQueue.main.async { [self] in
            guard session === old else { return }
            session = nil
            watchdog?.invalidate()
        }
    }

    func workoutSession(
        _ session: HKWorkoutSession, didChangeTo state: HKWorkoutSessionState, from: HKWorkoutSessionState, date: Date
    ) {
        guard state == .ended else { return }
        let builder = session.associatedWorkoutBuilder()
        builder.endCollection(withEnd: date) { [log] _, _ in
            builder.finishWorkout { _, error in
                if let error { log.error("the workout is not saved: \(error)") }
            }
        }
        forget(session)
    }

    func workoutSession(_ session: HKWorkoutSession, didFailWithError error: Error) {
        log.error("the workout failed: \(error)")
        forget(session)
    }
}
