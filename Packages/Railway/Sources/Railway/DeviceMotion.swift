#if os(iOS)
    import CoreMotion
    import UIKit
    import simd

    /// The direction of gravity on the screen, for as long as a view asks for it.
    ///
    /// Reads nothing but gravity, keeps none of it and sends it nowhere.
    @MainActor
    final class DeviceMotion {
        /// Apple asks for one motion manager per app; every railway on the screen shares it.
        static let shared = DeviceMotion()

        private struct Listener {
            let view: UIView
            let take: @MainActor (SIMD3<Float>) -> Void
        }

        private let manager = CMMotionManager()
        private var listeners: [Listener] = []

        /// Seconds between readings.
        static let interval: TimeInterval = 1 / 30

        /// Hands `take` gravity as `view` sees it, until ``stop(for:)``: x to the right, y up, z towards the player, in g.
        ///
        /// The system turns it along when the screen rotates. Nothing comes where there is no such sensor, as in the
        /// simulator, or no access to it.
        func start(for view: UIView, take: @escaping @MainActor (SIMD3<Float>) -> Void) {
            stop(for: view)
            guard manager.isDeviceMotionAvailable else { return }
            listeners.append(Listener(view: view, take: take))
            manager.deviceMotionBody = view
            guard !manager.isDeviceMotionActive else { return }
            manager.deviceMotionUpdateInterval = Self.interval
            manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
                guard let gravity = motion?.gravity else { return }
                let reading = SIMD3(Float(gravity.x), Float(gravity.y), Float(gravity.z))
                // The main queue is the main actor.
                MainActor.assumeIsolated { self?.handOut(reading) }
            }
        }

        /// Ends the readings for `view`, and the sensor with the last view.
        func stop(for view: UIView) {
            guard listeners.contains(where: { $0.view === view }) else { return }
            listeners.removeAll { $0.view === view }
            manager.deviceMotionBody = listeners.last?.view
            if listeners.isEmpty { manager.stopDeviceMotionUpdates() }
        }

        private func handOut(_ reading: SIMD3<Float>) {
            for listener in listeners { listener.take(reading) }
        }
    }
#endif
