import HealthKit
import SwiftUI

@main
struct SpuskWatchApp: App {
    @WKApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        WindowGroup {
            Pages().environment(delegate.phone)
        }
    }
}

final class AppDelegate: NSObject, WKApplicationDelegate {
    let phone = Phone()

    /// The iPhone has started a recording and opened this app.
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        phone.workout?.start()
    }

    func handleActiveWorkoutRecovery() {
        phone.workout?.recover()
    }
}
