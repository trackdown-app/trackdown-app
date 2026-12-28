import CoreGraphics
import Foundation
import Metal
import RealityKit

/// Draws a ``RailwayScene`` on request.
///
/// A `RealityView` draws every frame for as long as it is on screen. `RealityRenderer` draws when it is asked to, so a
/// railway at rest costs nothing, as on the website.
@MainActor
final class RailwayRenderer {
    let scene: RailwayScene
    private let renderer: RealityRenderer

    init(scene: RailwayScene) throws {
        self.scene = scene
        renderer = try RealityRenderer()
        renderer.entities.append(scene.root)
        renderer.activeCamera = scene.camera
        renderer.cameraSettings.antialiasing = .multisample4X
        // The website's colors go to the screen as they are.
        renderer.cameraSettings.isToneMappingEnabled = false
    }

    /// The colors `RealityRenderer` writes are Display P3; the layer that shows them has to say so.
    static let colorSpace = CGColorSpace(name: CGColorSpace.displayP3)

    /// Moves the scene on by `interval` seconds and draws it into `texture`, `then` telling Metal it is done.
    func draw(
        into texture: any MTLTexture, after interval: TimeInterval, then done: RealityRenderer.MetalEventAction
    ) throws {
        scene.advance(by: interval)
        renderer.cameraSettings.colorBackground = .color(scene.groundColor)
        renderer.lighting.resource = scene.environment
        renderer.lighting.intensityExponent = scene.environmentExponent
        try renderer.updateAndRender(
            deltaTime: interval, cameraOutput: .init(.singleProjection(colorTexture: texture)),
            actionsAfterRender: [done])
    }
}
