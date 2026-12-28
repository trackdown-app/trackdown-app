import GameCore
import SwiftUI

/// The game played out on a 3D model railway: each guess's trip as a train on its own track, running into the crate over
/// the mystery station. Once the game is over the crate lifts off.
///
/// A drawing only: hidden from VoiceOver and without gestures, because the guess list says the same in words. Put it on
/// `TrackdownColor.hero`, the ground it is drawn on.
public struct RailwayView: View {
    private let state: RailwayState
    private let onFailure: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How long the crate takes to lift off the station, so a screen can wait for it.
    public static let endingDuration: Duration = .milliseconds(1500)

    /// - Parameters:
    ///   - state: What the railway shows.
    ///   - onFailure: Called when this device cannot draw the railway, so the screen can go on without it.
    public init(state: RailwayState, onFailure: @escaping () -> Void = {}) {
        self.state = state
        self.onFailure = onFailure
    }

    public var body: some View {
        Group {
            #if os(iOS)
                RailwayCanvas(
                    state: state, isDark: colorScheme == .dark, isStill: reduceMotion, onFailure: onFailure)
            #else
                // The macOS build only exists so the package's tests run on the host.
                Color.clear
            #endif
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

#if DEBUG
    #Preview("No guesses") {
        RailwayPreview(guesses: 0, status: .playing)
    }

    #Preview("Four guesses") {
        RailwayPreview(guesses: 4, status: .playing)
    }

    #Preview("Four guesses, night") {
        RailwayPreview(guesses: 4, status: .playing)
            .preferredColorScheme(.dark)
    }

    #Preview("Solved") {
        RailwayPreview(guesses: 4, status: .solved)
    }

    #Preview("Missed, night") {
        RailwayPreview(guesses: 6, status: .lost)
            .preferredColorScheme(.dark)
    }

    private struct RailwayPreview: View {
        let guesses: Int
        let status: Game.Status

        private static let trips: [GuessTrip] = [
            GuessTrip(
                guess: "mt", correct: false,
                steps: [
                    .ride(train: "IC", minutes: 122), .change(station: nil, minutes: 6),
                    .ride(train: "IC", minutes: 17),
                ]),
            GuessTrip(
                guess: "gn", correct: false,
                steps: [
                    .ride(train: "IC", minutes: 45), .change(station: "zl", minutes: 9),
                    .ride(train: "SPR", minutes: 20), .change(station: nil, minutes: 5),
                    .ride(train: "SPR", minutes: 15),
                ]),
            GuessTrip(guess: "asd", correct: false, steps: [.ride(train: "IC", minutes: 27)]),
            GuessTrip(
                guess: "hlm", correct: false,
                steps: [
                    .ride(train: "SPR", minutes: 14), .change(station: nil, minutes: 4),
                    .ride(train: "IC", minutes: 30),
                ]),
            GuessTrip(guess: "zl", correct: false, steps: [.ride(train: "IC", minutes: 58)]),
            GuessTrip(guess: "vs", correct: false, steps: [.ride(train: "IC", minutes: 144)]),
        ]

        var body: some View {
            RailwayView(
                state: RailwayState(
                    puzzle: GameKey(network: .nl, number: 142), guesses: Array(Self.trips.prefix(guesses)),
                    status: status)
            )
            .aspectRatio(1 / 0.84, contentMode: .fit)
            .frame(maxHeight: .infinity)
            .background { Color(cgColor: RailwayPalette(isDark: status == .lost).ground.cgColor) }
        }
    }
#endif
