import Foundation
import GameCore
import Testing
import UserNotifications

@testable import Notifications

@Suite("Reminder schedule")
struct ReminderScheduleTests {
    /// The first `count` reminders after `now`, as the clock in `zone` shows them.
    func reminders(
        _ count: Int, at time: ReminderTime = .standard, in zone: String, after now: String, finished: String? = nil
    ) throws -> [String] {
        let timeZone = try #require(TimeZone(identifier: zone))
        let reminders = ReminderSchedule.reminders(
            at: time, timeZone: timeZone, now: try Date(now, strategy: .iso8601),
            finished: finished.flatMap(PuzzleDate.init(iso8601:)))
        #expect(reminders.count == ReminderSchedule.length)
        let style = Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day()
            .dateTimeSeparator(.space).time(includingFractionalSeconds: false)
        return reminders.prefix(count).map { String($0.formatted(style).dropLast(3)) }
    }

    @Test("Comes every day at the chosen time, from today while that is still ahead")
    func everyDay() throws {
        #expect(
            try reminders(2, in: "Europe/Amsterdam", after: "2027-01-10T08:59:00+01:00")
                == ["2027-01-10 09:00", "2027-01-11 09:00"])
        #expect(
            try reminders(2, in: "Europe/Amsterdam", after: "2027-01-10T09:00:00+01:00")
                == ["2027-01-11 09:00", "2027-01-12 09:00"])
        #expect(
            try reminders(
                1, at: ReminderTime(hour: 21, minute: 45), in: "Europe/Amsterdam", after: "2027-01-10T09:00:00+01:00")
                == ["2027-01-10 21:45"])
    }

    @Test("Skips the day of a finished puzzle only")
    func finishedDay() throws {
        #expect(
            try reminders(
                2, in: "Europe/Amsterdam", after: "2027-01-10T08:00:00+01:00", finished: "2027-01-10")
                == ["2027-01-11 09:00", "2027-01-12 09:00"])
        #expect(
            try reminders(
                1, in: "Europe/Amsterdam", after: "2027-01-10T08:00:00+01:00", finished: "2027-01-09")
                == ["2027-01-10 09:00"])
    }

    @Test("Keeps the time on the clock when the clocks change")
    func clockChange() throws {
        // Forward on 28 March 2027, back on 31 October 2027.
        #expect(
            try reminders(3, in: "Europe/Amsterdam", after: "2027-03-27T08:00:00+01:00")
                == ["2027-03-27 09:00", "2027-03-28 09:00", "2027-03-29 09:00"])
        #expect(
            try reminders(3, in: "Europe/Amsterdam", after: "2027-10-30T08:00:00+02:00")
                == ["2027-10-30 09:00", "2027-10-31 09:00", "2027-11-01 09:00"])
    }

    @Test("A time the clocks skip still gets a reminder, an hour later")
    func skippedTime() throws {
        #expect(
            try reminders(
                3, at: ReminderTime(hour: 2, minute: 30), in: "Europe/Amsterdam", after: "2027-03-27T00:00:00+01:00")
                == ["2027-03-27 02:30", "2027-03-28 03:30", "2027-03-29 02:30"])
    }

    @Test("A time the clocks show twice gets one reminder")
    func repeatedTime() throws {
        #expect(
            try reminders(
                3, at: ReminderTime(hour: 2, minute: 30), in: "Europe/Amsterdam", after: "2027-10-30T00:00:00+02:00")
                == ["2027-10-30 02:30", "2027-10-31 02:30", "2027-11-01 02:30"])
    }

    @Test("East of Amsterdam, waits until that day's puzzle is out")
    func beforeThePuzzle() throws {
        // Midnight in Amsterdam is 08:00 in Tokyo in winter, and 07:00 from 28 March 2027.
        #expect(
            try reminders(
                3, at: ReminderTime(hour: 7, minute: 30), in: "Asia/Tokyo", after: "2027-03-27T00:00:00+09:00")
                == ["2027-03-27 08:00", "2027-03-28 08:00", "2027-03-29 07:30"])
        // And noon in Auckland in January.
        #expect(
            try reminders(1, in: "Pacific/Auckland", after: "2027-01-10T00:00:00+13:00") == ["2027-01-10 12:00"])
    }

    @Test("West of Amsterdam, an evening reminder is about the puzzle already out for the next day")
    func nextDaysPuzzle() throws {
        let evening = ReminderTime(hour: 20, minute: 0)
        let now = "2027-01-10T08:00:00-08:00"
        // The puzzle of the 10th is over by 15:00 in Los Angeles.
        #expect(
            try reminders(1, at: evening, in: "America/Los_Angeles", after: now, finished: "2027-01-10")
                == ["2027-01-10 20:00"])
        #expect(
            try reminders(1, at: evening, in: "America/Los_Angeles", after: now, finished: "2027-01-11")
                == ["2027-01-11 20:00"])
    }
}

@MainActor
@Suite("Daily reminder")
struct DailyReminderTests {
    let device: TestDevice
    let authorizer = FakeAuthorizer(.allowed)

    init() throws {
        device = try TestDevice()
        device.now = try Date("2027-01-10T08:00:00+01:00", strategy: .iso8601)
    }

    func launch() -> NotificationSettings {
        NotificationSettings(
            registrar: device.launch(), reminder: device.reminder(), authorizer: authorizer, defaults: device.defaults)
    }

    func puzzle(_ day: String, network: Network = .nl) throws -> Puzzle {
        let date = try #require(PuzzleDate(iso8601: day))
        return Puzzle(
            network: network, number: 1, date: date, maxGuesses: 6,
            nextPuzzleAt: PuzzleCalendar.nextPuzzle(after: PuzzleCalendar.start(of: date)))
    }

