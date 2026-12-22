import Foundation
import GameCore
import Testing

@testable import Notifications

@MainActor
@Suite("Device registrar")
struct DeviceRegistrarTests {
    let device: TestDevice

    init() throws {
        device = try TestDevice()
    }

    // MARK: - Registering

    @Test("Without topics it asks for no token and sends nothing")
    func noTopics() async {
        let registrar = device.launch()

        await registrar.sync()
        await registrar.receive(token: TestDevice.token)

        #expect(device.tokenRequests == 0)
        #expect(await device.service.calls.isEmpty)
    }

    @Test("Asks for a token once there are topics, and uploads when it arrives")
    func registers() async {
        let registrar = device.launch()

        await registrar.setTopics([.news, .upcoming(.de)])
        #expect(device.tokenRequests == 1)
        #expect(await device.service.calls.isEmpty)

        await registrar.receive(token: TestDevice.token)

        #expect(
            await device.service.calls == [
                .register(
                    DeviceRegistration(
                        token: "00ab0fff", environment: .development, locale: .nl, timeZone: "Europe/Amsterdam",
                        network: .nl, topics: [.news, .upcoming(.de)]))
            ])
    }

    @Test("Asks for the token again when the system did not give one")
    func tokenRequestFailed() async {
        let registrar = device.launch()
        await registrar.setTopics([.news])

        await registrar.sync()

        #expect(device.tokenRequests == 2)
    }

    @Test("Does not send the same registration again, also after a relaunch")
    func unchanged() async {
        let registrar = await device.launchRegistered()
        await registrar.sync()

        let relaunched = device.launch()
        await relaunched.receive(token: TestDevice.token)

        #expect(await device.service.calls.count == 1)
    }

    // MARK: - Registering again

    enum Change: CaseIterable {
        case token, topics, network, timeZone, locale
    }

    @Test("Sends a changed registration", arguments: Change.allCases)
    func changed(_ change: Change) async throws {
        let registrar = await device.launchRegistered()
        var expected = try #require(await device.service.registrations.last)

        switch change {
        case .token:
            expected.token = "01"
            await registrar.receive(token: Data([0x01]))
        case .topics:
            expected.topics = [.news, .newNetworks]
            await registrar.setTopics([.news, .newNetworks])
        case .network:
            expected.network = .gb
            device.networkChoice.network = .gb
            await registrar.sync()
        case .timeZone:
            expected.timeZone = "Asia/Tokyo"
            device.timeZone = "Asia/Tokyo"
            await registrar.sync()
        case .locale:
            expected.locale = .fr
            device.locale = .fr
            await registrar.sync()
        }

        // Only the new registration: a replaced token may belong to another iPhone by now, so it is not removed.
        #expect(await device.service.calls.dropFirst() == [.register(expected)])
    }

    @Test(
        "Sends an unchanged registration again after 7 days, or when the clock was set back",
        arguments: [(7 * 24 * 3600 - 1, 1), (7 * 24 * 3600, 2), (-1, 2)] as [(TimeInterval, Int)])
    func refresh(age: TimeInterval, calls: Int) async {
        let registrar = await device.launchRegistered()

        device.now += age
        await registrar.sync()

        #expect(await device.service.calls.count == calls)
    }

    @Test("Sends a change made during a call right after it")
    func changeDuringCall() async {
        let registrar = device.launch()
        await registrar.setTopics([.news])
        await device.service.onNextCall { await registrar.setTopics([.newNetworks]) }

        await registrar.receive(token: TestDevice.token)

        #expect(await device.service.registrations.map(\.topics) == [[.news], [.newNetworks]])
    }

    @Test("Finishes when the task that asked for the sync is cancelled")
    func cancelledCaller() async {
        let registrar = device.launch()
        await registrar.setTopics([.news])

        let caller = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            await registrar.receive(token: TestDevice.token)
        }
        await caller.value

        #expect(await device.service.registrations.count == 1)
    }

    @Test("Registers with another server")
    func otherServer() async throws {
        _ = await device.launchRegistered()

        device.server = try #require(URL(string: "http://localhost:5173"))
        await device.launch().receive(token: TestDevice.token)

        #expect(await device.service.registrations.count == 2)
    }

    // MARK: - Removing

    @Test("After a restore onto a new iPhone, turning everything off leaves the old iPhone registered")
    func removesAfterRestore() async {
        _ = await device.launchRegistered()
        let restored = device.launch()

        await restored.setTopics([])
        await restored.receive(token: Data([0x01]))
        await restored.sync()

        #expect(await device.service.calls.count == 1)
    }

    @Test("Removes the device once when every topic is turned off")
    func removes() async {
        let registrar = await device.launchRegistered()

        await registrar.setTopics([])
        await registrar.sync()

        #expect(await device.service.calls.dropFirst() == [.remove("00ab0fff")])
    }

    @Test("Registers again when a topic is turned back on")
    func registersAfterRemoving() async {
        let registrar = await device.launchRegistered()

        await registrar.setTopics([])
        await registrar.setTopics([.news])

        #expect(await device.service.registrations.count == 2)
    }

    // MARK: - Failures

    @Test("Sends a failed registration again at the next sync")
    func retriesRegistering() async {
        let registrar = device.launch()
        await registrar.setTopics([.news])
        await device.service.failNextCall()

        await registrar.receive(token: TestDevice.token)
        #expect(await device.service.calls.count == 1)

        await registrar.sync()
        await registrar.sync()
        #expect(await device.service.calls.count == 2)
    }

    @Test("Sends a failed registration again after a relaunch")
    func retriesAfterRelaunch() async {
        let registrar = device.launch()
        await registrar.setTopics([.news])
        await device.service.failNextCall()
        await registrar.receive(token: TestDevice.token)

        await device.launch().receive(token: TestDevice.token)

        #expect(await device.service.registrations.count == 2)
    }

    @Test("Tries a failed removal again after a relaunch, once it has the token")
    func retriesRemoving() async {
        let registrar = await device.launchRegistered()
        await device.service.failNextCall()
        await registrar.setTopics([])
        let requests = device.tokenRequests

        let relaunched = device.launch()
        await relaunched.sync()
        #expect(device.tokenRequests == requests + 1)
        await relaunched.receive(token: TestDevice.token)

        #expect(await device.service.calls.dropFirst() == [.remove("00ab0fff"), .remove("00ab0fff")])
    }

    @Test("Registers again after a failed removal, because the server may have removed the device")
    func registersAfterFailedRemoval() async {
        let registrar = await device.launchRegistered()
        await device.service.failNextCall()

        await registrar.setTopics([])
        await registrar.setTopics([.news])

        #expect(await device.service.registrations.count == 2)
    }

    @Test("Removes a device whose registration failed, because the server may still have it")
    func removesUnconfirmed() async {
        let registrar = device.launch()
        await registrar.setTopics([.news])
        await device.service.failNextCall()
        await registrar.receive(token: TestDevice.token)

        await registrar.setTopics([])

        #expect(await device.service.calls.last == .remove("00ab0fff"))
    }

    @Test("Keeps a topic this version does not know")
    func unknownTopic() async {
        device.defaults.set(["upcoming:mars"], forKey: DeviceRegistrar.topicsKey)

        #expect(device.launch().topics == [NotificationTopic(rawValue: "upcoming:mars")])
    }
}
