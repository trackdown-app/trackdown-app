import Foundation
import GameCore
import Notifications
import Testing
import TrackdownAPI

@Suite("Device service")
struct TrackdownDeviceServiceTests {
    static let token = String(repeating: "3f", count: 32)

    static let registration = DeviceRegistration(
        token: token, environment: .production, locale: .nl, timeZone: "Europe/Amsterdam", network: .ret,
        topics: [.upcoming(.de), .news])

    private func service(_ transport: MockTransport) -> TrackdownDeviceService {
        let configuration = APIConfiguration(
            baseURL: URL(string: "https://trackdown.nl")!, clientKey: "test-key", appVersion: "1.0.0")
        return TrackdownDeviceService(client: Client(apiConfiguration: configuration, transport: transport))
    }

    @Test("Registers with a PUT on the token")
    func register() async throws {
        let transport = MockTransport(MockResponse(status: 204))

        try await service(transport).register(Self.registration)

        let sent = try #require(await transport.sent.first)
        #expect(sent.request.method == .put)
        #expect(sent.request.path == "/api/v1/devices/\(Self.token)")
        #expect(sent.request.headerFields[.trackdownClientKey] == "test-key")
        #expect(
            try jsonObject(sent.body) == [
                "environment": "production", "locale": "nl", "timeZone": "Europe/Amsterdam", "network": "ret",
                "topics": ["news", "upcoming:de"],
            ])
    }

    @Test("Removes with a DELETE on the token")
    func remove() async throws {
        let transport = MockTransport(MockResponse(status: 204))

        try await service(transport).remove(token: Self.token)

        let sent = try #require(await transport.sent.first)
        #expect(sent.request.method == .delete)
        #expect(sent.request.path == "/api/v1/devices/\(Self.token)")
        #expect(sent.body == nil)
    }

    @Test(
        "Throws when the server refuses",
        arguments: [
            MockResponse.apiError("invalid_input", status: 400),
            .apiError("rate_limited", status: 429),
            .apiError("service_unavailable", status: 503),
            MockResponse(status: 502),
        ])
    func refused(_ response: MockResponse) async {
        await #expect(throws: (any Error).self) {
            try await service(MockTransport(response)).register(Self.registration)
        }
        await #expect(throws: (any Error).self) {
            try await service(MockTransport(response)).remove(token: Self.token)
        }
    }
}
