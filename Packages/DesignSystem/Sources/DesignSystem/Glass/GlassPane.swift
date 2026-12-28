import SwiftUI

extension View {
    /// Puts content on the one pane of Liquid Glass that slides over the model railway.
    ///
    /// Glass is for controls, not content; this pane is the named exception (`docs/ios-standards.md`). It is one pane
    /// behind the whole guess list, never glass per row, and only over the railway. Its strong tint of
    /// ``TrackdownColor/background`` keeps text readable whatever passes behind it.
    ///
    /// The pane runs on below the content, so there is no end to see behind a floating bar or when the list bounces.
    /// Content that reaches a side of the safe area has a pane that reaches the side of the display, so beside a vertical
    /// toolbar the pane slides under it, as it does under a toolbar at the top.
    ///
    /// - Parameter outset: How far the pane sticks out at a side where the content has no padding of its own.
    public func railwayGlassPane(outset: EdgeInsets = EdgeInsets()) -> some View {
        background {
            SwiftUI.Color.clear
                .glassEffect(
                    .regular.tint(TrackdownColor.background.opacity(GlassPane.tint)),
                    in: UnevenRoundedRectangle(
                        topLeadingRadius: GlassPane.cornerRadius, topTrailingRadius: GlassPane.cornerRadius)
                )
                .ignoresSafeArea(.container, edges: .horizontal)
                .padding(.leading, -outset.leading)
                .padding(.trailing, -outset.trailing)
                .padding(.bottom, -GlassPane.overflow)
        }
    }
}

/// The measures of the pane that `railwayGlassPane()` puts content on.
public enum GlassPane {
    /// How much of the pane is paint: as much as the website's.
    static let tint = 0.8
    /// How round the pane's top corners are. Whatever is behind the pane has to run on this far, or it ends in a line
    /// beside the corners.
    public static let cornerRadius: CGFloat = 28
    /// How far the pane runs on below its content: past the bottom of any screen.
    static let overflow: CGFloat = 1000
}

#Preview("Pane over the railway's ground") {
    TrackdownFont.register()
    return ZStack(alignment: .bottom) {
        TrackdownColor.hero.ignoresSafeArea()
        HStack(spacing: 0) {
            ForEach(0..<3) { index in TrackdownColor.lines[index] }
        }
        .frame(height: 300)
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: "Maastricht").font(TrackdownFont.title2).foregroundStyle(TrackdownColor.ink)
            Text(verbatim: "Change at a hidden station").font(TrackdownFont.footnote)
                .foregroundStyle(TrackdownColor.muted)
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 220, alignment: .topLeading)
        .railwayGlassPane()
    }
}
