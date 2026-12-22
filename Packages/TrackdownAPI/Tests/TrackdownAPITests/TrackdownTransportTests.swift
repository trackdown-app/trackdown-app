import Foundation
import GameCore
import Testing

@testable import TrackdownAPI

@Suite("Transport")
struct TrackdownTransportTests {
    @Test("Sends only device calls through the session with the short timeout")
    func routes() async throws {
        let standard = MockTransport(.json(#"{"network":"nl","puzzles":[]}"#))
        let device = MockTransport(MockResponse(status: 204), MockResponse(status: 204))
        let client = Client(
            apiConfiguration: APIConfiguration(
                baseURL: URL(string: "https://trackdown.nl")!, clientKey: "test-key", appVersion: "1.0.0"),
            transport: TrackdownTransport(standard: standard, device: device))

        _ = try await TrackdownPuzzleService(client: client, stationCache: nil).puzzles(network: .nl)
        try await TrackdownDeviceService(client: client).register(TrackdownDeviceServiceTests.registration)
        try await TrackdownDeviceService(client: client).remove(token: TrackdownDeviceServiceTests.token)

        #expect(await standard.sent.map(\.operationID) == ["getPuzzleArchive"])
        #expect(await device.sent.map(\.operationID) == ["registerDevice", "removeDevice"])
    }

    @Test("Limits the whole device call, not just the time between bytes")
    func timeout() {
        let configuration = TrackdownTransport.deviceSessionConfiguration

        #expect(configuration.timeoutIntervalForResource == TrackdownTransport.deviceTimeout)
        #expect(configuration.timeoutIntervalForRequest == TrackdownTransport.deviceTimeout)
    }
}
