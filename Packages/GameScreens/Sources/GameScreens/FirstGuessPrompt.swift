import DesignSystem
import SwiftUI

/// The guess list before the first guess: where to start, and what a guess does. The model railway above it shows the
/// rest: the crate over the mystery station, and the empty tracks into it.
struct FirstGuessPrompt: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(
                "Start from a station you know", bundle: .module,
                comment: "Heading on the board before the first guess, above the guess field."
            )
            .font(TrackdownFont.title2)
            .foregroundStyle(TrackdownColor.ink)
            Text(
                "Each guess draws the fastest train journey from your station to the mystery station.",
                bundle: .module,
                comment: "Under the heading on the board before the first guess."
            )
            .font(TrackdownFont.callout)
            .foregroundStyle(TrackdownColor.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    TrackdownFont.register()
    return FirstGuessPrompt()
        .padding(16)
        .background { TrackdownColor.background.ignoresSafeArea() }
}
