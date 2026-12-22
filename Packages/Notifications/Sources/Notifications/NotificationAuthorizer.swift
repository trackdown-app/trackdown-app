import UserNotifications

/// Whether the app may show notifications.
public enum NotificationPermission: Sendable, Hashable {
    /// The player was never asked. Asking shows the system's prompt, which it does only once per install.
    case notDetermined
    /// Refused, or turned off later. Only the Settings app can change it.
    case denied
    case allowed
}

/// The system's say over notifications.
@MainActor
public protocol NotificationAuthorizer {
    func permission() async -> NotificationPermission

    /// Shows the system's prompt and returns once the player answered it.
    func request() async throws
}

/// The permission of this app on this iPhone.
public struct SystemNotificationAuthorizer: NotificationAuthorizer {
    public init() {}

    public func permission() async -> NotificationPermission {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: .notDetermined
        case .denied: .denied
        default: .allowed
        }
    }

    public func request() async throws {
        _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }
}
