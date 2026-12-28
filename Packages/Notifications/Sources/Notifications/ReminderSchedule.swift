import Foundation
import GameCore

/// A time of day on the player's own clock.
public struct ReminderTime: Sendable, Hashable {
    public var hour: Int
    public var minute: Int

    public init(hour: Int, minute: Int) {
        self.hour = hour
        self.minute = minute
    }

    /// 09:00, until the player picks another time.
    public static let standard = Self(hour: 9, minute: 0)
}

/// When to remind the player of the daily puzzle.
enum ReminderSchedule {
    /// How many reminders are scheduled ahead. A repeating notification cannot skip the day of a finished puzzle, so
    /// each day gets its own. They stop for a player who does not open the app for this long. The system keeps at most
    /// 64 per app.
    static let length = 30

    /// The next reminders after `now`, one for each day in `timeZone`.
    ///
    /// A day's reminder comes at `time`, or when that day's puzzle comes out if that is later, as it can be east of
    /// Amsterdam. Days on which the puzzle to play at that moment is the one of `finished` are left out.
    static func reminders(
        at time: ReminderTime, timeZone: TimeZone, now: Date, finished: PuzzleDate?
    ) -> [Date] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let today = calendar.startOfDay(for: now)

        // Two days more, because today's time may have passed and one puzzle may be finished.
        let reminders = (0..<length + 2).compactMap { offset -> Date? in
            guard let start = calendar.date(byAdding: .day, value: offset, to: today) else { return nil }
            var components = calendar.dateComponents([.year, .month, .day], from: start)
            let day = PuzzleDate(
                year: components.year ?? 0, month: components.month ?? 0, day: components.day ?? 0)
            components.hour = time.hour
            components.minute = time.minute
            // A time the clocks skip that day moves along with them.
            guard let chosen = calendar.date(from: components) else { return nil }

            let reminder = max(chosen, PuzzleCalendar.start(of: day))
            // West of Amsterdam the next day's puzzle may be out already, so ask for the moment, not for `day`.
            guard reminder > now, PuzzleCalendar.day(at: reminder) != finished else { return nil }
            return reminder
        }
        return Array(reminders.prefix(length))
    }
}
