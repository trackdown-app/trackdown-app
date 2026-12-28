import Foundation
import simd

/// Turns how the phone is held into how far the camera leans around the railway. Pure math, so it is unit tested.
///
/// The camera moves the way the player's eyes do: turn the right side of the phone away and more of the railway's left
/// shows, as if the table stood behind the glass. What counts is a change of grip, not the grip itself: the way the phone
/// is held becomes the new rest within a few seconds, so the railway is seen from its own place whether the player sits,
/// stands or lies down.
struct Tilt: Sendable, Equatable {
    /// How far the camera leans: x around the table and y over it, both from -1 to 1.
    private(set) var lean: SIMD2<Float> = .zero
    /// Gravity as the phone was held lately.
    private var rest: SIMD3<Float>?

    /// How far the phone turns for most of a full lean: the sine of about 20 degrees.
    static let reach: Float = 0.35
    /// How long a new grip takes to become the rest, in seconds.
    static let settling: Float = 3
    /// Changes smaller than this are a hand that is never quite still. The railway does not draw for them.
    static let stillness: Float = 0.01

    /// Takes a new reading, `interval` seconds after the last one.
    ///
    /// - Parameter gravity: The direction of gravity on the screen: x to the right, y up, z towards the player, in g.
    mutating func update(gravity: SIMD3<Float>, after interval: Float) {
        guard var rest else {
            rest = gravity
            return
        }
        rest += (gravity - rest) * (1 - exp(-max(0, interval) / Self.settling))
        self.rest = rest

        let change = gravity - rest
        // Along the direction gravity takes as the top of the phone comes up. Lying on its side there is no telling, and
        // no lean.
        let upright = SIMD3<Float>(0, rest.z, -rest.y)
        let raised = length(upright) > 0.2 ? dot(change, normalize(upright)) : 0
        let turned = SIMD2(change.x, raised) / Self.reach
        // Straight on at first, then easing off, so there is no edge to bump into.
        let next = SIMD2(tanh(turned.x), tanh(turned.y))
        if distance(next, lean) >= Self.stillness { lean = next }
    }
}
