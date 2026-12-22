import GameCore

/// Something the server sends push notifications about, by the name the API uses.
///
/// Not an enum, so a topic stored by another version of the app still decodes. The server ignores a topic it does
/// not know.
public struct NotificationTopic: RawRepresentable, Sendable, Hashable, Codable {
    public var rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// News about the game.
    public static let news = Self(rawValue: "news")

    /// A new network to play.
    public static let newNetworks = Self(rawValue: "new-networks")

    /// `network` came out.
    public static func upcoming(_ network: UpcomingNetwork) -> Self {
        Self(rawValue: "upcoming:\(network.rawValue)")
    }
}
