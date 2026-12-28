import Notifications
import UIKit
import UserNotifications
import os

/// Receives the APNs device token, which the system only hands to an app delegate, and the notifications the player
/// taps.
final class AppDelegate: NSObject, UIApplicationDelegate {
    /// Set by `TrackdownApp` before anything asks for a token. When a tap launches the app, the notification arrives
    /// before this is set, and opens as soon as it is.
    var model: AppModel? {
        didSet {
            guard let model, let notification = launchNotification else { return }
            launchNotification = nil
            model.open(notification)
        }
    }

    /// The notification that launched the app, until there is a model to open it.
    private var launchNotification: OpenedNotification?

    private let logger = Logger(subsystem: "nl.trackdown.Trackdown", category: "notifications")

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // The system only reports the tap that launched the app to a delegate set before this returns.
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(
        _ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        guard let model else { return }
        Task { await model.deviceRegistrar.receive(token: deviceToken) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        // The registrar asks again at its next sync.
        logger.error("No APNs device token: \(error, privacy: .public)")
    }
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    /// A notification that arrives while the app is open shows as it would outside it.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        let notification = OpenedNotification(userInfo: response.notification.request.content.userInfo)
        if let model {
            model.open(notification)
        } else {
            launchNotification = notification
        }
    }
}
