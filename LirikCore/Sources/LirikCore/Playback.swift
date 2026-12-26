import Foundation

/// What was playing at one moment. Between checks the position runs on the phone's clock.
public struct Playback: Equatable, Sendable {
    public let trackID: String
    public let title: String
    public let artist: String
    public let album: String
    public let durationMs: Int
    public let progressMs: Int
    public let sampledAt: Date
    public let isPlaying: Bool
    public let artworkURL: URL?

    public init(trackID: String, title: String, artist: String, album: String,
                durationMs: Int, progressMs: Int, sampledAt: Date, isPlaying: Bool,
                artworkURL: URL? = nil) {
        self.trackID = trackID
        self.title = title
        self.artist = artist
        self.album = album
        self.durationMs = durationMs
        self.progressMs = progressMs
        self.sampledAt = sampledAt
        self.isPlaying = isPlaying
        self.artworkURL = artworkURL
    }

    public func positionMs(at date: Date) -> Int {
        guard isPlaying else { return progressMs }
        let elapsed = Int(date.timeIntervalSince(sampledAt) * 1000)
        return min(max(0, progressMs + elapsed), durationMs)
    }

    /// True when `newer` tells us something the running clock didn't already predict:
    /// another song, play/pause, or a jump. Small differences are network jitter.
    public func differs(from newer: Playback, at date: Date, toleranceMs: Int = 350) -> Bool {
        trackID != newer.trackID
            || isPlaying != newer.isPlaying
            || abs(positionMs(at: date) - newer.positionMs(at: date)) > toleranceMs
    }
}

/// Which line belongs on screen, and when it changes.
public enum LyricSync {
    public static func activeIndex(_ lines: [LyricLine], at positionMs: Int) -> Int? {
        lines.lastIndex { $0.startMs <= positionMs }
    }

    public static func nextChangeMs(_ lines: [LyricLine], after positionMs: Int) -> Int? {
        lines.first { $0.startMs > positionMs }?.startMs
    }

    public static func nextSungLine(_ lines: [LyricLine], after positionMs: Int) -> String? {
        lines.first { $0.startMs > positionMs && !$0.text.isEmpty }?.text
    }
}

/// iOS limits how often a Live Activity may change, so updates that show nothing new are left out.
public enum CardUpdate {
    /// `oldExpiry` and `newExpiry` are when the card would call itself out of date. A card with the same
    /// text still needs sending when it has to stay valid clearly longer than the last one said.
    public static func isNeeded(contentChanged: Bool, oldExpiry: Date?, newExpiry: Date?) -> Bool {
        if contentChanged { return true }
        switch (oldExpiry, newExpiry) {
        case (nil, nil): return false
        case let (old?, new?): return new.timeIntervalSince(old) > 5
        default: return true
        }
    }
}
