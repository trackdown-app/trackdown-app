import Foundation
import GameCore
import Observation
import os

/// What the player wants to be notified about, and whether the system lets the app do so.
///
/// Turning something on asks for permission the first time, and changes nothing without it. A choice made earlier
/// stays stored while permission is off, but shows as off, so it is back once the player allows notifications again.
@MainActor
@Observable
public final class NotificationSettings {
    static let dailyReminderKey = "dailyReminder"
    /// Stored as minutes since midnight.
    static let dailyReminderTimeKey = "dailyReminderTime"

    /// As of the last ``refresh()``.
    public private(set) var permission: NotificationPermission = .notDetermined

    /// When the daily reminder comes, on the player's own clock. Kept while the reminder is off.
    public private(set) var dailyReminderTime: ReminderTime

    private var topics: Set<NotificationTopic>
    private var wantsDailyReminder: Bool

    @ObservationIgnored private let registrar: DeviceRegistrar
    @ObservationIgnored private let reminder: DailyReminder
    @ObservationIgnored private let authorizer: any NotificationAuthorizer
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let onAnswer: (Bool) -> Void
    @ObservationIgnored private let logger = Logger(subsystem: "nl.trackdown.Trackdown", category: "notifications")

    /// - Parameters:
    ///   - registrar: Stores the topics and tells the server about them.
    ///   - reminder: Schedules the daily reminder.
    ///   - authorizer: Where the permission comes from.
    ///   - defaults: Where the daily reminder choice and its time are kept.
    ///   - onAnswer: The player answered the system's prompt, with whether they allowed notifications. Not called for
    ///     a change in the Settings app.
    public init(
        registrar: DeviceRegistrar,
        reminder: DailyReminder,
        authorizer: any NotificationAuthorizer = SystemNotificationAuthorizer(),
        defaults: UserDefaults = .standard,
        onAnswer: @escaping (Bool) -> Void = { _ in }
    ) {
        self.registrar = registrar
        self.reminder = reminder
        self.authorizer = authorizer
        self.defaults = defaults
        self.onAnswer = onAnswer
        topics = registrar.topics
        wantsDailyReminder = defaults.bool(forKey: Self.dailyReminderKey)
        let minutes = defaults.object(forKey: Self.dailyReminderTimeKey) as? Int
        dailyReminderTime = minutes.map { ReminderTime(hour: $0 / 60, minute: $0 % 60) } ?? .standard
    }

    /// Reads the permission again and schedules the daily reminder anew. The player can change the permission in the
    /// Settings app at any time, so call this whenever the app comes to the foreground.
    public func refresh() async {
        permission = await authorizer.permission()
        registrar.isAllowed = permission == .allowed
        await scheduleReminder()
    }

    /// Does what ``refresh()`` does, then brings the server up to date. Without permission that removes the device.
    /// Call it when the network or the time zone changes.
    public func sync() async {
        await refresh()
        await registrar.sync()
    }

    /// Whether the player gets notifications about `topic`.
    public func isOn(_ topic: NotificationTopic) -> Bool {
        permission == .allowed && topics.contains(topic)
    }

    /// Turns notifications about `topic` on or off, and tells the server.
    public func set(_ topic: NotificationTopic, on isOn: Bool) async {
        if isOn {
            guard await askIfNeeded() else { return }
            topics.insert(topic)
        } else {
            topics.remove(topic)
        }
        await registrar.setTopics(topics)
    }

    /// Whether the player gets a reminder of the daily puzzle. The app schedules it itself; the server knows nothing
    /// about it.
    public var isDailyReminderOn: Bool {
        permission == .allowed && wantsDailyReminder
    }

    /// Turns the daily reminder on or off.
    public func setDailyReminder(on isOn: Bool) async {
        if isOn {
            guard await askIfNeeded() else { return }
        }
        wantsDailyReminder = isOn
        defaults.set(isOn, forKey: Self.dailyReminderKey)
        await scheduleReminder()
    }

    /// Moves the daily reminder to `time`.
    public func setDailyReminderTime(_ time: ReminderTime) async {
        dailyReminderTime = time
        defaults.set(time.hour * 60 + time.minute, forKey: Self.dailyReminderTimeKey)
        await scheduleReminder()
    }

    /// The player finished today's `puzzle`, so there is nothing left to remind them of until the next one.
    public func finished(_ puzzle: Puzzle) async {
        reminder.finish(puzzle)
        await refresh()
    }

    private func scheduleReminder() async {
        await reminder.schedule(at: isDailyReminderOn ? dailyReminderTime : nil)
    }

    /// Asks for permission after a finished game, unless the player answered before.
    ///
    /// - Returns: Whether the player just allowed notifications, and so can choose what to get.
    public func askAfterFinishedGame() async -> Bool {
        await refresh()
        guard permission == .notDetermined else { return false }
        return await askIfNeeded()
    }

    /// Asks when the player was never asked before.
    ///
    /// - Returns: Whether notifications are allowed.
    private func askIfNeeded() async -> Bool {
        await refresh()
        if permission == .notDetermined {
            do {
                try await authorizer.request()
            } catch {
                logger.error("Asking for notification permission failed: \(error, privacy: .public)")
            }
            await refresh()
            if permission != .notDetermined { onAnswer(permission == .allowed) }
        }
        return permission == .allowed
    }
}
