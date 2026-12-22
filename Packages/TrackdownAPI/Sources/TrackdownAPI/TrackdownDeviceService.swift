import GameCore
import Notifications

/// The ``DeviceService`` the app uses: calls trackdown.nl `/api/v1/devices` through the generated ``Client``.
///
/// Any answer but `204 No Content` throws.
public struct TrackdownDeviceService: DeviceService {
    private let client: any APIProtocol

    /// - Parameter client: The API. Share the ``TrackdownPuzzleService``'s client: App Attest signs calls in order per
    ///   client, so a second one would send the server counters out of order.
    public init(client: any APIProtocol) {
        self.client = client
    }

    public func register(_ registration: DeviceRegistration) async throws {
        _ = try await client.registerDevice(
            path: .init(deviceToken: registration.token),
            body: .json(
                .init(
                    environment: .init(registration.environment),
                    locale: .init(registration.locale),
                    timeZone: registration.timeZone,
                    network: .init(registration.network),
                    topics: registration.topics.map(\.rawValue).sorted()
                ))
        ).noContent
    }

    public func remove(token: String) async throws {
        _ = try await client.removeDevice(path: .init(deviceToken: token)).noContent
    }
}

extension Components.Schemas.DeviceRegistration.EnvironmentPayload {
    fileprivate init(_ environment: APSEnvironment) {
        switch environment {
        case .development: self = .development
        case .production: self = .production
        }
    }
}

extension Components.Schemas.DeviceRegistration.LocalePayload {
    fileprivate init(_ locale: StationLocale) {
        switch locale {
        case .nl: self = .nl
        case .en: self = .en
        case .de: self = .de
        case .fr: self = .fr
        }
    }
}

extension Components.Schemas.DeviceRegistration.NetworkPayload {
    fileprivate init(_ network: Network) {
        switch network {
        case .nl: self = .nl
        case .gb: self = .gb
        case .lu: self = .lu
        case .ret: self = .ret
        case .be: self = .be
        }
    }
}
