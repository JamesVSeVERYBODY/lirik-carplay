import SwiftUI

/// The lyrics card. CarPlay uses the small size, the Lock Screen the regular one.
struct LirikCard: View {
    let state: LirikAttributes.ContentState
    var isSmall = false
    var isStale = false
    /// Off in the Dynamic Island, which is always black.
    var showsBackground = true

    var body: some View {
        Group {
            if isSmall { small } else { regular }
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

    private var regular: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            line.lineLimit(2).minimumScaleFactor(0.7)
            next
        }
    }

    /// CarPlay has room for about three rows. A long line gets the rows of the title and then of the next line,
    /// instead of being cut off. The first version that fits is shown.
    private var small: some View {
        ViewThatFits(in: .vertical) {
            VStack(alignment: .leading, spacing: 3) {
                header
                wholeLine
                next
            }
            if keepsHeader {
                VStack(alignment: .leading, spacing: 3) {
                    header
                    wholeLine
                }
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    wholeLine
                    next
                }
                wholeLine
            }
            VStack(alignment: .leading, spacing: 3) {
                if keepsHeader { header }
                line.minimumScaleFactor(0.5)
            }
        }
    }

    /// The top row also tells that the lyrics stand still, and why.
    private var keepsHeader: Bool { isStale || !state.isPlaying }

    private var header: some View {
        HStack(spacing: 5) {
            if keepsHeader {
                Image(systemName: "pause.fill")
            }
            Text(isStale ? "Berhenti, buka Lirik Mobil" : state.header)
                .lineLimit(1)
        }
        .font(isSmall ? .caption2.weight(.medium) : .footnote.weight(.medium))
        .foregroundStyle(.white.opacity(0.7))
    }

    /// As many rows as the line needs.
    private var wholeLine: some View {
        line.fixedSize(horizontal: false, vertical: true)
    }

    private var line: some View {
        Group {
            if state.isInstrumental {
                Image(systemName: "music.note")
                    .accessibilityLabel("Instrumental")
            } else {
                Text(state.current)
            }
        }
        .font(isSmall ? .headline.bold() : .title2.bold())
        .foregroundStyle(.white.opacity(isStale ? 0.4 : 1))
    }

    @ViewBuilder private var next: some View {
        if !state.next.isEmpty {
            Text(state.next)
                .font(isSmall ? .caption.weight(.semibold) : .body.weight(.semibold))
                .foregroundStyle(.white.opacity(0.55))
                .lineLimit(1)
        }
    }
}
