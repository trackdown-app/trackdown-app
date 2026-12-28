import Foundation
import GameCore
import Notifications
import Testing

@testable import GameScreens

@MainActor
@Suite("Choose network model")
struct ChooseNetworkModelTests {
    let service = FakePuzzleService()

    func makeModel(
        current: Network = .nl, games: [GameKey: StoredGame] = [:], notifications: NotificationSettings
    ) -> ChooseNetworkModel {
        ChooseNetworkModel(
            current: current, store: GameStore(service: service, storage: MemoryGameStorage(games)),
            notifications: notifications)
    }

    func makeModel(current: Network = .nl, games: [GameKey: StoredGame] = [:]) throws -> ChooseNetworkModel {
        makeModel(current: current, games: games, notifications: try makeNotifications(FakeAuthorizer(.allowed)))
    }

    func makeNotifications(_ authorizer: FakeAuthorizer) throws -> NotificationSettings {
        let defaults = try #require(UserDefaults(suiteName: "ChooseNetworkModelTests.\(UUID().uuidString)"))
        return NotificationSettings(
            registrar: DeviceRegistrar(
                environment: .development, server: try #require(URL(string: "https://trackdown.nl")),
                service: FakeDeviceService(), networkChoice: NetworkChoice(defaults: defaults), defaults: defaults,
                requestToken: {}),
            reminder: DailyReminder(center: FakeReminderCenter(), defaults: defaults),
            authorizer: authorizer, defaults: defaults)
    }

    @Test("Lists every playable network, the current one chosen and Belgium new")
    func networks() throws {
        let model = try makeModel(current: .gb)
        #expect(model.networks.map(\.network) == [.nl, .gb, .lu, .ret, .be])
        #expect(model.networks.filter(\.isChosen).map(\.network) == [.gb])
        #expect(model.networks.filter(\.isNew).map(\.network) == [.be])
        #expect(model.upcoming == [.de, .ch, .jp])
    }

    @Test("Loads each network's own streak")
    func streaks() async throws {
        // Puzzles 141 and 142 solved on their day at the Dutch network; nothing played at the British one.
        let won = StoredGame(guesses: ["ut"], archive: false, outcome: .won)
        let model = try makeModel(games: [
            GameKey(network: .nl, number: 141): won,
            GameKey(network: .nl, number: 142): won,
        ])
        await model.load()

        #expect(model.networks.first { $0.network == .nl }?.streak == 2)
        #expect(model.networks.first { $0.network == .gb }?.streak == 0)
    }

    @Test(
        "Search filters playable and upcoming networks by name or code",
        arguments: [
            ("brit", [Network.gb], [UpcomingNetwork]()),
            ("NL", [.nl], []),
            ("london", [.lu], []),
            ("LU", [.lu], []),
            ("rotterdam", [.ret], []),
            ("tram", [.ret], []),
            ("RET", [.ret], []),
            ("belg", [.be], []),
            ("BE", [.be], []),
            ("railway", [.nl, .be], []),
            ("zwitser", [], []),
            ("switz", [], [.ch]),
            ("  ", [.nl, .gb, .lu, .ret, .be], [.de, .ch, .jp]),
        ])
    func search(query: String, networks: [Network], upcoming: [UpcomingNetwork]) throws {
        let model = try makeModel()
        model.query = query
        #expect(model.networks.map(\.network) == networks)
        #expect(model.upcoming == upcoming)
        #expect(model.isEmpty == (networks.isEmpty && upcoming.isEmpty))
    }

    // MARK: - Notify me

    @Test("Notify me asks for permission, turns on for that network only, and is still on next time")
    func notify() async throws {
        let authorizer = FakeAuthorizer(.notDetermined, answer: .allowed)
        let notifications = try makeNotifications(authorizer)
        let model = makeModel(notifications: notifications)

        await model.setNotified(true, for: .de)

        #expect(authorizer.requests == 1)
        #expect(model.isNotified(.de))
        #expect(!model.isNotified(.ch))
        #expect(model.blockedNetwork == nil)
        #expect(makeModel(notifications: notifications).isNotified(.de))

        await model.setNotified(false, for: .de)
        #expect(!model.isNotified(.de))
    }

    @Test("Refusing the prompt leaves Notify me off, without an alert right after it")
    func notifyRefused() async throws {
        let model = makeModel(notifications: try makeNotifications(FakeAuthorizer(.notDetermined, answer: .denied)))

        await model.setNotified(true, for: .de)

        #expect(!model.isNotified(.de))
        #expect(model.blockedNetwork == nil)
    }

    @Test("Refused earlier, Notify me points to the Settings app instead")
    func notifyBlocked() async throws {
        let authorizer = FakeAuthorizer(.denied, answer: .denied)
        let model = makeModel(notifications: try makeNotifications(authorizer))

        await model.setNotified(true, for: .jp)

        #expect(authorizer.requests == 0)
        #expect(!model.isNotified(.jp))
        #expect(model.blockedNetwork == .jp)
    }
}
