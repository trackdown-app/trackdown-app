import Foundation
import GameCore
import Testing

@testable import Notifications

@Suite("Opened notification")
struct OpenedNotificationTests {
    static let id = "7f1c2a4e-3b5d-4c6f-8a9b-0c1d2e3f4a5b"

    @Test("Reads the link and the id from the server's payload")
    func payload() throws {
        let json = """
            {
                "aps": {
                    "alert": { "title": "Trackdown", "body": "Rotterdam's metro is here" },
                    "sound": "default"
                },
                "link": "/ret",
                "notificationId": "\(Self.id)"
            }
            """
        let userInfo = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])

        let notification = OpenedNotification(userInfo: userInfo)

        #expect(notification.link == .today(.ret))
        #expect(notification.id == UUID(uuidString: Self.id))
    }

    @Test(
        "Turns a path on the site into its destination",
        arguments: [
            ("/", PuzzleLink.today(nil)),
            ("/nl", .today(.nl)),
            ("/en/gb?utm_source=push#top", .today(.gb)),
            ("/nl/archief/150", .archive(.nl, number: 150)),
            ("/de/ret/archief/7", .archive(.ret, number: 7)),
            ("/about", .today(nil)),
            ("https://www.trackdown.nl/ret", .today(.ret)),
        ])
    func link(path: String, expected: PuzzleLink) {
        #expect(OpenedNotification(userInfo: ["link": path]).link == expected)
    }

    @Test(
        "A link to anywhere else leads nowhere",
        arguments: ["//example.com/nl", "https://example.com/nl", "http://www.trackdown.nl/nl", "tel:123"])
    func otherSite(link: String) {
        #expect(OpenedNotification(userInfo: ["link": link]).link == nil)
    }

    @Test("A payload without a link or an id, or with something else there, has neither")
    func missing() {
        for userInfo: [AnyHashable: Any] in [[:], ["link": 1, "notificationId": 2], ["notificationId": "campaign"]] {
            let notification = OpenedNotification(userInfo: userInfo)
            #expect(notification.link == nil)
            #expect(notification.id == nil)
        }
    }
}
