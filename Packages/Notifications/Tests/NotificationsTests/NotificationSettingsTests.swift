import Foundation
import GameCore
import Testing

@testable import Notifications

/// The system's permission, with the answer the player will give to the prompt.
@MainActor
final class FakeAuthorizer: NotificationAuthorizer {
    struct Failure: Error {}

    var current: NotificationPermission
    /// `nil` makes the prompt fail.
    var answer: NotificationPermission?
    private(set) var requests = 0

    init(_ current: NotificationPermission = .notDetermined, answer: NotificationPermission? = .allowed) {
        self.current = current
        self.answer = answer
    }

    func permission() async -> NotificationPermission { current }

    func request() async throws {
        requests += 1
        guard let answer else { throw Failure() }
        current = answer
    }
}

@MainActor
@Suite("Notification settings")
struct NotificationSettingsTests {
    let device: TestDevice

    init() throws {
        device = try TestDevice()
    }

    func launch(_ authorizer: FakeAuthorizer) -> NotificationSettings {
        NotificationSettings(
            registrar: device.launch(), reminder: device.reminder(), authorizer: authorizer, defaults: device.defaults)
    }

    // MARK: - Permission

    @Test("Launching and refreshing never ask")
    func neverAsksAtLaunch() async {
        let authorizer = FakeAuthorizer()
        let settings = launch(authorizer)

        await settings.refresh()

        #expect(settings.permission == .notDetermined)
        #expect(authorizer.requests == 0)
    }

    @Test("Asks after a finished game, and only until the player answered", arguments: [true, false])
    func afterFinishedGame(allows: Bool) async {
        let authorizer = FakeAuthorizer(answer: allows ? .allowed : .denied)
        let settings = launch(authorizer)

        #expect(await settings.askAfterFinishedGame() == allows)
        #expect(await settings.askAfterFinishedGame() == false)
        #expect(authorizer.requests == 1)
        // Permission alone turns nothing on.
        #expect(device.launch().topics.isEmpty)
        #expect(!settings.isDailyReminderOn)
    }

    @Test("A prompt that fails leaves everything off, and is shown again next time")
    func promptFails() async {
        let authorizer = FakeAuthorizer(answer: nil)
        let settings = launch(authorizer)

        await settings.set(.news, on: true)
        #expect(!settings.isOn(.news))

        authorizer.answer = .allowed
        await settings.set(.news, on: true)
        #expect(settings.isOn(.news))
        #expect(authorizer.requests == 2)
    }

    @Test("Reports the player's answer to the prompt once", arguments: [true, false])
    func reportsAnswer(allows: Bool) async {
        let authorizer = FakeAuthorizer(answer: nil)
        var answers: [Bool] = []
        let settings = NotificationSettings(
            registrar: device.launch(), reminder: device.reminder(), authorizer: authorizer,
            defaults: device.defaults
        ) { answers.append($0) }

        // A prompt that failed has no answer.
        await settings.set(.news, on: true)
        #expect(answers.isEmpty)

        authorizer.answer = allows ? .allowed : .denied
        await settings.set(.news, on: true)
        await settings.setDailyReminder(on: true)
        #expect(answers == [allows])

        // Changed in the Settings app.
        authorizer.current = allows ? .denied : .allowed
        await settings.refresh()
        await settings.set(.newNetworks, on: true)
        #expect(answers == [allows])
    }

    // MARK: - Topics

    @Test("Turning a topic on asks once, stores it and asks Apple for a token")
    func turnsTopicOn() async {
        let authorizer = FakeAuthorizer()
        let settings = launch(authorizer)

        await settings.set(.upcoming(.de), on: true)
        await settings.set(.news, on: true)

        #expect(settings.isOn(.upcoming(.de)))
        #expect(settings.isOn(.news))
        #expect(!settings.isOn(.newNetworks))
        #expect(authorizer.requests == 1)
        #expect(device.launch().topics == [.upcoming(.de), .news])
        #expect(device.tokenRequests > 0)
    }

    @Test("Without permission a topic stays off and the server hears nothing", arguments: [true, false])
    func refused(earlier: Bool) async {
        let authorizer = FakeAuthorizer(earlier ? .denied : .notDetermined, answer: .denied)
        let settings = launch(authorizer)

        await settings.set(.news, on: true)

        #expect(settings.permission == .denied)
        #expect(!settings.isOn(.news))
        #expect(authorizer.requests == (earlier ? 0 : 1))
        #expect(device.launch().topics.isEmpty)
        #expect(device.tokenRequests == 0)
    }

    @Test("Turning the last topic off removes the device from the server")
    func turnsTopicOff() async {
        let registrar = await device.launchRegistered()
        let settings = NotificationSettings(
            registrar: registrar, reminder: device.reminder(), authorizer: FakeAuthorizer(.allowed),
            defaults: device.defaults)
        await settings.refresh()
        #expect(settings.isOn(.news))

        await settings.set(.news, on: false)

        #expect(!settings.isOn(.news))
        #expect(await device.service.calls.last == .remove("00ab0fff"))
    }

    @Test("Turned off in the Settings app, a choice shows as off until notifications are allowed again")
    func turnedOffInSettings() async {
        let authorizer = FakeAuthorizer(.allowed)
        let settings = launch(authorizer)
        await settings.set(.news, on: true)
        await settings.setDailyReminder(on: true)

        authorizer.current = .denied
        await settings.refresh()
        #expect(!settings.isOn(.news))
        #expect(!settings.isDailyReminderOn)

        authorizer.current = .allowed
        await settings.refresh()
        #expect(settings.isOn(.news))
        #expect(settings.isDailyReminderOn)
    }

    @Test("Turned off in the Settings app, the device leaves the server and comes back once allowed again")
    func removedWhileNotAllowed() async {
        let authorizer = FakeAuthorizer(.allowed)
        let settings = NotificationSettings(
            registrar: await device.launchRegistered(), reminder: device.reminder(), authorizer: authorizer,
            defaults: device.defaults)

        authorizer.current = .denied
        await settings.sync()
        await settings.sync()
        #expect(await device.service.calls.count == 2)
        #expect(await device.service.calls.last == .remove("00ab0fff"))

        authorizer.current = .allowed
        await settings.sync()
        #expect(await device.service.calls.count == 3)
        #expect(await device.service.registrations.last?.topics == [.news])
    }

    // MARK: - Daily reminder

    @Test("The daily reminder is off by default, needs permission, and is kept on the device")
    func dailyReminder() async {
        let authorizer = FakeAuthorizer()
        let settings = launch(authorizer)
        await settings.refresh()
        #expect(!settings.isDailyReminderOn)

        await settings.setDailyReminder(on: true)
        #expect(settings.isDailyReminderOn)
        #expect(authorizer.requests == 1)

        let relaunched = launch(authorizer)
        await relaunched.refresh()
        #expect(relaunched.isDailyReminderOn)

        await relaunched.setDailyReminder(on: false)
        #expect(!relaunched.isDailyReminderOn)
        #expect(device.tokenRequests == 0)
        #expect(await device.service.calls.isEmpty)
    }

    @Test("A refused daily reminder stays off")
    func dailyReminderRefused() async {
        let authorizer = FakeAuthorizer(answer: .denied)
        let settings = launch(authorizer)

        await settings.setDailyReminder(on: true)
        authorizer.current = .allowed
        await settings.refresh()

        #expect(!settings.isDailyReminderOn)
    }
}
