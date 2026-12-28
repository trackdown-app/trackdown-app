import DesignSystem
import GameCore

/// One ride: its stretch of track, from the far end to the end near the crate.
struct RailwayRide: Sendable, Hashable {
    /// The ride's place in the trip, from 0: its train takes the line color the guess list gives it.
    var line: Int
    var from: Float
    var to: Float

    var length: Float { to - from }
}

/// One change: the platform between two rides.
struct RailwayChange: Sendable, Hashable {
    /// Whether the player knows its station. The platform carries a "?" until then.
    var isKnown: Bool
    var from: Float
    var to: Float

    var length: Float { to - from }
}

/// One guess's trip on its own track.
struct RailwayTrip: Sendable, Hashable {
    /// The guessed station: a trip keeps its track and its trains.
    var guess: StationCode
    /// Which track, from 0, the one nearest the viewer.
    var track: Int
    /// Where the guess is: the far end of the trip.
    var start: Float
    var rides: [RailwayRide]
    var changes: [RailwayChange]
}

/// Where everything lies on the model railway. Pure math, so it is unit tested.
///
/// World units and axes are those of the website's `railway-layout.ts`: the crate's front is at x = 0, the tracks run
/// away from it to negative x, y is up and the table is at y = 0.
enum RailwayLayout {
    /// How far from the crate a trip that fills the guess list's track starts.
    static let boardLength: Float = 21
    /// How many tracks run into the crate: one per guess a puzzle allows.
    static let trackCount = 6
    /// The distance between two tracks' centers.
    static let trackSpacing: Float = 1.9
    /// The room left between the crate and the last train's nose.
    static let portalGap: Float = 0.5
    /// The least of a ride that shows: a short train still fits on it.
    static let minimumRide: Float = 1.5
    /// The least of a change: a round platform.
    static let minimumChange: Float = 1.4
    /// A gantry stands at every half hour.
    static let gantryMinutes = 30

    /// A track's place across the railway.
    static func trackZ(_ track: Int) -> Float {
        (Float(trackCount - 1) / 2 - Float(track)) * trackSpacing
    }

    /// How far from the crate the gantries stand, measured from where the trips end, so a trip reads right against them.
    static let gantries: [Float] = stride(
        from: gantryMinutes, to: TripLineGeometry.fullTrackMinutes, by: gantryMinutes
    ).map { minutes in
        portalGap + boardLength * Float(TripLineGeometry.lineFraction(totalMinutes: minutes))
    }

    /// The guesses' trips on their tracks, oldest first.
    ///
    /// A trip is as long as its line in the guess list, on the same fixed scale, so a train and the line below it agree.
    /// A ride or change too short to see takes the least length instead; the guess list is the exact reading. The
    /// correct guess has no trip: its station is the one in the crate.
    static func trips(for guesses: [GuessTrip]) -> [RailwayTrip] {
        // One track per guess the drawing has room for.
        guesses.prefix(trackCount).enumerated().compactMap { track, guess in
            guard !guess.steps.isEmpty else { return nil }
            let total = guess.totalMinutes
            let length = boardLength * Float(TripLineGeometry.lineFraction(totalMinutes: total))
            let perMinute = length / Float(max(total, 1))

            var rides: [RailwayRide] = []
            var changes: [RailwayChange] = []
            // From the crate outwards, so every trip ends at the same place.
            var near = -portalGap
            var line = guess.steps.count { if case .ride = $0 { true } else { false } }
            for step in guess.steps.reversed() {
                let share = Float(step.minutes) * perMinute
                let from: Float
                switch step {
                case .ride:
                    line -= 1
                    from = near - max(minimumRide, share)
                    rides.append(RailwayRide(line: line, from: from, to: near))
                case .change(let station, _):
                    from = near - max(minimumChange, share)
                    changes.append(RailwayChange(isKnown: station != nil, from: from, to: near))
                }
                near = from
            }
            return RailwayTrip(
                guess: guess.guess, track: track, start: near, rides: rides.reversed(), changes: changes.reversed())
        }
    }
}
