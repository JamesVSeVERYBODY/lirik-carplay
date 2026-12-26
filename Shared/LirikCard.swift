import SwiftUI

/// The lyrics card. CarPlay uses the small size, the Lock Screen the regular one.
struct LirikCard: View {
    let state: LirikAttributes.ContentState
    var isSmall = false
    var isStale = false
    /// Off in the Dynamic Island, which is always black.
    var showsBackground = true

    var body: some View {
        VStack(alignment: .leading, spacing: isSmall ? 3 : 8) {
            HStack(spacing: 5) {
                if isStale || !state.isPlaying {
                    Image(systemName: "pause.fill")
                }
                Text(isStale ? "Berhenti, buka Lirik Mobil" : state.header)
                    .lineLimit(1)
            }
            .font(isSmall ? .caption2.weight(.medium) : .footnote.weight(.medium))
            .foregroundStyle(.white.opacity(0.7))

            Group {
                if state.isInstrumental {
                    Image(systemName: "music.note")
                        .accessibilityLabel("Instrumental")
                } else {
                    Text(state.current)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                }
            }
            .font(isSmall ? .headline.bold() : .title2.bold())
            .foregroundStyle(.white.opacity(isStale ? 0.4 : 1))

            if !state.next.isEmpty {
                Text(state.next)
                    .font(isSmall ? .caption.weight(.semibold) : .body.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: isSmall ? .infinity : nil, alignment: .leading)
        .padding(.horizontal, isSmall ? 12 : 18)
        .padding(.vertical, isSmall ? 8 : 16)
        // Solid and without cross-fades, so an old line can't linger under the new one.
        .background {
            if showsBackground { Rectangle().fill(state.tint.gradient) }
        }
        .contentTransition(.identity)
        .transaction { $0.animation = nil }
    }
}
