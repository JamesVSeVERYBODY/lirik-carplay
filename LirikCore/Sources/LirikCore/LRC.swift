import Foundation

/// One timed lyric line. An empty `text` marks an instrumental gap.
public struct LyricLine: Equatable, Sendable {
    public let startMs: Int
    public let text: String

    public init(startMs: Int, text: String) {
        self.startMs = startMs
        self.text = text
    }
}

/// Parser for the LRC format: `[01:23.45]some words`.
public enum LRC {
    private static let timestamp = try! NSRegularExpression(pattern: #"^\s*\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]"#)
    private static let offsetTag = try! NSRegularExpression(pattern: #"^\s*\[offset:\s*([+-]?\d+)\s*\]"#, options: .caseInsensitive)
    private static let wordTag = try! NSRegularExpression(pattern: #"<\d{1,3}:\d{2}(?:[.:]\d{1,3})?>"#)

    public static func parse(_ raw: String) -> [LyricLine] {
        var offsetMs = 0
        var parsed: [LyricLine] = []

        for rawLine in raw.split(whereSeparator: \.isNewline) {
            var rest = String(rawLine)

            if let tag = firstMatch(offsetTag, in: rest) {
                offsetMs = tag.groups[0].flatMap { Int($0) } ?? 0
                continue
            }

            // One line can carry several timestamps when it is repeated in the song.
            var starts: [Int] = []
            while let stamp = firstMatch(timestamp, in: rest) {
                let minutes = stamp.groups[0].flatMap { Int($0) } ?? 0
                let seconds = stamp.groups[1].flatMap { Int($0) } ?? 0
                starts.append((minutes * 60 + seconds) * 1000 + milliseconds(stamp.groups[2]))
                rest = stamp.remainder
            }
            guard !starts.isEmpty else { continue }

            let range = NSRange(rest.startIndex..., in: rest)
            let text = wordTag.stringByReplacingMatches(in: rest, range: range, withTemplate: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            parsed += starts.map { LyricLine(startMs: $0, text: text) }
        }

        // In LRC a positive offset makes the lyrics appear sooner.
        return parsed
            .map { LyricLine(startMs: max(0, $0.startMs - offsetMs), text: $0.text) }
            .sorted { $0.startMs < $1.startMs }
    }

    /// ".5" is 500 ms, ".45" is 450 ms, ".456" is 456 ms.
    private static func milliseconds(_ fraction: String?) -> Int {
        guard let fraction, !fraction.isEmpty else { return 0 }
        return Int(fraction.padding(toLength: 3, withPad: "0", startingAt: 0)) ?? 0
    }

    private static func firstMatch(_ regex: NSRegularExpression, in text: String) -> (groups: [String?], remainder: String)? {
        guard let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let whole = Range(match.range, in: text) else { return nil }
        let groups: [String?] = (1..<match.numberOfRanges).map { index in
            Range(match.range(at: index), in: text).map { String(text[$0]) }
        }
        return (groups, String(text[whole.upperBound...]))
    }
}
