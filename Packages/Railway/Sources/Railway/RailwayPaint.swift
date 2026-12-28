import simd

/// What a part of the railway is painted with. Every model shares these.
enum RailwayPaint: Int, Sendable, Hashable, CaseIterable, Comparable {
    case crate, crateTrim, crateMark
    /// The darkness behind the crate's openings.
    case portal
    case rail, sleeper, gantry
    case line1, line2, line3
    case white, ink
    /// The guess's dot: the page's ink, so white at night, as in the guess list.
    case start
    case window
    /// The station clock's face, lit at night.
    case dial
    case glass, leaf, trunk, roof
    /// A lamp's pool of light on the ground, at night only.
    case lamp

    static func < (lhs: RailwayPaint, rhs: RailwayPaint) -> Bool { lhs.rawValue < rhs.rawValue }

    /// The paint of a ride's train and track bed, as the guess list colors the ride.
    static func line(_ index: Int) -> RailwayPaint {
        [.line1, .line2, .line3][min(max(index, 0), 2)]
    }
}

/// An sRGB color as the design writes it.
struct RailwayColor: Sendable, Hashable {
    var red: Double
    var green: Double
    var blue: Double

    init(_ hex: UInt32) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }

    static let black = RailwayColor(0x000000)
}

/// The railway's colors by day and by night, those of the website's `railway-materials.ts`. Change them together.
struct RailwayPalette: Sendable {
    let isDark: Bool

    func color(of paint: RailwayPaint) -> RailwayColor {
        let (day, night): (UInt32, UInt32) =
            switch paint {
            case .crate: (0x2B2380, 0xFFC629)
            case .crateTrim: (0x4336B8, 0xFFDC7A)
            case .crateMark: (0xFFFFFF, 0x1B1550)
            case .portal: (0x0D0A26, 0x0D0A26)
            case .rail: (0x17133F, 0x8F86D8)
            case .sleeper: (0xC78F0A, 0x372D8F)
            case .gantry: (0x17133F, 0x6A60C4)
            case .line1: (0x2F45D8, 0x5F73FF)
            case .line2: (0xC4267A, 0xF0559F)
            case .line3: (0x0B8A61, 0x2FBF8B)
            case .white: (0xFFFFFF, 0xD9D4FF)
            case .ink: (0x17133F, 0x0F0B33)
            case .start: (0x17133F, 0xF2F0FF)
            case .window: (0x17133F, 0xFFE08A)
            case .dial: (0xFFFFFF, 0xFFE08A)
            case .glass: (0xD8F0FF, 0xFFD566)
            case .leaf: (0x0B7F5A, 0x13564F)
            case .trunk: (0x6B4310, 0x2A1F57)
            case .roof: (0xE8553A, 0x7A3A78)
            case .lamp: (0xFFB84D, 0xFFB84D)
            }
        return RailwayColor(isDark ? night : day)
    }

    /// What a paint gives off by itself. Nothing by day; at night the windows and the clock are lit, and the crate keeps
    /// its yellow, which the blue light would turn brown.
    func glow(of paint: RailwayPaint) -> RailwayColor {
        guard isDark else { return .black }
        return switch paint {
        case .window, .dial: color(of: paint)
        case .crate: RailwayColor(0xB07D00)
        case .crateTrim: RailwayColor(0xB88A20)
        case .glass: RailwayColor(0xA86A10)
        default: .black
        }
    }

    /// How much of the shed's glass and of a lamp's pool shows. RealityKit blends light where the website blends colors,
    /// so these are lower than the website's (0.6 at night and 0.5) to look the same.
    var glassOpacity: Float { isDark ? 0.5 : 0.25 }
    var lampOpacity: Float { isDark ? 0.22 : 0 }

    /// The ground the railway stands on: the design's `hero`.
    var ground: RailwayColor { RailwayColor(isDark ? 0x221A70 : 0xFFC629) }

    /// The light from above and the light that comes back off the table.
    var sky: RailwayColor { RailwayColor(isDark ? 0x8F86FF : 0xFFFFFF) }
    var bounce: RailwayColor { RailwayColor(isDark ? 0x3A2F9A : 0xFFE2A0) }
    var skyIntensity: Float { isDark ? 1.7 : 1.9 }
    var sun: RailwayColor { RailwayColor(isDark ? 0xA9A4FF : 0xFFFFFF) }
    var sunIntensity: Float { isDark ? 1.5 : 2.3 }
}
