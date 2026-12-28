import DesignSystem
import Notifications
import SwiftUI

#if os(iOS)
    import UIKit
#endif

/// Notification preferences: what to be notified about, or the way to the Settings app while notifications are off
/// for the app. Push onto a navigation stack for the system glass back button.
public struct NotificationsView: View {
    private let settings: NotificationSettings
    private let onClose: (() -> Void)?

    /// - Parameters:
    ///   - settings: The choices to show and change.
    ///   - onClose: Dismisses the sheet the screen is in, from a close button in its navigation bar.
    public init(settings: NotificationSettings, onClose: (() -> Void)? = nil) {
        self.settings = settings
        self.onClose = onClose
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Notifications", bundle: .module, comment: "Title of the notification settings screen.")
                    .font(TrackdownFont.largeTitle)
                    .foregroundStyle(TrackdownColor.ink)
                    .accessibilityAddTraits(.isHeader)
                if settings.permission == .denied {
                    NotificationsOffNotice()
                } else {
                    EmptyView()
                }
                toggles
                    .disabled(settings.permission == .denied)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .readableWidth()
        }
        .trackdownScrollEdges()
        .background { TrackdownColor.background.ignoresSafeArea() }
        .toolbar {
            if let onClose {
                ToolbarItem(placement: .trailingBar) {
                    Button(action: onClose) {
                        TrackdownIcon.close.label
                    }
                }
            }
        }
        .task { await settings.refresh() }
    }

    private var toggles: some View {
        VStack(spacing: 12) {
            NotificationToggle(isOn: settings.isDailyReminderOn) {
                await settings.setDailyReminder(on: $0)
            } title: {
                Text(
                    "Daily reminder", bundle: .module, comment: "Notification setting: a reminder of the daily puzzle.")
            } detail: {
                Text(
                    "When there is a new station to find", bundle: .module,
                    comment: "Under the Daily reminder notification setting.")
            }
            if settings.isDailyReminderOn {
                ReminderTimePicker(settings: settings)
            } else {
                EmptyView()
            }
            topicToggle(.newNetworks) {
                Text("New networks", bundle: .module, comment: "Notification setting: a new rail network to play.")
            } detail: {
                Text(
                    "When another network can be played", bundle: .module,
                    comment: "Under the New networks notification setting.")
            }
            topicToggle(.news) {
                Text("News", bundle: .module, comment: "Notification setting: news about the game.")
            } detail: {
                Text(
                    "Now and then, about the game", bundle: .module, comment: "Under the News notification setting.")
            }
        }
    }

    private func topicToggle(
        _ topic: NotificationTopic, @ViewBuilder title: () -> Text, @ViewBuilder detail: () -> Text
    ) -> some View {
        NotificationToggle(
            isOn: settings.isOn(topic), onChange: { await settings.set(topic, on: $0) }, title: title, detail: detail)
    }
}

/// One setting on its own surface. It only shows on once the change went through, which may take the player's
/// permission first.
private struct NotificationToggle: View {
    let isOn: Bool
    let onChange: (Bool) async -> Void
    let title: Text
    let detail: Text

    init(
        isOn: Bool,
        onChange: @escaping (Bool) async -> Void,
        title: () -> Text,
        detail: () -> Text
    ) {
        self.isOn = isOn
        self.onChange = onChange
        self.title = title()
        self.detail = detail()
    }

    var body: some View {
        Toggle(isOn: Binding(get: { isOn }, set: { isOn in Task { await onChange(isOn) } })) {
            VStack(alignment: .leading, spacing: 4) {
                title
                    .font(TrackdownFont.title3)
                    .foregroundStyle(TrackdownColor.ink)
                detail
                    .font(TrackdownFont.callout)
                    .foregroundStyle(TrackdownColor.muted)
            }
        }
        .toggleStyle(.switch)
        .tint(TrackdownColor.line1)
        .padding(20)
        .background { ConcentricRectangle(corners: .concentric(minimum: .fixed(26))).fill(TrackdownColor.surface) }
    }
}

/// The time of the daily reminder, on its own surface under the setting.
private struct ReminderTimePicker: View {
    private let settings: NotificationSettings
    /// The time on an arbitrary day, for the system's picker.
    @State private var date: Date

    init(settings: NotificationSettings) {
        self.settings = settings
        date = settings.dailyReminderTime.date
    }

    var body: some View {
        DatePicker(selection: $date, displayedComponents: .hourAndMinute) {
            Text("Reminder time", bundle: .module, comment: "Label of the picker for when the daily reminder comes.")
                .font(TrackdownFont.title3)
                .foregroundStyle(TrackdownColor.ink)
        }
        .tint(TrackdownColor.line1)
        .padding(20)
        .background { ConcentricRectangle(corners: .concentric(minimum: .fixed(26))).fill(TrackdownColor.surface) }
        .onChange(of: date) { _, date in
            Task { await settings.setDailyReminderTime(ReminderTime(date)) }
        }
    }
}

extension ReminderTime {
    /// This time on a day without a clock change.
    fileprivate var date: Date {
        let components = DateComponents(year: 2001, month: 1, day: 1, hour: hour, minute: minute)
        return Calendar(identifier: .gregorian).date(from: components) ?? .distantPast
    }

    fileprivate init(_ date: Date) {
        let components = Calendar(identifier: .gregorian).dateComponents([.hour, .minute], from: date)
        self.init(hour: components.hour ?? 0, minute: components.minute ?? 0)
    }
}

/// Why every setting is off, with the way to the app's notification settings.
private struct NotificationsOffNotice: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(
                "Notifications are off", bundle: .module,
                comment: "Heading when the system does not let the app send notifications."
            )
            .font(TrackdownFont.title3)
            .foregroundStyle(TrackdownColor.ink)
            .accessibilityAddTraits(.isHeader)
            Text(
                "Turn them on for Trackdown in the Settings app, then choose what you get.", bundle: .module,
                comment: "Under Notifications are off, in the notification settings."
            )
            .font(TrackdownFont.body)
            .foregroundStyle(TrackdownColor.muted)
            OpenNotificationSettingsButton()
                .buttonStyle(.plain)
                .font(TrackdownFont.calloutEmphasized)
                .foregroundStyle(TrackdownColor.line1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background { ConcentricRectangle(corners: .concentric(minimum: .fixed(26))).fill(TrackdownColor.surface) }
    }
}

/// Opens the app's notifications in the Settings app.
struct OpenNotificationSettingsButton: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button {
            #if os(iOS)
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            #endif
        } label: {
            Text("Open Settings", bundle: .module, comment: "Opens the app's notifications in the Settings app.")
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
    }
}
