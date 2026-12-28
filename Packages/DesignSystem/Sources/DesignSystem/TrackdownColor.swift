import SwiftUI

/// Brand colors, shared with trackdown.nl: signal yellow by day and indigo by night, with quiet ground around the trips.
///
/// Each color has a light and a dark value in `Colors.xcassets` and follows the system appearance. The values are those
/// of the website's `docs/design-system.md`; change them together. Text pairs (``ink`` and ``muted`` on ``background``
/// or ``surface``, ``ink`` and ``heroMuted`` on ``hero``, ``onAction`` on ``action``, ``onLine`` on the line colors)
/// meet 4.5:1 contrast in both themes; `DesignSystemTests` checks this.
public enum TrackdownColor {
    /// The screen background.
    public static let background = Color("Background", bundle: .module)
    /// Cards, list groups, input fields and the mystery-station bar.
    public static let surface = Color("Surface", bundle: .module)
    /// Primary text and guess dots.
    public static let ink = Color("Ink", bundle: .module)
    /// Secondary text.
    public static let muted = Color("Muted", bundle: .module)
    /// Badges that are not inked, such as a network that is not the chosen one. Takes ``ink`` text.
    public static let soft = Color("Soft", bundle: .module)
    /// Hairlines between rows and sections.
    public static let rule = Color("Rule", bundle: .module)
    /// Guesses not used yet in the progress track. Not for text.
    public static let empty = Color("Empty", bundle: .module)
    /// Time grid lines behind the trips. Not for text.
    public static let grid = Color("Grid", bundle: .module)

    /// The tint of a screen's main button: ink by day, signal yellow by night. Its label is ``onAction``.
    public static let action = Color("Action", bundle: .module)
    /// The label of a main button, on ``action``.
    public static let onAction = Color("OnAction", bundle: .module)

    /// The ground under the model railway: signal yellow by day, indigo by night. Takes ``ink`` and ``heroMuted`` text.
    public static let hero = Color("Hero", bundle: .module)
    /// Secondary text on ``hero``.
    public static let heroMuted = Color("HeroMuted", bundle: .module)
    /// A tint a little off ``hero``, for something that stands out on it.
    public static let heroSoft = Color("HeroSoft", bundle: .module)
    /// Hairlines and guesses not used yet, on ``hero``. Not for text.
    public static let heroRule = Color("HeroRule", bundle: .module)

    /// The first train of a trip.
    public static let line1 = Color("Line1", bundle: .module)
    /// The train after the first change.
    public static let line2 = Color("Line2", bundle: .module)
    /// The train after the second change.
    public static let line3 = Color("Line3", bundle: .module)
    /// Labels drawn inside a line.
    public static let onLine = Color("OnLine", bundle: .module)

    /// The line colors in trip order: first train, after one change, after two changes.
    public static let lines: [Color] = [line1, line2, line3]
}
