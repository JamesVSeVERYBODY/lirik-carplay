import SwiftUI
import WidgetKit

/// The lyrics card. CarPlay draws it in the `.small` family, the Lock Screen in `.medium`.
struct LirikCard: View {
    @Environment(\.activityFamily) private var family
    let state: LirikAttributes.ContentState
    var isStale = false

    private var isSmall: Bool { family == .small }

    var body: some View {
        VStack(alignment: .leading, spacing: isSmall ? 2 : 6) {
            Label(isStale ? "Berhenti, buka Lirik Mobil" : state.header,
                  systemImage: state.isPlaying && !isStale ? "music.note" : "pause.fill")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(state.current)
                .font(isSmall ? .headline : .title2.bold())
                .lineLimit(2)
                .minimumScaleFactor(0.65)
                .opacity(isStale ? 0.4 : 1)
            if !state.next.isEmpty {
                Text(state.next)
                    .font(isSmall ? .caption : .subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: isSmall ? .infinity : nil, alignment: .leading)
        .padding(isSmall ? 8 : 14)
        .foregroundStyle(.white)
        // Solid and without cross-fades, so an old line can't linger under the new one.
        .background(Color.black)
        .contentTransition(.identity)
        .transaction { $0.animation = nil }
    }
}
