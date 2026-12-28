import GameCore
import SwiftUI

/// The game played out on a 3D model railway: each guess's trip as a train on its own track, running into the crate over
/// the mystery station. Once the game is over the crate lifts off.
///
/// A drawing only: hidden from VoiceOver and without gestures, because the guess list says the same in words. Put it on
/// `TrackdownColor.hero`, the ground it is drawn on.
public struct RailwayView: View {
    private let state: RailwayState
    private let margins: RailwayMargins
    private let isCovered: Bool
    private let onFailure: () -> Void
    @State private var isSavingPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    /// How long the crate takes to lift off the station, so a screen can wait for it.
    public static let endingDuration: Duration = .milliseconds(1500)

    /// - Parameters:
    ///   - state: What the railway shows.
    ///   - margins: How far the drawing runs on past the railway, above and below it.
    ///   - isCovered: Whether something else on the screen hides the railway, so it need not follow the phone.
    ///   - onFailure: Called when this device cannot draw the railway, so the screen can go on without it.
    public init(
        state: RailwayState, margins: RailwayMargins = RailwayMargins(), isCovered: Bool = false,
        onFailure: @escaping () -> Void = {}
    ) {
        self.state = state
        self.margins = margins
        self.isCovered = isCovered
        self.onFailure = onFailure
    }

    public var body: some View {
        Group {
            #if os(iOS)
                RailwayCanvas(
                    settings: RailwayCanvasView.Settings(
                        state: state, isDark: colorScheme == .dark, isStill: reduceMotion, followsTilt: followsTilt,
                        margins: margins),
                    onFailure: onFailure)
            #else
                // The macOS build only exists so the package's tests run on the host.
                Color.clear
            #endif
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            for await _ in NotificationCenter.default.notifications(named: .NSProcessInfoPowerStateDidChange) {
                isSavingPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
        }
    }

    /// Whether the railway turns along as the phone is tilted: not for a player who asks for less motion, nor while the
    /// phone saves power, the railway is out of sight or another app is in front.
    private var followsTilt: Bool {
        !reduceMotion && !isSavingPower && !isCovered && scenePhase == .active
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
