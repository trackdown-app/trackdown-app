import GameCore

/// The APNs environment a device token belongs to: the build's `aps-environment` entitlement.
public enum APSEnvironment: String, Sendable, Hashable, Codable {
    case development
    case production
}

/// What the server knows about a device it sends push notifications to.
public struct DeviceRegistration: Sendable, Hashable, Codable {
    /// The APNs device token, in hex.
    public var token: String
    public var environment: APSEnvironment
    /// The language notifications come in.
    public var locale: StationLocale
    /// The device's IANA time zone, such as `Europe/Amsterdam`.
    public var timeZone: String
    /// The network being played.
    public var network: Network
    public var topics: Set<NotificationTopic>

    public init(
        token: String,
        environment: APSEnvironment,
        locale: StationLocale,
        timeZone: String,
        network: Network,
        topics: Set<NotificationTopic>
    ) {
        self.token = token
        self.environment = environment
        self.locale = locale
        self.timeZone = timeZone
        self.network = network
        self.topics = topics
    }
}

/// The server's list of devices to send push notifications to.
public protocol DeviceService: Sendable {
    /// Adds the device, or replaces what the server knows about its token.
    func register(_ registration: DeviceRegistration) async throws

    /// Forgets the device with `token`. Succeeds for a token the server does not know.
    func remove(token: String) async throws
}
