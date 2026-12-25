import ActivityKit
import Foundation

/// Data for the Live Activity. Compiled into both the app and the widget extension.
struct LirikAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Small top row, normally "Title – Artist".
        var header: String
        /// The big line.
        var current: String
        /// The dim line below it.
        var next: String
        var isPlaying: Bool

        /// ActivityKit refuses updates over 4 KB, so every text is capped.
        init(header: String, current: String, next: String, isPlaying: Bool) {
            self.header = String(header.prefix(120))
            self.current = String(current.prefix(200))
            self.next = String(next.prefix(200))
            self.isPlaying = isPlaying
        }
    }
}
