import Foundation
import Testing

@testable import DesignSystem

/// Reads `Colors.xcassets` from the package sources, so the checks run on the values the app ships.
@Suite("Brand colors")
struct TrackdownColorTests {
    enum Appearance: String, CaseIterable, Sendable {
        case light, dark
    }

    struct Pair: Sendable, CustomTestStringConvertible {
        let text: String
        let background: String
        var testDescription: String { "\(text) on \(background)" }
    }

    static let names = [
        "Background", "Surface", "Soft", "Ink", "Muted", "Rule", "Empty", "Grid", "Line1", "Line2", "Line3", "OnLine",
        "Action", "OnAction", "Hero", "HeroMuted", "HeroSoft", "HeroRule",
    ]

    /// Every color used as text, on every color it is drawn on.
    static let textPairs = [
        Pair(text: "Ink", background: "Background"),
        Pair(text: "Ink", background: "Surface"),
        Pair(text: "Muted", background: "Background"),
        Pair(text: "Muted", background: "Surface"),
        Pair(text: "Background", background: "Ink"),
        Pair(text: "Surface", background: "Ink"),
        Pair(text: "Ink", background: "Soft"),
        // Text buttons and links, such as Notify me.
        Pair(text: "Line1", background: "Background"),
        Pair(text: "Line1", background: "Surface"),
        Pair(text: "OnLine", background: "Line1"),
        Pair(text: "OnLine", background: "Line2"),
        Pair(text: "OnLine", background: "Line3"),
        Pair(text: "OnAction", background: "Action"),
        // The ground under the model railway.
        Pair(text: "Ink", background: "Hero"),
        Pair(text: "Ink", background: "HeroSoft"),
        Pair(text: "HeroMuted", background: "Hero"),
        Pair(text: "HeroMuted", background: "HeroSoft"),
    ]

    @Test("Catalog has every brand color with a light and a dark value", arguments: names)
    func hasLightAndDark(name: String) throws {
        let values = try Self.catalogColor(name)
        #expect(values.keys.sorted() == ["dark", "light"])
    }

    @Test("Brand values match the website's")
    func matchesWebsite() throws {
        let expected: [String: (light: String, dark: String)] = [
            "Background": ("F8F8FD", "100D2B"),
            "Surface": ("FFFFFF", "1A1642"),
            "Rule": ("D6D5E8", "322C66"),
            "Ink": ("17133F", "F2F0FF"),
            "Muted": ("4B4870", "B2ADD9"),
            "Soft": ("ECEBF7", "262057"),
            "Empty": ("BBB9D6", "544D8C"),
            "Grid": ("E0DFF0", "241F52"),
            "Line1": ("2F45D8", "8E9DFF"),
            "Line2": ("B8236F", "F27AB6"),
            "Line3": ("0B7F5A", "4FD3A0"),
            "OnLine": ("FFFFFF", "100D2B"),
            "Action": ("17133F", "FFC629"),
            "OnAction": ("FFFFFF", "17133F"),
            "Hero": ("FFC629", "221A70"),
            "HeroMuted": ("3D3560", "C5C0F0"),
            "HeroSoft": ("FFDC7A", "352B92"),
            "HeroRule": ("A87A00", "6A60C4"),
        ]
        for (name, hex) in expected {
            let values = try Self.catalogColor(name)
            #expect(values["light"] == RGB(hex: hex.light), "\(name) light")
            #expect(values["dark"] == RGB(hex: hex.dark), "\(name) dark")
        }
    }

    @Test(
        "Text pairs meet 4.5:1 contrast",
        arguments: textPairs, Appearance.allCases
    )
    func textContrast(pair: Pair, appearance: Appearance) throws {
        let text = try #require(try Self.catalogColor(pair.text)[appearance.rawValue])
        let background = try #require(try Self.catalogColor(pair.background)[appearance.rawValue])
        let ratio = text.contrast(with: background)
        #expect(ratio >= 4.5, "\(pair.testDescription), \(appearance): \(ratio)")
    }

    /// The railway passes behind the pane in all its colors, so the pane's paint alone has to keep text readable: also
    /// over the darkest and the lightest there is.
    @Test(
        "Text on the pane of glass meets 4.5:1 contrast whatever is behind it",
        arguments: ["Ink", "Muted"], Appearance.allCases)
    func paneContrast(name: String, appearance: Appearance) throws {
        let text = try #require(try Self.catalogColor(name)[appearance.rawValue])
        let paint = try #require(try Self.catalogColor("Background")[appearance.rawValue])
        for behind in [0.0, 1.0] {
            func mix(_ channel: Double) -> Double { channel * GlassPane.tint + behind * (1 - GlassPane.tint) }
            let pane = RGB(red: mix(paint.red), green: mix(paint.green), blue: mix(paint.blue))
            let ratio = text.contrast(with: pane)
            #expect(ratio >= 4.5, "\(name) over \(behind), \(appearance): \(ratio)")
        }
    }

    // MARK: Catalog parsing

    struct RGB: Equatable {
        let red: Double
        let green: Double
        let blue: Double

        init(red: Double, green: Double, blue: Double) {
            self.red = red
            self.green = green
            self.blue = blue
        }

        init?(hex: String) {
            guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return nil }
            red = Double((value >> 16) & 0xFF) / 255
            green = Double((value >> 8) & 0xFF) / 255
            blue = Double(value & 0xFF) / 255
        }

        /// WCAG 2 relative luminance.
        var luminance: Double {
            func linear(_ c: Double) -> Double {
                c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        }

        func contrast(with other: RGB) -> Double {
            let (a, b) = (luminance, other.luminance)
            return (max(a, b) + 0.05) / (min(a, b) + 0.05)
        }
    }

    private struct ColorSet: Decodable {
        struct Entry: Decodable {
            struct Appearance: Decodable {
                let appearance: String
                let value: String
            }
            struct Value: Decodable {
                let components: [String: String]
            }
            let appearances: [Appearance]?
            let color: Value
        }
        let colors: [Entry]
    }

    private static let catalogURL = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .appending(path: "../../Sources/DesignSystem/Resources/Colors.xcassets")
        .standardized

    /// The light and dark values of a colorset, keyed "light" and "dark".
    static func catalogColor(_ name: String) throws -> [String: RGB] {
        let url = catalogURL.appending(path: "\(name).colorset/Contents.json")
        let set = try JSONDecoder().decode(ColorSet.self, from: Data(contentsOf: url))
        var result: [String: RGB] = [:]
        for entry in set.colors {
            let isDark = entry.appearances?.contains { $0.appearance == "luminosity" && $0.value == "dark" } ?? false
            let key = isDark ? "dark" : "light"
            let c = entry.color.components
            func channel(_ name: String) throws -> Double {
                let raw = try #require(c[name])
                if raw.hasPrefix("0x"), let int = UInt8(raw.dropFirst(2), radix: 16) {
                    return Double(int) / 255
                }
                return try #require(Double(raw))
            }
            result[key] = RGB(red: try channel("red"), green: try channel("green"), blue: try channel("blue"))
        }
        return result
    }
}
