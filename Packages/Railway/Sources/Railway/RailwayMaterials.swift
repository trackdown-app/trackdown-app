import CoreGraphics
import Foundation
import RealityKit
import simd

/// The railway's paints and light as RealityKit takes them, by day or by night.
///
/// The website's materials are matte (Lambert) under a sky light and a sun. RealityKit has neither, so a rough material
/// without shine stands in for the first, and a two-colored picture of the surroundings for the sky light: evenly lit
/// from above by `sky` and from below by `bounce`, that comes to the same light on a matte surface. ``MatteLight`` makes
/// up for what is left of the difference.
@MainActor
final class RailwayMaterials {
    private(set) var palette = RailwayPalette(isDark: false)
    private var paints: [RailwayPaint: any Material] = [:]
    private let day: EnvironmentResource
    private let night: EnvironmentResource
    /// A soft round spot, for a lamp's light on the ground.
    private let spot: TextureResource

    init() async throws {
        day = try await Self.surroundings(RailwayPalette(isDark: false))
        night = try await Self.surroundings(RailwayPalette(isDark: true))
        spot = try await TextureResource(image: Self.spotImage(), options: .init(semantic: .raw))
        setDark(false)
    }

    func setDark(_ isDark: Bool) {
        palette = RailwayPalette(isDark: isDark)
        paints = Dictionary(uniqueKeysWithValues: RailwayPaint.allCases.map { ($0, material(for: $0)) })
    }

    /// Paints `entity` and everything on it.
    func apply(to entity: Entity) {
        if let paints = entity.components[PaintComponent.self]?.paints {
            entity.components[ModelComponent.self]?.materials = paints.compactMap { self.paints[$0] }
        }
        for child in entity.children { apply(to: child) }
    }

    // MARK: Paints

    private func material(for paint: RailwayPaint) -> any Material {
        if paint == .lamp { return lamp }
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: MatteLight.base(for: palette.color(of: paint), in: palette))
        material.roughness = 1.0
        material.metallic = 0.0
        material.specular = 0.0
        let glow = palette.glow(of: paint)
        if glow != .black {
            material.emissiveColor = .init(color: glow.cgColor.platformColor)
            material.emissiveIntensity = 1
        }
        if paint == .glass {
            material.blending = .transparent(opacity: .init(floatLiteral: palette.glassOpacity))
        }
        return material
    }

    private var lamp: any Material {
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        material.color = .init(tint: palette.color(of: .lamp).cgColor.platformColor)
        material.blending = .transparent(opacity: .init(scale: palette.lampOpacity, texture: .init(spot)))
        return material
    }

    /// The table: not drawn itself, only the shadows on it.
    let ground: any Material = OcclusionMaterial(receivesDynamicLighting: true)

    // MARK: Light

    var environment: EnvironmentResource { palette.isDark ? night : day }
    var environmentExponent: Float { log2(palette.skyIntensity * MatteLight.skyScale) }

    var sun: DirectionalLightComponent {
        var sun = DirectionalLightComponent(
            color: palette.sun.cgColor.platformColor, intensity: palette.sunIntensity * MatteLight.sunScale)
        // The table is not drawn, like the real world in AR: it takes the models' shadows, and no light. So the ground
        // keeps exactly the color of the screen around it.
        sun.isRealWorldProxy = true
        return sun
    }

    static let shadow = DirectionalLightComponent.Shadow(
        shadowProjection: .fixed(zNear: 1, zFar: 70, orthographicScale: 24), depthBias: 2)

    /// A picture of the surroundings: `sky` above the horizon, `bounce` below it.
    private static func surroundings(_ palette: RailwayPalette) async throws -> EnvironmentResource {
        let image = try draw(width: 64, height: 32) { context in
            context.setFillColor(palette.bounce.cgColor)
            context.fill(CGRect(x: 0, y: 0, width: 64, height: 16))
            context.setFillColor(palette.sky.cgColor)
            context.fill(CGRect(x: 0, y: 16, width: 64, height: 16))
        }
        return try await EnvironmentResource(equirectangular: image, options: .init(specularCubeDimension: 16))
    }

    /// How much of a lamp's pool shows, as gray: white in the middle, black at the edge.
    private static func spotImage() throws -> CGImage {
        let size = 64
        var pixels = [UInt8](repeating: 255, count: size * size * 4)
        for y in 0..<size {
            for x in 0..<size {
                let middle = Double(size - 1) / 2
                let distance = hypot(Double(x) - middle, Double(y) - middle) / middle
                let light = UInt8((pow(max(0, 1 - distance), 3) * 255).rounded())
                for channel in 0..<3 { pixels[(y * size + x) * 4 + channel] = light }
            }
        }
        return try draw(width: size, height: size) { context in
            context.data?.copyMemory(from: pixels, byteCount: pixels.count)
        }
    }

    private static func draw(width: Int, height: Int, _ body: (CGContext) -> Void) throws -> CGImage {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw RailwayError.cannotDraw }
        body(context)
        guard let image = context.makeImage() else { throw RailwayError.cannotDraw }
        return image
    }
}

