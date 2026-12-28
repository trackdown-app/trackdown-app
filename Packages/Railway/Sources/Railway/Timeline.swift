import Foundation

/// How a movement's progress runs, from 0 to 1. The website's easings (`timeline.ts`).
enum Easing: Sendable, CaseIterable {
    case linear
    /// Like a train pulling away and braking.
    case inOut
    case easeIn
    case easeOut
    /// Overshoots a little and settles, as a part popping into place.
    case back
    /// Falls, bounces once, low, and lies still.
    case drop

    func callAsFunction(_ progress: Float) -> Float {
        switch self {
        case .linear: return progress
        case .inOut: return (1 - cos(.pi * progress)) / 2
        case .easeIn: return pow(progress, 3)
        case .easeOut: return 1 - pow(1 - progress, 3)
        case .back:
            let overshoot: Float = 1.7
            let left = progress - 1
            return 1 + (overshoot + 1) * pow(left, 3) + overshoot * pow(left, 2)
        case .drop:
            let landing: Float = 0.62
            guard progress >= landing else { return pow(progress / landing, 2) }
            let bounce = (progress - landing) / (1 - landing)
            return 1 - 0.07 * 4 * bounce * (1 - bounce)
        }
    }
}

/// The movements playing now. The railway draws only while one is running, so at rest it costs nothing.
///
/// While ``isStill``, a movement goes straight to its end, for a player who asks for less motion.
@MainActor
final class Timeline {
    @MainActor private struct Movement {
        var delay: TimeInterval
        var duration: TimeInterval
        var easing: Easing
        var elapsed: TimeInterval = 0
        var update: @MainActor (Float) -> Void

        func finish() { update(easing(1)) }
    }

    private var running: [Movement] = []

    var isMoving: Bool { !running.isEmpty }

    /// Whether movements jump to their end. Turning it on ends what is moving, too.
    var isStill = false {
        didSet { if isStill { finishAll() } }
    }

    /// Adds a movement of `duration` seconds, starting after `delay`. `update` puts the part where it is at an eased
    /// progress: 0 at once, 1 at the end.
    func add(
        delay: TimeInterval = 0, duration: TimeInterval, easing: Easing = .inOut,
        update: @escaping @MainActor (Float) -> Void
    ) {
        let movement = Movement(delay: delay, duration: duration, easing: easing, update: update)
        guard !isStill else {
            movement.finish()
            return
        }
        update(0)
        running.append(movement)
    }

    /// Moves every part on by `interval` seconds.
    func advance(by interval: TimeInterval) {
        // An update may add a movement of its own.
        let current = running
        running = []
        var unfinished: [Movement] = []
        for var movement in current {
            movement.elapsed += interval
            let progress = min(1, max(0, (movement.elapsed - movement.delay) / movement.duration))
            if progress > 0 { movement.update(movement.easing(Float(progress))) }
            if progress < 1 { unfinished.append(movement) }
        }
        running = unfinished + running
    }

    /// Puts everything that is moving at its end, now.
    func finishAll() {
        let current = running
        running = []
        for movement in current { movement.finish() }
    }
}
