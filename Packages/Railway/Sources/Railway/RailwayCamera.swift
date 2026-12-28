import CoreGraphics
import simd

/// Where the railway is seen from: high at the side, without perspective, as on the website's phone layout. Pure math,
/// so it is unit tested.
struct RailwayCamera: Sendable, Equatable {
    /// How far the camera is turned from facing the crate's side, in radians.
    static let azimuth: Float = 0.86
    /// How high it looks down from, in radians above the table.
    static let pitch: Float = 0.6
    /// How far from the table's middle it stands. Without perspective this only has to clear the models.
    static let distance: Float = 60

    /// The part of the view that always shows, in world units from what the camera looks at: the crate at the right, the
    /// longest trip at the left.
    private static let frame = (left: Float(-18.4), right: Float(10.2), bottom: Float(-13), top: Float(11.6))

    /// The camera's place and direction.
    let transform: simd_float4x4
    /// How many world units fit in the view's height.
    let visibleHeight: Float

    /// How far a full lean moves the camera around the table and over it, in radians. The website's mouse moves it half as
    /// far; a phone in the hand can take more.
    static let leanReach = SIMD2<Float>(0.18, 0.1)

    /// - Parameters:
    ///   - size: The size of the view the railway fills.
    ///   - lean: How far the camera has moved with the phone, from -1 to 1: x to the left around the table, y up over it.
    init(size: CGSize, lean: SIMD2<Float> = .zero) {
        let turn = Self.azimuth + lean.x * Self.leanReach.x
        let rise = Self.pitch + lean.y * Self.leanReach.y
        // The camera looks along its own -z, at the middle of the table.
        let backward = SIMD3<Float>(-sin(turn) * cos(rise), sin(rise), cos(turn) * cos(rise))
        let right = normalize(cross(.yAxis, backward))
        let up = cross(backward, right)

        let (width, height) = (Float(max(size.width, 1)), Float(max(size.height, 1)))
        let frame = Self.frame
        let scale = min(height / (frame.top - frame.bottom), width / (frame.right - frame.left))
        visibleHeight = height / scale
        // The crate stays at the right and the foreground at the bottom; room left over goes to the tracks and the sky.
        let middleX = frame.right - width / scale / 2
        let middleY = frame.bottom + visibleHeight / 2
        let position = backward * Self.distance + right * middleX + up * middleY
        transform = simd_float4x4(
            SIMD4(right, 0), SIMD4(up, 0), SIMD4(backward, 0), SIMD4(position, 1))
    }
}
