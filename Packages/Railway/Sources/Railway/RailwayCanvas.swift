#if os(iOS)
    import Metal
    import QuartzCore
    import RealityKit
    import SwiftUI
    import UIKit

    /// Puts the railway on the screen.
    struct RailwayCanvas: UIViewRepresentable {
        let settings: RailwayCanvasView.Settings
        let onFailure: () -> Void

        func makeUIView(context: Context) -> RailwayCanvasView { RailwayCanvasView() }

        func updateUIView(_ view: RailwayCanvasView, context: Context) {
            view.onFailure = onFailure
            view.settings = settings
        }

        static func dismantleUIView(_ view: RailwayCanvasView, coordinator: ()) { view.stop() }
    }

    /// Draws a ``RailwayRenderer`` into a Metal layer: a frame when something changed, frame after frame while something
    /// moves, and none at rest.
    final class RailwayCanvasView: UIView {
        /// Everything the screen decides about the railway.
        struct Settings: Equatable {
            var state: RailwayState
            var isDark: Bool
            /// Whether movements jump to their end.
            var isStill: Bool
            /// Whether the camera leans along as the phone is tilted.
            var followsTilt: Bool
            var margins: RailwayMargins
        }

        var settings: Settings? {
            didSet { if settings != oldValue { apply(previous: oldValue) } }
        }
        var onFailure: () -> Void = {}

        override class var layerClass: AnyClass { CAMetalLayer.self }
        private var metalLayer: CAMetalLayer? { layer as? CAMetalLayer }

        private var renderer: RailwayRenderer?
        private var presenter: Presenter?
        private var loading: Task<Void, Never>?
        private var tilt = Tilt()
        private var frames: FrameClock?
        /// When the last frame was drawn, or `nil` after a rest.
        private var drawnAt: TimeInterval?

        /// Sharp enough for a drawing with smoothed edges; a third pixel in each direction would more than double the
        /// work.
        private static let sharpest: CGFloat = 2

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            // While the keyboard makes the view larger or smaller, the drawing keeps its shape: it holds on to the corner
            // the camera frames the railway from, and the screen's ground fills the rest.
            contentMode = .bottomRight
            clipsToBounds = true
            // Until the first frame the screen's own ground shows.
            layer.isHidden = true
            loading = Task { [weak self] in await self?.load() }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("RailwayCanvasView is made in code") }

        /// Ends the drawing for good.
        func stop() {
            loading?.cancel()
            DeviceMotion.shared.stop(for: self)
            frames?.stop()
            frames = nil
            renderer = nil
        }

        private func load() async {
            do {
                guard let device = MTLCreateSystemDefaultDevice(), let metalLayer else { throw RailwayError.cannotDraw }
                let presenter = try Presenter(device: device)
                metalLayer.device = device
                metalLayer.pixelFormat = .bgra8Unorm_srgb
                metalLayer.colorspace = RailwayRenderer.colorSpace
                metalLayer.isOpaque = true

                let renderer = try RailwayRenderer(scene: await RailwayScene())
                guard !Task.isCancelled else { return }
                self.presenter = presenter
                self.renderer = renderer

                frames = FrameClock { [weak self] time in self?.step(at: time) }

                resize()
                apply(previous: nil)
            } catch {
                guard !Task.isCancelled else { return }
                onFailure()
            }
        }

        private func apply(previous: Settings?) {
            guard let scene = renderer?.scene, let settings else { return }
            if settings.isStill != previous?.isStill { scene.setStill(settings.isStill) }
            if settings.isDark != previous?.isDark { scene.setDark(settings.isDark) }
            if settings.margins != previous?.margins { resize() }
            if settings.followsTilt != previous?.followsTilt { followTilt(settings.followsTilt) }
            scene.setState(settings.state)
            wake()
        }

        // MARK: Tilt

        private func followTilt(_ follows: Bool) {
            // Back to straight on; from there the next reading is the new rest.
            tilt = Tilt()
            renderer?.scene.setLean(tilt.lean)
            guard follows else {
                DeviceMotion.shared.stop(for: self)
                return
            }
            DeviceMotion.shared.start(for: self) { [weak self] gravity in
                guard let self else { return }
                tilt.update(gravity: gravity, after: Float(DeviceMotion.interval))
                renderer?.scene.setLean(tilt.lean)
                wake()
            }
        }

        // MARK: Drawing

        override func layoutSubviews() {
            super.layoutSubviews()
            resize()
        }

        private func resize() {
            guard let metalLayer, let scene = renderer?.scene, !bounds.isEmpty else { return }
            let scale = min(Self.sharpest, max(1, traitCollection.displayScale))
            let size = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
            metalLayer.contentsScale = scale
            if metalLayer.drawableSize != size { metalLayer.drawableSize = size }
            scene.setSize(bounds.size, margins: settings?.margins ?? RailwayMargins())
            wake()
        }

        /// Draws again if there is something new to see.
        private func wake() {
            frames?.isRunning = renderer?.scene.needsFrame == true
        }

        private func step(at time: TimeInterval) {
            guard let renderer, let presenter, let metalLayer, !bounds.isEmpty,
                let drawable = metalLayer.nextDrawable()
            else { return }
            // The first frame after a rest moves on by a normal frame, or a movement would start a frame late.
            let interval = drawnAt.map { max(0, time - $0) } ?? 1 / 60
            do {
                try renderer.draw(into: drawable.texture, after: interval, then: presenter.nextAction())
                presenter.present(drawable)
                layer.isHidden = false
            } catch {
                stop()
                onFailure()
                return
            }
            drawnAt = renderer.scene.needsFrame ? time : nil
            wake()
        }
    }

    /// Calls back for every frame while it runs. The display link holds on to this clock rather than to the view, so the
    /// view can go away while frames are still coming.
    @MainActor
    private final class FrameClock: NSObject {
        private let onFrame: (TimeInterval) -> Void
        private var link: CADisplayLink?

        init(onFrame: @escaping (TimeInterval) -> Void) {
            self.onFrame = onFrame
            super.init()
            let link = CADisplayLink(target: self, selector: #selector(frame))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            link.isPaused = true
            // The common modes keep the railway moving while a finger scrolls the guesses.
            link.add(to: .main, forMode: .common)
            self.link = link
        }

        var isRunning: Bool {
            get { link?.isPaused == false }
            set { link?.isPaused = !newValue }
        }

        /// Ends the frames for good; without this the display link keeps the clock alive.
        func stop() {
            link?.invalidate()
            link = nil
        }

        @objc private func frame(_ link: CADisplayLink) { onFrame(link.targetTimestamp) }
    }

    /// Shows a drawable once RealityKit has finished drawing in it.
    @MainActor
    private final class Presenter {
        private let queue: any MTLCommandQueue
        private let event: any MTLEvent
        private var frame: UInt64 = 0

        init(device: any MTLDevice) throws {
            guard let queue = device.makeCommandQueue(), let event = device.makeEvent() else {
                throw RailwayError.cannotDraw
            }
            self.queue = queue
            self.event = event
        }

        /// What the renderer has to signal when the next frame is done.
        func nextAction() -> RealityRenderer.MetalEventAction {
            frame += 1
            return .signal(event, value: frame)
        }

        func present(_ drawable: any CAMetalDrawable) {
            guard let buffer = queue.makeCommandBuffer() else { return }
            buffer.encodeWaitForEvent(event, value: frame)
            buffer.present(drawable)
            buffer.commit()
        }
    }
#endif
