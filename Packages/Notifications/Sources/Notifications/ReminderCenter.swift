import Foundation
import UserNotifications

/// Where reminders of the daily puzzle wait until they are due.
@MainActor
public protocol ReminderCenter {
    /// Schedules a reminder at each of `dates`, in place of every reminder still waiting. At most
    /// ``ReminderSchedule/length`` of them.
    func replaceReminders(with dates: [Date]) async throws
}

/// Local notifications on this iPhone.
public struct SystemReminderCenter: ReminderCenter {
    /// One for each reminder that can be waiting. A new reminder replaces the one waiting under the same identifier.
    private static let identifiers = (0..<ReminderSchedule.length).map { "dailyReminder.\($0)" }

    public init() {}

    public func replaceReminders(with dates: [Date]) async throws {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: Array(Self.identifiers.dropFirst(dates.count)))
        for (identifier, date) in zip(Self.identifiers, dates) {
            try await center.add(
                UNNotificationRequest(
                    identifier: identifier, content: Self.content(), trigger: Self.trigger(at: date)))
        }
    }

    static func content() -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = String(
            localized: "A new station to find", bundle: .module, comment: "Title of the daily reminder notification.")
        content.body = String(
            localized: "Today's puzzle is out. Can you track it down?", bundle: .module,
            comment: "Text of the daily reminder notification.")
        content.sound = .default
        // The site's root: today's puzzle on the network being played. See `OpenedNotification`.
        content.userInfo = ["link": "/"]
        return content
    }

    /// Fires at `date` as the clock shows it now, so a player who travels gets it at the same time of day even before
    /// the app is opened again and reschedules.
    ///
    /// The system reads the components in the player's own calendar, so they are made with it too. Without the year,
    /// which not every calendar counts alike; a reminder is never that far ahead.
    static func trigger(at date: Date, calendar: Calendar = .current) -> UNCalendarNotificationTrigger {
        UNCalendarNotificationTrigger(
            dateMatching: calendar.dateComponents([.month, .day, .hour, .minute], from: date), repeats: false)
    }
}
