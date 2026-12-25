import Foundation

/// One entry as returned by lrclib.net.
public struct LrclibTrack: Decodable, Equatable, Sendable {
    public let duration: Double?
    public let instrumental: Bool?
    public let syncedLyrics: String?

    public init(duration: Double?, instrumental: Bool?, syncedLyrics: String?) {
        self.duration = duration
        self.instrumental = instrumental
        self.syncedLyrics = syncedLyrics
    }
}

public enum Lrclib {
    private static let base = "https://lrclib.net/api"

    public static func exactURL(title: String, artist: String, album: String, durationMs: Int) -> URL {
        url("get", [
            "track_name": title,
            "artist_name": artist,
            "album_name": album,
            "duration": String(Int((Double(durationMs) / 1000).rounded())),
        ])
    }

    public static func searchURL(title: String, artist: String) -> URL {
        url("search", ["track_name": cleanTitle(title), "artist_name": artist])
    }

    /// The synced entry closest in length. A different length usually means a different
    /// version of the song, whose timing would be wrong.
    public static func bestMatch(_ tracks: [LrclibTrack], durationMs: Int, toleranceSeconds: Double = 3) -> LrclibTrack? {
        let wanted = Double(durationMs) / 1000
        func distance(_ track: LrclibTrack) -> Double { abs((track.duration ?? .infinity) - wanted) }
        return tracks
            .filter { !($0.syncedLyrics ?? "").isEmpty && distance($0) <= toleranceSeconds }
            .min { distance($0) < distance($1) }
    }

    /// Drops the extras streaming titles carry: "Song - Remastered 2011", "Song (feat. X)".
    public static func cleanTitle(_ title: String) -> String {
        let patterns = [
            #"\s*[\(\[](?:feat\.?|ft\.?|with|from)\s[^\)\]]*[\)\]]"#,
            #"\s+-\s+(?:\d{4}\s+)?(?:remaster(?:ed)?|single version|album version|radio edit|from\s).*$"#,
        ]
        let cleaned = patterns.reduce(title) { text, pattern in
            text.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
        }.trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? title : cleaned
    }

    private static func url(_ path: String, _ query: [String: String]) -> URL {
        var components = URLComponents(string: "\(base)/\(path)")!
        components.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        // URLComponents leaves "+" as is, and servers read that as a space.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return components.url!
    }
}
