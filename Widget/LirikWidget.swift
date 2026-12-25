import ActivityKit
import SwiftUI
import WidgetKit

@main
struct LirikWidgetBundle: WidgetBundle {
    var body: some Widget {
        LirikLiveActivity()
    }
}

struct LirikLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LirikAttributes.self) { context in
            LirikCard(state: context.state, isStale: context.isStale)
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    LirikCard(state: context.state, isStale: context.isStale)
                }
            } compactLeading: {
                Image(systemName: "music.mic")
            } compactTrailing: {
                Text(context.state.current)
                    .font(.caption2)
                    .lineLimit(1)
                    .frame(maxWidth: 90)
            } minimal: {
                Image(systemName: "music.mic")
            }
        }
        // `.small` is the layout CarPlay shows.
        .supplementalActivityFamilies([.small])
    }
}
