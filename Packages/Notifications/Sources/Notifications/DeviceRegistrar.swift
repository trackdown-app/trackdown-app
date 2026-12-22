import Foundation
import GameCore
import os

/// Keeps the server's record of this device up to date: its APNs token, topics, network, language and time zone.
///
/// Call ``sync()`` whenever one of those may have changed, and when the app comes to the foreground. It only calls the
/// server when there is something to tell. A call that fails is made again at the next sync, also after a relaunch.
///
/// Without topics the device is not registered, and the app does not ask Apple for a token unless it needs one to
/// remove an earlier registration.
@MainActor
public final class DeviceRegistrar {
    /// How old a registration may get before it is sent again. The server drops devices it has not heard from for
    /// 60 days.
    static let refreshInterval: TimeInterval = 7 * 24 * 60 * 60

    static let topicsKey = "notificationTopics"

    /// The last registration sent, kept between launches.
    private struct Record: Codable {
        var registration: DeviceRegistration
        /// When the server accepted it. `nil` while it is unknown whether the server has it: a call is on its way, or
        /// failed and may still have arrived.
        var acceptedAt: Date?
    }

    private let environment: APSEnvironment
    private let recordKey: String
    private let service: any DeviceService
    private let networkChoice: NetworkChoice
    private let defaults: UserDefaults
    private let locale: () -> StationLocale
    private let timeZone: () -> String
    private let now: () -> Date
    private let requestToken: () -> Void
    private let logger = Logger(subsystem: "nl.trackdown.Trackdown", category: "notifications")

    /// Whether the system lets the app show notifications. While it does not, the next ``sync()`` removes the device
    /// from the server; ``topics`` stay stored, and are registered again once it does.
    var isAllowed = true

    /// This launch's token. Never read from storage: Apple may have replaced it since.
    private var token: String?
    private var isSyncing = false
    private var needsSync = false

    /// - Parameters:
    ///   - server: The API's origin. Each server has its own record of the device.
    ///   - requestToken: Asks the system for the APNs token, which comes back through ``receive(token:)``.
    public init(
        environment: APSEnvironment,
        server: URL,
        service: any DeviceService,
        networkChoice: NetworkChoice = NetworkChoice(),
        defaults: UserDefaults = .standard,
        locale: @escaping () -> StationLocale = { .device },
        timeZone: @escaping () -> String = { TimeZone.current.identifier },
        now: @escaping () -> Date = { Date() },
        requestToken: @escaping () -> Void
    ) {
        self.environment = environment
        recordKey = "deviceRegistration.\(server.absoluteString)"
        self.service = service
        self.networkChoice = networkChoice
        self.defaults = defaults
        self.locale = locale
        self.timeZone = timeZone
        self.now = now
        self.requestToken = requestToken
    }

    /// What the player wants to hear about, kept between launches. Empty until they choose something.
    public var topics: Set<NotificationTopic> {
        Set((defaults.stringArray(forKey: Self.topicsKey) ?? []).map(NotificationTopic.init))
    }

    /// Stores the player's choice and tells the server. No topics removes the device from the server.
    public func setTopics(_ topics: Set<NotificationTopic>) async {
        defaults.set(topics.map(\.rawValue).sorted(), forKey: Self.topicsKey)
        await sync()
    }

    /// The system handed over the device's APNs token.
    public func receive(token: Data) async {
        self.token = token.map { String(format: "%02x", $0) }.joined()
        await sync()
    }

    /// Brings the server up to date. One call at a time: a sync asked for during another one runs right after it, so
    /// the server always ends with the latest state.
    public func sync() async {
        needsSync = true
        guard !isSyncing else { return }
        isSyncing = true
        // Its own task, because it also sends changes other callers made: cancelling this caller must not stop those.
        await Task { await updateUntilDone() }.value
    }

    private func updateUntilDone() async {
        defer { isSyncing = false }
        while needsSync {
            needsSync = false
            do {
                try await update()
            } catch {
                // Not retried here: the server may be down or the device offline. The next sync tries again.
                logger.error("Updating the device registration failed: \(error, privacy: .private)")
            }
        }
    }

    private func update() async throws {
        let topics = isAllowed ? self.topics : []
        guard !topics.isEmpty || record != nil else { return }
        guard let token else {
            requestToken()
            return
        }

        guard !topics.isEmpty else {
            // Only this iPhone's own token. After a restore, the stored one belongs to the old iPhone.
            if record?.registration.token == token {
                // Stored before the call, so turning topics back on registers again even if the answer got lost.
                record?.acceptedAt = nil
                try await service.remove(token: token)
            }
            record = nil
            return
        }

        let registration = DeviceRegistration(
            token: token, environment: environment, locale: locale(), timeZone: timeZone(),
            network: networkChoice.network, topics: topics)
        guard needsSending(registration) else { return }

        // A replaced token is not removed from the server. After a restore onto a new iPhone, the stored one still
        // belongs to the old iPhone, which keeps its notifications.
        //
        // Stored before the call, so a registration whose answer got lost can still be removed.
        record = Record(registration: registration, acceptedAt: nil)
        try await service.register(registration)
        record = Record(registration: registration, acceptedAt: now())
    }

    private func needsSending(_ registration: DeviceRegistration) -> Bool {
        guard let record, record.registration == registration, let acceptedAt = record.acceptedAt else { return true }
        // A time in the future means the clock was changed.
        let age = now().timeIntervalSince(acceptedAt)
        return age < 0 || age >= Self.refreshInterval
    }

    private var record: Record? {
        get {
            defaults.data(forKey: recordKey).flatMap { try? JSONDecoder().decode(Record.self, from: $0) }
        }
        set {
            defaults.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: recordKey)
        }
    }
}
