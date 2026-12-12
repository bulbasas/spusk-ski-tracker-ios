import CoreLocation
import CoreMotion
import Observation
import OSLog
import SpuskCore

/// What the recording screen shows.
struct TrackState {
    var startedAt: Int64
    var phase = Phase.idle
    var speed = 0.0
    var altitude: Double?
    var lastFixAt: Int64 = 0
    var current: RunStats?
    var runs: [RunStats] = []
    var liftMs: Int64 = 0

    /// The run on the screen: the one going on now, otherwise the last one.
    var shown: RunStats? { current ?? runs.last }
    var allRuns: [RunStats] { runs + (current.map { [$0] } ?? []) }

    var title: String {
        if let current { return "Спуск \(current.number) · сейчас" }
        if !runs.isEmpty { return "Спуск \(runs.count) · последний" }
        return phase == .lift ? "Подъём" : "Спусков ещё не было"
    }

    /// The same for the watch.
    func forWatch(recording: Bool) -> WatchState {
        WatchState(
            recording: recording, at: .nowMs, phase: phase, speed: .nowMs - lastFixAt < 5000 ? speed : nil,
            run: shown?.number ?? 0, going: current != nil, avg: shown?.avgSpeed ?? 0, max: shown?.maxSpeed ?? 0,
            dayMax: allRuns.map(\.maxSpeed).max() ?? 0
        )
    }
}

/// Records the track with the screen locked: GPS once a second, barometer and gyroscope.
/// GPS updates in the background keep the app running, so the other sensors and the voice work too.
/// Everything runs on the main thread, so no locks are needed.
@Observable
final class Recorder: NSObject, CLLocationManagerDelegate {

    /// Nil when nothing is being recorded.
    private(set) var state: TrackState?

    /// The recording that has just been finished, to open it once.
    var finished: Session?

    /// iOS does not give the precise location: show how to allow it.
    var needsPermission = false

    @ObservationIgnored private let log = Logger(subsystem: "app.spusk", category: "recorder")
    @ObservationIgnored private let locations = CLLocationManager()
    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private let altimeter = CMAltimeter()
    @ObservationIgnored private let announcer = Announcer()
    @ObservationIgnored private let watch = WatchLink()
    @ObservationIgnored private var watchTimer: Timer?
    @ObservationIgnored private var askedPermission = false

    @ObservationIgnored private var file: URL?
    @ObservationIgnored private var writer: FileHandle?
    @ObservationIgnored private var live = false      // false while an interrupted track is being read again
    @ObservationIgnored private var since: Int64 = 0  // older fixes come from the cache of iOS
    @ObservationIgnored private var detector = DayDetector()
    @ObservationIgnored private var leftAt: Sample?   // where the first ride after the last run began
    @ObservationIgnored private var record = 0.0      // the top speed of the season, m/s; 0 on its first day
    @ObservationIgnored private var turns = TurnCounter()
    @ObservationIgnored private var turnsBefore = 0   // counted before the recording was interrupted
    @ObservationIgnored private var hasBarometer = false
    @ObservationIgnored private var pressure: (hPa: Double, at: Date)?
    @ObservationIgnored private var fixesWithoutPressure = 0
    @ObservationIgnored private var lastMotion = 0.0
    @ObservationIgnored private var speed = 0.0

    private static let turnSpeed = 2.0 // m/s
    private static let homeDistance = 8000.0 // m: a ride that far after the skiing is the way home

    override init() {
        super.init()
        locations.delegate = self
        locations.desiredAccuracy = kCLLocationAccuracyBest
        locations.distanceFilter = kCLDistanceFilterNone
        locations.activityType = .otherNavigation
        // Or iOS would stop GPS during the lunch and not start it again.
        locations.pausesLocationUpdatesAutomatically = false
        // After a long break it is another day: the old track goes to the history as it is.
        if let file = Sessions.active, .nowMs - (Sessions.read(file).last?.t ?? 0) > 2 * 3600_000 { Sessions.active = nil }
    }

    // MARK: - Start and stop

