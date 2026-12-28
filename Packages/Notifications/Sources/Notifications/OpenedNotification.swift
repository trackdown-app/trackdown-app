import Foundation
import GameCore

/// What the payload of a notification says to do when the player taps it.
///
/// The website's `docs/push.md` has the contract: `link`, a path on the site such as `/ret`, and `notificationId`, the
/// campaign's id.
public struct OpenedNotification: Sendable, Equatable {
    /// Where the notification leads. `nil` when the payload has no link to the site, so the app opens as it was.
    public let link: PuzzleLink?

    /// The campaign it belongs to, the same for everyone who got it. `nil` for a notification the server did not send.
    public let id: UUID?

    /// What a path in a payload is relative to.
    private static let site = URL(string: "https://www.trackdown.nl")

    public init(userInfo: [AnyHashable: Any]) {
        link = (userInfo["link"] as? String)
            .flatMap { URL(string: $0, relativeTo: Self.site) }
            .flatMap { PuzzleLink(url: $0.absoluteURL) }
        id = (userInfo["notificationId"] as? String).flatMap(UUID.init(uuidString:))
    }
}
