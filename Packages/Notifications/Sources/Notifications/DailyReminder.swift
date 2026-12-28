import Foundation
import GameCore
import os

/// Keeps the reminders of the daily puzzle scheduled on this iPhone. The server knows nothing about them.
@MainActor
public final class DailyReminder {
    static let finishedKey = "finishedPuzzleDays"

    private let center: any ReminderCenter
    private let networkChoice: NetworkChoice
    private let defaults: UserDefaults
    private let timeZone: () -> TimeZone
    private let now: () -> Date
    private let logger = Logger(subsystem: "nl.trackdown.Trackdown", category: "notifications")

    /// When to remind, or `nil` for never.
    private var time: ReminderTime?
    private var isUpdating = false
    private var needsUpdate = false

    public init(
        center: any ReminderCenter = SystemReminderCenter(),
        networkChoice: NetworkChoice = NetworkChoice(),
        defaults: UserDefaults = .standard,
        timeZone: @escaping () -> TimeZone = { .current },
        now: @escaping () -> Date = { Date() }
    ) {
        self.center = center
        self.networkChoice = networkChoice
        self.defaults = defaults
        self.timeZone = timeZone
        self.now = now
    }

    /// Remembers that the player finished `puzzle`, for the next ``schedule(at:)``. Kept between launches, so a launch
    /// without a connection knows it too.
    func finish(_ puzzle: Puzzle) {
        var days = finishedDays
        days[puzzle.network.rawValue] = puzzle.date.iso8601
        defaults.set(days, forKey: Self.finishedKey)
    }

    /// Schedules the coming reminders at `time`, or removes them all for `nil`. Skips the puzzle the player finished on
    /// the network being played.
    ///
    /// One update at a time: a change during another one is scheduled right after it, so the latest always wins.
    func schedule(at time: ReminderTime?) async {
        self.time = time
        needsUpdate = true
        guard !isUpdating else { return }
        isUpdating = true
        defer { isUpdating = false }
        while needsUpdate {
            needsUpdate = false
            do {
                try await center.replaceReminders(with: reminders)
            } catch {
                // Not retried here: the next time the app opens schedules them again.
                logger.error("Scheduling the daily reminder failed: \(error, privacy: .public)")
            }
        }
    }

    private var reminders: [Date] {
        guard let time else { return [] }
        return ReminderSchedule.reminders(
            at: time, timeZone: timeZone(), now: now(),
            finished: finishedDays[networkChoice.network.rawValue].flatMap(PuzzleDate.init(iso8601:)))
    }

    /// The day of the last puzzle finished on its own day, by network.
    private var finishedDays: [String: String] {
        defaults.dictionary(forKey: Self.finishedKey) as? [String: String] ?? [:]
    }
}