    func start() {
        switch locations.authorizationStatus {
        case .notDetermined:
            askedPermission = true
            locations.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            if locations.accuracyAuthorization == .fullAccuracy { begin(nil) } else { needsPermission = true }
        default:
            needsPermission = true
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard askedPermission, manager.authorizationStatus != .notDetermined else { return }
        askedPermission = false
        start()
    }

    func resumeInterrupted() {
        let allowed = [.authorizedWhenInUse, .authorizedAlways].contains(locations.authorizationStatus)
        if allowed, let file = Sessions.active { begin(file) }
    }

    private func begin(_ interrupted: URL?) {
        guard state == nil else { return }
        detector = DayDetector { [unowned self] in if live { announce($0) } }
        leftAt = nil
        let seasons = Season.all(Sessions.list().map(\.stats))
        record = seasons.first { $0.year == Season.year(of: .nowMs) }?.fastest?.value ?? 0
        turns = TurnCounter()
        turnsBefore = 0
        pressure = nil
        fixesWithoutPressure = 0
        lastMotion = 0
        speed = 0
        since = .nowMs - 5000
        var new = TrackState(startedAt: .nowMs)
        do {
            let url = try interrupted ?? Sessions.newFile()
            let handle = try FileHandle(forWritingTo: url)
            try handle.seekToEnd()
            if interrupted != nil {
                try handle.write(contentsOf: Data("\n".utf8)) // the last line may be cut off
                let samples = Sessions.read(url)
                live = false
                samples.forEach(detector.add)
                turnsBefore = samples.last?.turns ?? 0
                new.startedAt = samples.first?.t ?? new.startedAt
            }
            live = true
            file = url
            writer = handle
        } catch {
            log.error("cannot write the track: \(error)")
            return
        }
        Sessions.active = file
        state = withRuns(new)
        watch.open()
        // By a timer, not with every fix: the watch must also learn that GPS is lost.
        watchTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [unowned self] _ in
            if let state { watch.send(state.forWatch(recording: true)) }
        }

        locations.allowsBackgroundLocationUpdates = true
        locations.showsBackgroundLocationIndicator = true
        locations.startUpdatingLocation()

        hasBarometer = CMAltimeter.isRelativeAltitudeAvailable()
        if hasBarometer {
            altimeter.startRelativeAltitudeUpdates(to: .main) { [weak self] data, error in
                if let data {
                    self?.pressure = (data.pressure.doubleValue * 10, .now)
                } else if let error {
                    self?.log.warning("no barometer: \(error)")
                    self?.hasBarometer = false
                }
            }
        }
        if motion.isDeviceMotionAvailable {
            motion.deviceMotionUpdateInterval = 0.02
            motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
                if let data { self?.rotated(data) }
            }
        }
    }

    func stop() {
        guard let state, let file else { return }
        watchTimer?.invalidate()
        watch.send(state.forWatch(recording: false))
        locations.stopUpdatingLocation()
        locations.allowsBackgroundLocationUpdates = false
        altimeter.stopRelativeAltitudeUpdates()
        motion.stopDeviceMotionUpdates()
        try? writer?.close()
        writer = nil
        Sessions.active = nil
        finished = Sessions.summarize(file)
        if finished == nil { try? FileManager.default.removeItem(at: file) } // not a single GPS fix
        self.state = nil
    }

    // MARK: - Sensors

    private func rotated(_ data: CMDeviceMotion) {
        let dt = data.timestamp - lastMotion
        lastMotion = data.timestamp
        guard speed >= Self.turnSpeed else { return turns.idle() }
        guard dt > 0, dt < 0.5 else { return }
        let (r, g) = (data.rotationRate, data.gravity) // gravity points down
        turns.addRate(verticalRate(rotation: [r.x, r.y, r.z], up: [-g.x, -g.y, -g.z]), dt: dt)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations fixes: [CLLocation]) {
        fixes.forEach(add)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        log.warning("location: \(error)") // iOS keeps trying by itself
    }

    private func add(_ l: CLLocation) {
        guard var s = state, l.horizontalAccuracy >= 0, l.timestamp.ms >= since else { return }
        // A barometer that went silent must not freeze the altitude: GPS takes over.
        let hPa = pressure.flatMap { -$0.at.timeIntervalSinceNow < 30 ? $0.hPa : nil }
        if hPa == nil {
            if hasBarometer, pressure == nil, fixesWithoutPressure < 10 {
                fixesWithoutPressure += 1
                return
            }
            if l.verticalAccuracy <= 0 { return } // no altitude at all
        }
        speed = max(0, l.speed)
        if !motion.isDeviceMotionActive {
            if speed >= Self.turnSpeed, l.course >= 0 { turns.addBearing(l.course) } else { turns.idle() }
        }
        let sample = Sample(
            t: l.timestamp.ms,
            lat: l.coordinate.latitude,
            lon: l.coordinate.longitude,
            alt: l.altitude,
            baro: hPa.map(pressureToAltitude(hPa:)),
            speed: speed,
            acc: l.horizontalAccuracy,
            turns: turnsBefore + turns.count
        )
        do {
            try writer?.write(contentsOf: Data((TrackFormat.line(sample) + "\n").utf8))
        } catch {
            log.error("cannot write the track: \(error)")
        }
        detector.add(sample)
        // A forgotten recording: the phone is going home in a car.
        if detector.vehicle.riding { leftAt = leftAt ?? detector.vehicle.origin }
        let gone = leftAt.map { !detector.runs.isEmpty && haversine($0, sample) > Self.homeDistance } ?? false
        if sample.acc <= RunDetector.maxAccuracy, l.verticalAccuracy > 0 {
            let before = s.altitude ?? sample.alt
            s.altitude = before + 0.2 * (sample.alt - before)
        }
        s.speed = speed
        s.lastFixAt = .nowMs
        state = withRuns(s)
        if gone {
            log.notice("gone home: the recording stops")
            if Settings.voice { announcer.say("Запись остановлена: вы уехали с горы.") }
            stop()
        }
    }

    private func withRuns(_ s: TrackState) -> TrackState {
        var s = s
        s.phase = detector.phase
        s.current = detector.current
        s.runs = detector.runs
        s.liftMs = detector.liftMs
        return s
    }

    private func announce(_ run: RunStats) {
        log.notice("run \(run.number) finished: avg \(run.avgSpeed) max \(run.maxSpeed) vertical \(run.vertical) turns \(run.turns)")
        leftAt = nil
        let isRecord = record > 0 && run.maxSpeed > record
        if isRecord { record = run.maxSpeed }
        if Settings.voice { announcer.say(runPhrase(run, withTurns: Settings.voiceTurns, record: isRecord)) }
    }
}
