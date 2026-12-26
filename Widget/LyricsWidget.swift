import LirikCore
import SwiftUI
import WidgetKit

/// The widget for the CarPlay screen. It gets the whole song at once, so iOS changes the lines by itself,
/// also while the phone's screen is off.
struct LyricsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LirikWidget", provider: LyricsProvider()) { entry in
            LyricsWidgetView(entry: entry)
        }
        .configurationDisplayName("Lirik")
        .description("Lirik lagu yang lagi diputer, tetap jalan walau layar HP mati.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct LyricsEntry: TimelineEntry {
    var date: Date
    var header: String
    var current: String
    var next: String
    var isPlaying = true
    var tint = CardTint.standard

    static func idle(_ date: Date) -> LyricsEntry {
        LyricsEntry(date: date, header: "Lirik Mobil", current: "Buka app, tap Mulai lirik", next: "", isPlaying: false)
    }
}

struct LyricsProvider: TimelineProvider {
    func placeholder(in context: Context) -> LyricsEntry {
        LyricsEntry(date: .now, header: "Judul lagu – Artis", current: "Liriknya muncul di sini", next: "Ganti sendiri ngikutin lagu")
    }

    func getSnapshot(in context: Context, completion: @escaping (LyricsEntry) -> Void) {
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LyricsEntry>) -> Void) {
        Task {
            let now = Date.now
            guard let feed = await FeedClient.fetch() else {
                return completion(Timeline(entries: [.idle(now)], policy: .after(now.addingTimeInterval(15 * 60))))
            }
            let tint = CardTint(red: feed.red, green: feed.green, blue: feed.blue)
            let entries = feed.cards(from: now).map {
                LyricsEntry(date: $0.date, header: feed.header, current: $0.current, next: $0.next,
                            isPlaying: feed.isPlaying, tint: tint)
            }
            // The app asks for a new timeline whenever something changes. This is only for when it was killed.
            let end = max(entries.last?.date ?? now, now).addingTimeInterval(60)
            completion(Timeline(entries: entries, policy: .after(feed.isPlaying ? end : now.addingTimeInterval(15 * 60))))
        }
    }
}

private struct LyricsWidgetView: View {
    let entry: LyricsEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                if !entry.isPlaying { Image(systemName: "pause.fill") }
                Text(entry.header).lineLimit(1)
            }
            .font(.caption2.weight(.medium))
            .foregroundStyle(.white.opacity(0.7))

            Spacer(minLength: 0)

            Group {
                if entry.current == LyricsFeed.instrumental {
                    Image(systemName: "music.note").accessibilityLabel("Instrumental")
                } else {
                    Text(entry.current)
                        .lineLimit(4)
                        .minimumScaleFactor(0.6)
                }
            }
            .font(.title3.bold())
            .foregroundStyle(.white)

            if !entry.next.isEmpty {
                Text(entry.next)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        // Without cross-fades, so an old line can't linger under the new one.
        .contentTransition(.identity)
        .transaction { $0.animation = nil }
        .containerBackground(for: .widget) { entry.tint.gradient }
    }
}
