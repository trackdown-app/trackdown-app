import Foundation
import GameCore
import Testing

@testable import Notifications

/// Records every call, and fails the next one on request.
actor FakeDeviceService: DeviceService {
    enum Call: Equatable {
        case register(DeviceRegistration)
        case remove(String)
    }

    struct Failure: Error {}

    private(set) var calls: [Call] = []
    private var failsNextCall = false
    private var duringNextCall: (@Sendable () async -> Void)?

    var registrations: [DeviceRegistration] {
        calls.compactMap { if case .register(let registration) = $0 { registration } else { nil } }
    }

    func failNextCall() {
        failsNextCall = true
    }

    /// Runs `action` while the next call is on its way.
    func onNextCall(_ action: @escaping @Sendable () async -> Void) {
        duringNextCall = action
    }

    func register(_ registration: DeviceRegistration) async throws {
        try await record(.register(registration))
    }

    func remove(token: String) async throws {
        try await record(.remove(token))
    }

    private func record(_ call: Call) async throws {
        try Task.checkCancellation()
        calls.append(call)
        if let action = duringNextCall {
            duringNextCall = nil
            await action()
        }
        if failsNextCall {
            failsNextCall = false
            throw Failure()
        }
    }
}

/// Keeps what is scheduled, and fails the next change on request.
@MainActor
final class FakeReminderCenter: ReminderCenter {
    struct Failure: Error {}

    private(set) var dates: [Date] = []
    var failsNextChange = false
    /// Runs while the next change is on its way.
    var duringNextChange: (() async -> Void)?

    func replaceReminders(with dates: [Date]) async throws {
        if let action = duringNextChange {
            duringNextChange = nil
            await action()
        }
        if failsNextChange {
            failsNextChange = false
            throw Failure()
        }
        self.dates = dates
    }
}

/// An iPhone with its own storage, server and clock. Launching again keeps all three.
@MainActor
final class TestDevice {
    static let token = Data([0x00, 0xab, 0x0f, 0xff])

    let service = FakeDeviceService()
    let reminderCenter = FakeReminderCenter()
    let defaults: UserDefaults
    let networkChoice: NetworkChoice
    var server = URL(string: "https://trackdown.nl")!
    var timeZone = "Europe/Amsterdam"
    var locale = StationLocale.nl
    var now = Date(timeIntervalSince1970: 1_800_000_000)
    private(set) var tokenRequests = 0

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "DeviceRegistrarTests.\(UUID().uuidString)"))
        networkChoice = NetworkChoice(defaults: defaults)
    }

    func launch() -> DeviceRegistrar {
        DeviceRegistrar(
            environment: .development, server: server, service: service, networkChoice: networkChoice,
            defaults: defaults,
            locale: { self.locale }, timeZone: { self.timeZone }, now: { self.now },
            requestToken: { self.tokenRequests += 1 })
    }

    func reminder() -> DailyReminder {
        DailyReminder(
            center: reminderCenter, networkChoice: networkChoice, defaults: defaults,
            timeZone: { TimeZone(identifier: self.timeZone) ?? .gmt }, now: { self.now })
    }

    /// A launch after which the server knows the device, with the news topic.
    func launchRegistered() async -> DeviceRegistrar {
        let registrar = launch()
        await registrar.setTopics([.news])
        await registrar.receive(token: Self.token)
        return registrar
    }
}
