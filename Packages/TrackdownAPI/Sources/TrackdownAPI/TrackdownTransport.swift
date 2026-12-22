import Foundation
import HTTPTypes
import OpenAPIRuntime
import OpenAPIURLSession

/// `URLSession`, with a short timeout for push device calls.
///
/// App Attest sends one call at a time, so a device call that hangs would hold up the puzzle and guesses behind it.
struct TrackdownTransport: ClientTransport {
    /// How long a device call may take. A call that runs out of time is made again at the next sync.
    static let deviceTimeout: TimeInterval = 10

    private static let deviceOperations: Set<String> = [Operations.RegisterDevice.id, Operations.RemoveDevice.id]

    private let standard: any ClientTransport
    private let device: any ClientTransport

    init(
        standard: any ClientTransport = URLSessionTransport(),
        device: any ClientTransport = URLSessionTransport(
            configuration: .init(session: URLSession(configuration: Self.deviceSessionConfiguration)))
    ) {
        self.standard = standard
        self.device = device
    }

    static var deviceSessionConfiguration: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.default
        // The whole call. The request timeout alone starts again with every byte received.
        configuration.timeoutIntervalForResource = deviceTimeout
        configuration.timeoutIntervalForRequest = deviceTimeout
        return configuration
    }

    func send(
        _ request: HTTPRequest, body: HTTPBody?, baseURL: URL, operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        let transport = Self.deviceOperations.contains(operationID) ? device : standard
        return try await transport.send(request, body: body, baseURL: baseURL, operationID: operationID)
    }
}