/// Makes RealityKit light a matte paint the way three.js does on the website. Pure math, so it is unit tested.
///
/// The numbers were measured by drawing matte squares and the crate with both. RealityKit differs in two ways:
///
/// - A light paint comes out brighter than its color asks for, by ``boost`` times the color itself.
/// - It multiplies light and paint in Display P3 rather than sRGB, so indigo light on the yellow crate turns it pink.
enum MatteLight {
    /// The website's light intensities in RealityKit's units.
    static let sunScale: Float = 700
    static let skyScale: Float = 0.4375
    static let boost: Float = 0.495

    /// The base color that, in this palette's light, comes out as `color` does on the website.
    static func base(for color: RailwayColor, in palette: RailwayPalette) -> PlatformColor {
        let base = linearBase(for: color, in: palette)
        guard let space = CGColorSpace(name: CGColorSpace.linearDisplayP3),
            let converted = CGColor(
                colorSpace: space, components: [CGFloat(base.x), CGFloat(base.y), CGFloat(base.z), 1])
        else { return .black }
        return converted.platformColor
    }

    /// ``base(for:in:)`` in linear Display P3.
    static func linearBase(for color: RailwayColor, in palette: RailwayPalette) -> SIMD3<Float> {
        // What falls on a surface that faces up.
        let light = palette.sky.linear * palette.skyIntensity + palette.sun.linear * palette.sunIntensity
        let wanted = (displayP3 * (color.linear * light)) / (displayP3 * light)
        // The boosted color is base * (1 + boost * base); solve for the base.
        let base = ((1 + 4 * boost * wanted).squareRoot() - 1) / (2 * boost)
        return base.clamped(lowerBound: .zero, upperBound: .one)
    }

    /// From linear sRGB to linear Display P3.
    private static let displayP3 = simd_float3x3(rows: [
        [0.8224620, 0.1775380, 0],
        [0.0331942, 0.9668058, 0],
        [0.0170826, 0.0723974, 0.9105199],
    ])
}

/// Why the railway cannot be drawn. The game goes on without it.
enum RailwayError: Error {
    case cannotDraw
}

#if canImport(UIKit)
    import UIKit
    typealias PlatformColor = UIColor
#else
    import AppKit
    typealias PlatformColor = NSColor
#endif

extension CGColor {
    var platformColor: PlatformColor {
        #if canImport(UIKit)
            UIColor(cgColor: self)
        #else
            NSColor(cgColor: self) ?? .black
        #endif
    }
}

extension RailwayColor {
    var cgColor: CGColor { CGColor(srgbRed: red, green: green, blue: blue, alpha: 1) }

    /// Its red, green and blue as amounts of light.
    var linear: SIMD3<Float> {
        func light(_ channel: Double) -> Float {
            Float(channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4))
        }
        return [light(red), light(green), light(blue)]
    }
}