    func expectNext(_ expected: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        #expect(
            device.reminderCenter.dates.first == (try Date(expected, strategy: .iso8601)),
            sourceLocation: sourceLocation)
    }

    @Test("Schedules nothing until it is turned on, and nothing once it is off again")
    func onAndOff() async throws {
        let settings = launch()
        await settings.sync()
        #expect(device.reminderCenter.dates.isEmpty)

        await settings.setDailyReminder(on: true)
        #expect(device.reminderCenter.dates.count == ReminderSchedule.length)
        try expectNext("2027-01-10T09:00:00+01:00")

        await settings.setDailyReminder(on: false)
        #expect(device.reminderCenter.dates.isEmpty)
    }

    @Test("Moves to the time the player picks, which is kept between launches")
    func pickedTime() async throws {
        let settings = launch()
        #expect(settings.dailyReminderTime == .standard)
        await settings.setDailyReminder(on: true)
        await settings.setDailyReminderTime(ReminderTime(hour: 18, minute: 5))
        try expectNext("2027-01-10T18:05:00+01:00")

        let relaunched = launch()
        #expect(relaunched.dailyReminderTime == ReminderTime(hour: 18, minute: 5))
        await relaunched.refresh()
        try expectNext("2027-01-10T18:05:00+01:00")
    }

    @Test("Picking a time while the reminder is off schedules nothing")
    func pickedTimeWhileOff() async {
        let settings = launch()
        await settings.refresh()
        await settings.setDailyReminderTime(ReminderTime(hour: 18, minute: 5))
        #expect(device.reminderCenter.dates.isEmpty)
    }

    @Test("Skips today once its puzzle is finished, also after a relaunch without a connection")
    func finished() async throws {
        let settings = launch()
        await settings.setDailyReminder(on: true)

        await settings.finished(try puzzle("2027-01-10"))
        try expectNext("2027-01-11T09:00:00+01:00")

        await launch().refresh()
        try expectNext("2027-01-11T09:00:00+01:00")
    }

    @Test("Follows the network being played")
    func otherNetwork() async throws {
        let settings = launch()
        await settings.setDailyReminder(on: true)
        await settings.finished(try puzzle("2027-01-10"))

        device.networkChoice.network = .gb
        await settings.sync()
        try expectNext("2027-01-10T09:00:00+01:00")

        await settings.finished(try puzzle("2027-01-10", network: .gb))
        device.networkChoice.network = .nl
        await settings.sync()
        try expectNext("2027-01-11T09:00:00+01:00")
    }

    @Test("Opening the app schedules the days that have come within reach")
    func opensLater() async throws {
        let settings = launch()
        await settings.setDailyReminder(on: true)

        device.now = try Date("2027-01-20T12:00:00+01:00", strategy: .iso8601)
        await settings.refresh()

        try expectNext("2027-01-21T09:00:00+01:00")
        #expect(device.reminderCenter.dates.count == ReminderSchedule.length)
    }

    @Test("Moves along to another time zone")
    func timeZoneChange() async throws {
        let settings = launch()
        await settings.setDailyReminder(on: true)

        device.timeZone = "America/New_York"
        await settings.sync()
        try expectNext("2027-01-10T09:00:00-05:00")
    }

    @Test("Turned off in the Settings app, it comes back once notifications are allowed again")
    func permission() async throws {
        let settings = launch()
        await settings.setDailyReminder(on: true)

        authorizer.current = .denied
        await settings.refresh()
        #expect(device.reminderCenter.dates.isEmpty)

        authorizer.current = .allowed
        await settings.refresh()
        try expectNext("2027-01-10T09:00:00+01:00")
    }

    @Test("A change while another one is being scheduled wins")
    func changeDuringChange() async {
        let settings = launch()
        await settings.setDailyReminder(on: true)
        device.reminderCenter.duringNextChange = { await settings.setDailyReminder(on: false) }
        await settings.setDailyReminderTime(ReminderTime(hour: 18, minute: 5))
        #expect(device.reminderCenter.dates.isEmpty)
    }

    @Test("Scheduling that failed is done again when the app opens")
    func failure() async throws {
        let settings = launch()
        await settings.setDailyReminder(on: true)
        device.reminderCenter.failsNextChange = true
        await settings.setDailyReminderTime(ReminderTime(hour: 18, minute: 5))
        try expectNext("2027-01-10T09:00:00+01:00")

        await settings.refresh()
        try expectNext("2027-01-10T18:05:00+01:00")
    }
}

@MainActor
@Suite("Reminder notification")
struct ReminderNotificationTests {
    @Test("Opens today's puzzle on the network being played, and does not count as a campaign")
    func link() {
        let content = SystemReminderCenter.content()
        let notification = OpenedNotification(userInfo: content.userInfo)
        #expect(notification.link == .today(nil))
        #expect(notification.id == nil)
        #expect(!content.title.isEmpty)
        #expect(!content.body.isEmpty)
    }

    @Test(
        "Fires at its moment, whatever calendar the player uses",
        arguments: [Calendar.Identifier.gregorian, .buddhist, .japanese, .persian, .islamicUmmAlQura, .hebrew])
    func trigger(identifier: Calendar.Identifier) throws {
        let calendar = Calendar(identifier: identifier)
        let date = try #require(Calendar(identifier: .gregorian).dateInterval(of: .minute, for: Date())?.end)
            .addingTimeInterval(20 * 24 * 60 * 60)
        let trigger = SystemReminderCenter.trigger(at: date, calendar: calendar)

        #expect(!trigger.repeats)
        // No year and no time zone: the clock decides.
        #expect(trigger.dateComponents.timeZone == nil)
        #expect(
            calendar.nextDate(after: Date(), matching: trigger.dateComponents, matchingPolicy: .nextTime) == date)
    }
}
