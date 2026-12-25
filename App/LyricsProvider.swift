import Foundation
import LirikCore

enum LyricsResult: Equatable {
    case synced([LyricLine])
    case instrumental
    case notFound
}

/// Finds synced lyrics on LRCLIB: exact match first, then a search.
actor LyricsProvider {
    private var cache: [String: LyricsResult] = [:]

    /// Throws only on network trouble, so the caller can try again later.
    func lyrics(for track: Playback) async throws -> LyricsResult {
        if let hit = cache[track.trackID] { return hit }
        let result = try await lookUp(track)
        cache[track.trackID] = result
        return result
    }

    private func lookUp(_ track: Playback) async throws -> LyricsResult {
        let exactURL = Lrclib.exactURL(title: track.title, artist: track.artist, album: track.album, durationMs: track.durationMs)
        if let exact: LrclibTrack = try await fetch(exactURL) {
            if let lines = Self.lines(exact) { return .synced(lines) }
            if exact.instrumental == true { return .instrumental }
        }
        let found: [LrclibTrack] = try await fetch(Lrclib.searchURL(title: track.title, artist: track.artist)) ?? []
        if let best = Lrclib.bestMatch(found, durationMs: track.durationMs), let lines = Self.lines(best) {
            return .synced(lines)
        }
        return .notFound
    }

    private static func lines(_ track: LrclibTrack) -> [LyricLine]? {
        let lines = LRC.parse(track.syncedLyrics ?? "")
        return lines.isEmpty ? nil : lines
    }

    /// Nil when LRCLIB doesn't have it (404).
    private func fetch<T: Decodable>(_ url: URL) async throws -> T? {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("LirikMobil/1.0 (personal, non-commercial)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200: return try JSONDecoder().decode(T.self, from: data)
        case 404: return nil
        default: throw URLError(.badServerResponse)
        }
    }
}
