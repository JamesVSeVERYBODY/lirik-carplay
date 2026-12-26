import ActivityKit
import SwiftUI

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
        /// Taken from the album cover.
        var tint: CardTint

        /// ActivityKit refuses updates over 4 KB, so every text is capped.
        init(header: String, current: String, next: String, isPlaying: Bool, tint: CardTint = .standard) {
            self.header = String(header.prefix(120))
            self.current = String(current.prefix(200))
            self.next = String(next.prefix(200))
            self.isPlaying = isPlaying
            self.tint = tint
        }

        /// Stands in for a lyric during an intro or a solo.
        static let instrumental = "♪"
        var isInstrumental: Bool { current == Self.instrumental }
    }
}

/// A dark color that white text stays readable on.
struct CardTint: Codable, Hashable {
    var red: Double
    var green: Double
    var blue: Double

    static let standard = CardTint(red: 0.20, green: 0.19, blue: 0.32)

    var color: Color { Color(red: red, green: green, blue: blue) }
    var shade: Color { Color(red: red * 0.4, green: green * 0.4, blue: blue * 0.4) }
    var gradient: LinearGradient {
        LinearGradient(colors: [color, shade], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}
