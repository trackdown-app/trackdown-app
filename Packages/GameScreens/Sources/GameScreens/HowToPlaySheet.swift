import Analytics
import DesignSystem
import GameCore
import Notifications
import Railway
import SwiftUI

/// Game instructions, an example clue, and the way to the Notifications and Privacy settings.
public struct HowToPlaySheet: View {
    private let settings: AnalyticsSettings
    private let notifications: NotificationSettings
    private let network: Network
    @State private var path: [PlayingDestination] = []
    @Environment(\.dismiss) private var dismiss

    public init(settings: AnalyticsSettings, notifications: NotificationSettings, network: Network) {
        self.settings = settings
        self.notifications = notifications
        self.network = network
    }

    public var body: some View {
        NavigationStack(path: $path) {
            VStack(alignment: .leading, spacing: 0) {
                GlassSheetHeader { TrackdownIcon.howToPlay.title }
                    .padding(.horizontal, 24)
                    .padding(.top, 24)
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        HowToPlayRules()
                        HowToPlayExample(network: network)
                        Button {
                            dismiss()
                        } label: {
                            Text(
                                "Play today's station", bundle: .module,
                                comment: "Dismisses How to play so the player can start the daily puzzle."
                            )
                            .font(TrackdownFont.headline)
                            .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.glassProminent)
                        .buttonBorderShape(.capsule)
                        .controlSize(.large)
                        .tint(TrackdownColor.action)
                        .foregroundStyle(TrackdownColor.onAction)
                        VStack(spacing: 4) {
                            settingsLink(to: .notifications) {
                                Text(
                                    "Notification settings", bundle: .module,
                                    comment: "Opens Notifications from How to play.")
                            }
                            settingsLink(to: .privacy) {
                                Text("Privacy settings", bundle: .module, comment: "Opens Privacy from How to play.")
                            }
                        }
                    }
                    // Inside the scroll view, so the content scrolls to the sheet's edges.
                    .padding(.horizontal, 24)
                    .padding(.top, 20)
                    .padding(.bottom, 24)
                }
                .trackdownScrollEdges()
            }
            #if os(iOS)
                // The sheet's glass is the background.
                .containerBackground(.clear, for: .navigation)
            #endif
            .navigationDestination(for: PlayingDestination.self) { destination in
                switch destination {
                case .privacy: PrivacyView(settings: settings) { dismiss() }
                case .notifications: NotificationsView(settings: notifications) { dismiss() }
                default: EmptyView()
                }
            }
        }
        .onChange(of: path.last) { _, destination in
            switch destination {
            case .privacy: settings.client.capture(.screenViewed(.privacy, network: network))
            case .notifications: settings.client.capture(.screenViewed(.notifications, network: network))
            default:
                settings.client.capture(.screenViewed(.howToPlay, network: network))
                settings.client.capture(.howToPlayOpened(network: network))
            }
        }
    }

    private func settingsLink(to destination: PlayingDestination, title: () -> Text) -> some View {
        NavigationLink(value: destination) {
            title()
                .font(TrackdownFont.calloutEmphasized)
                .foregroundStyle(TrackdownColor.line1)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(.rect)
        }
    }
}

private struct HowToPlayRules: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HowToPlayRule(number: 1) {
                Text("Guess the mystery station.", bundle: .module, comment: "First rule of Trackdown.")
            }
            HowToPlayRule(number: 2) {
                Text(
                    "Each guess shows the fastest train journey from your station to the mystery station.",
                    bundle: .module, comment: "Second rule: guesses produce route clues.")
            }
            HowToPlayRule(number: 3) {
                Text(
                    "Use the travel times and changes to narrow it down. A new station every day!",
                    bundle: .module, comment: "Third rule: use the clues to solve the daily puzzle.")
            }
        }
    }
}

private struct HowToPlayRule<Content: View>: View {
    let number: Int
    @ViewBuilder let content: Content
    @ScaledMetric(relativeTo: .headline) private var badgeSize: CGFloat = 28

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number, format: .number)
                .font(TrackdownFont.headline)
                .foregroundStyle(TrackdownColor.onLine)
                .frame(width: badgeSize, height: badgeSize)
                .background { Circle().fill(TrackdownColor.line1) }
            content
                .font(TrackdownFont.body)
                .foregroundStyle(TrackdownColor.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The example played out on the model railway: the tracks are laid first, then the example's trains run in, as they do
/// after a guess. Not at the text sizes that need the room themselves, nor where it cannot be drawn.
private struct HowToPlayRailway: View {
    let network: Network
    let trip: GuessTrip
    @State private var hasGuessed = false
    @State private var hasNoRailway = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize || hasNoRailway {
            EmptyView()
        } else {
            RailwayView(
                state: RailwayState(
                    puzzle: GameKey(network: network, number: 0), guesses: hasGuessed ? [trip] : [], status: .playing)
            ) {
                hasNoRailway = true
            }
            .aspectRatio(1.3, contentMode: .fit)
            .background { TrackdownColor.hero }
            .clipShape(.rect(cornerRadius: 16))
            .task {
                // Once the tracks are there.
                try? await Task.sleep(for: .seconds(1.5))
                hasGuessed = true
            }
        }
    }
}

private struct HowToPlayExample: View {
    let network: Network

    /// The trip from Maastricht that the text below it explains.
    private static let steps: [TripStep] = [
        .ride(train: "IC", minutes: 122),
        .change(station: nil, minutes: 6),
        .ride(train: "IC", minutes: 17),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("For example", bundle: .module, comment: "Heading above the example train journey clue.")
                .font(TrackdownFont.title3)
                .foregroundStyle(TrackdownColor.ink)
                .accessibilityAddTraits(.isHeader)
            HowToPlayRailway(network: network, trip: GuessTrip(guess: "mt", correct: false, steps: Self.steps))
            TripLine(station: "Maastricht", steps: Self.steps, stationName: { $0.rawValue })
            Text(
                "From Maastricht, ride an Intercity for 2 hours and 2 minutes, change at a hidden station with a 6-minute wait, then ride another Intercity for 17 minutes. The mystery station is at the end of the line.",
                bundle: .module,
                comment: "Explains the Maastricht example clue, including the hidden change and destination."
            )
            .font(TrackdownFont.callout)
            .foregroundStyle(TrackdownColor.muted)
            Text(
                "Guess a change station to reveal its name in earlier clues.", bundle: .module,
                comment: "Explains how guessing a hidden change station updates earlier clues."
            )
            .font(TrackdownFont.callout)
            .foregroundStyle(TrackdownColor.muted)
        }
        .padding(20)
        .background { ConcentricRectangle(corners: .concentric(minimum: .fixed(26))).fill(TrackdownColor.surface) }
        .backgroundStyle(TrackdownColor.surface)
    }
}
