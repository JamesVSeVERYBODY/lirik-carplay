import ActivityKit
import SwiftUI
import WidgetKit

@main
struct LirikWidgetBundle: WidgetBundle {
    var body: some Widget {
        LirikLiveActivity()
        LyricsWidget()
    }
}

struct LirikLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LirikAttributes.self) { context in
            FamilyCard(state: context.state, isStale: context.isStale)
                .activityBackgroundTint(context.state.tint.shade)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    LirikCard(state: context.state, isStale: context.isStale, showsBackground: false)
                }
            } compactLeading: {
                Image(systemName: "quote.bubble.fill")
                    .foregroundStyle(.white)
            } compactTrailing: {
                if context.state.isInstrumental || context.isStale {
                    Image(systemName: context.state.isPlaying && !context.isStale ? "music.note" : "pause.fill")
                        .foregroundStyle(.white)
                } else {
                    Text(context.state.current)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .frame(width: 84, alignment: .leading)
                }
            } minimal: {
                Image(systemName: "quote.bubble.fill")
                    .foregroundStyle(.white)
            }
        }
        // `.small` is the layout CarPlay shows.
        .supplementalActivityFamilies([.small])
    }
}

private struct FamilyCard: View {
    @Environment(\.activityFamily) private var family
    let state: LirikAttributes.ContentState
    let isStale: Bool

    var body: some View {
        LirikCard(state: state, isSmall: family == .small, isStale: isStale)
    }
}
