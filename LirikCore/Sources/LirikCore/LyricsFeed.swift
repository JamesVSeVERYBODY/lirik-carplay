import Foundation

/// A whole song for the CarPlay widget: every card with the moment it is due.
///
/// iOS turns the cards over by itself, so the widget keeps up with the song while the phone's screen
/// is off. The Live Activity can't: iOS may hold back its updates then.
public struct LyricsFeed: Codable, Equatable, Sendable {
    public struct Card: Codable, Equatable, Sendable {
        public var date: Date
        public var current: String
        public var next: String

        public init(date: Date, current: String, next: String) {
            self.date = date
            self.current = current
            self.next = next
        }
    }

    /// Stands in for a lyric during an intro or a solo.
    public static let instrumental = "♪"

    /// Normally "Title – Artist".
    public var header: String
    public var isPlaying: Bool
    public var red: Double
    public var green: Double
    public var blue: Double
    /// In order of time, and never empty.
    public var cards: [Card]

    /// One card that stays up, such as "looking for lyrics".
    public init(header: String, current: String, next: String, isPlaying: Bool, at date: Date) {
        self.init(header: header, isPlaying: isPlaying, cards: [Card(date: date, current: current, next: next)])
    }

    /// The song's lyrics, `leadMs` early. When it's paused, only the line it stopped at.
    public init(playback: Playback, header: String, lines: [LyricLine], leadMs: Int) {
        func card(_ date: Date, at positionMs: Int) -> Card {
            let line = LyricSync.activeIndex(lines, at: positionMs).map { lines[$0].text } ?? ""
            return Card(date: date, current: line.isEmpty ? Self.instrumental : line,
                        next: LyricSync.nextSungLine(lines, after: positionMs) ?? "")
        }
        guard playback.isPlaying else {
            self.init(header: header, isPlaying: false,
                      cards: [card(playback.sampledAt, at: playback.progressMs + leadMs)])
            return
        }
        // The moment at which the song, shown early, is at zero.
        let start = playback.sampledAt.addingTimeInterval(-Double(playback.progressMs + leadMs) / 1000)
        func moment(_ positionMs: Int) -> Date { start.addingTimeInterval(Double(positionMs) / 1000) }

        var cards = [card(start, at: 0)]
        // Lines that start together are one card, the last of them.
        for (index, line) in lines.enumerated() where line.startMs > 0 {
            if index + 1 < lines.count, lines[index + 1].startMs == line.startMs { continue }
            cards.append(card(moment(line.startMs), at: line.startMs))
        }
        // So that the last line doesn't stay up if the next song takes a while.
        if playback.durationMs > lines.last?.startMs ?? 0 {
            cards.append(Card(date: moment(playback.durationMs + leadMs), current: Self.instrumental, next: ""))
        }
        self.init(header: header, isPlaying: true, cards: cards)
    }

    private init(header: String, isPlaying: Bool, cards: [Card]) {
        self.header = header
        self.isPlaying = isPlaying
        self.cards = cards
        (red, green, blue) = (0, 0, 0)
    }

    /// The background color, taken from the album cover.
    public func tinted(red: Double, green: Double, blue: Double) -> LyricsFeed {
        var copy = self
        (copy.red, copy.green, copy.blue) = (red, green, blue)
        return copy
    }

    /// What to show from `now` on: the card that is due, then the ones after it.
    public func cards(from now: Date) -> [Card] {
        let due = cards.lastIndex { $0.date <= now } ?? 0
        var rest = Array(cards[due...])
        rest[0].date = now
        return rest
    }
}
