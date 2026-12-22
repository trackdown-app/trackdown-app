import Notifications
import UIKit
import os

/// Receives the APNs device token, which the system only hands to an app delegate.
final class AppDelegate: NSObject, UIApplicationDelegate {
    /// Set by `TrackdownApp` before anything asks for a token.
    var deviceRegistrar: DeviceRegistrar?

    private let logger = Logger(subsystem: "nl.trackdown.Trackdown", category: "notifications")

    func application(
        _ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        guard let deviceRegistrar else { return }
        Task { await deviceRegistrar.receive(token: deviceToken) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        // The registrar asks again at its next sync.
        logger.error("No APNs device token: \(error, privacy: .public)")
    }
}
