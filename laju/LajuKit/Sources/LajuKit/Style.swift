import CoreText
import SwiftUI

public extension Color {
    init(hex: UInt32, _ alpha: Double = 1) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, opacity: alpha)
    }
    static let ground = Color(hex: 0x2f1116)
    static let raised = Color(hex: 0x431b22)
    static let cream = Color(hex: 0xfff6f1)
    static let rose = Color(hex: 0xe6bcb8)
    static let coral = Color(hex: 0xff8570)
    static let peach = Color(hex: 0xffc7a1)
    static let night = Color(hex: 0x1f080c)
    static let amber = Color(hex: 0xffc24d)
    static let lagoon = Color(hex: 0x6fbccb)
    static let warning = Color(hex: 0xffa08c)
}

public enum Zone {
    public static let colors: [Color] = [Color(hex: 0xb9c8d2), .lagoon, .amber, Color(hex: 0xff7d4d), Color(hex: 0xe02a45)]
    public static func color(_ zone: Int?) -> Color { zone.map { colors[max(1, min(5, $0)) - 1] } ?? .peach }
    public static func ink(_ zone: Int?) -> Color { zone == 5 ? .white : .night }
}

public enum Typeface {
    static let names = ["SofiaSans-SemiBold", "SofiaSans-Bold", "SofiaSans-ExtraBold", "SofiaSansExtraCondensed-ExtraBold"]
    private static let registered: Void = {
        for name in names { if let url = Bundle.module.url(forResource: name, withExtension: "ttf") { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) } }
    }()
    /// Call before the first text is drawn.
    public static func load() { _ = registered }
}

public extension Font {
    enum Heft { case semibold, bold, heavy }
    static func sofia(_ size: CGFloat, _ heft: Heft = .semibold) -> Font {
        Typeface.load()
        return .custom(heft == .semibold ? "SofiaSans-SemiBold" : heft == .bold ? "SofiaSans-Bold" : "SofiaSans-ExtraBold", fixedSize: size).monospacedDigit()
    }
    static func big(_ size: CGFloat) -> Font {
        Typeface.load()
        return .custom("SofiaSansExtraCondensed-ExtraBold", fixedSize: size).monospacedDigit()
    }
}

/// Large condensed figures, with the empty room over and under them taken away.
public struct Figure: View {
    let text: String, size: CGFloat
    public init(_ text: String, _ size: CGFloat) { self.text = text; self.size = size }
    public var body: some View {
        Text(text)
            .font(.big(size))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .fixedSize(horizontal: false, vertical: true)  // Else a rounded height can cut the text off.
            .padding(.top, -size * 0.23)
            .padding(.bottom, -size * 0.28)
            .padding(.leading, size > 80 ? -size * 0.05 : 0)  // The empty room before the first digit.
    }
}

/// A headline in the same letters, a line for each line of the text. Where it doesn't fit, all lines get smaller together.
public struct Headline: View {
    let text: String, size: CGFloat
    public init(_ text: String, _ size: CGFloat) { self.text = text; self.size = size }
    public var body: some View {
        ViewThatFits(in: .horizontal) { lines(size); lines(size * 0.86); lines(size * 0.72); lines(size * 0.58) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text.replacingOccurrences(of: "\n", with: " "))
    }
    private func lines(_ size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: -size * 0.32) {
            ForEach(Array(text.split(separator: "\n").enumerated()), id: \.offset) { Text($0.element).font(.big(size)).lineLimit(1).fixedSize() }
        }
        .padding(.top, -size * 0.23)
        .padding(.bottom, -size * 0.1)
    }
}

/// A link. The checks draw pictures, and a link can't be drawn there.
public struct Door<Label: View>: View {
    let url: URL, label: Label
    public init(_ url: URL, @ViewBuilder label: () -> Label) { self.url = url; self.label = label() }
    public var body: some View { if Previews.isDrawing { label } else { Link(destination: url) { label } } }
}

public struct Caption: View {
    let text: String, size: CGFloat
    public init(_ text: String, _ size: CGFloat = 16) { self.text = text; self.size = size }
    public var body: some View { Text(text).font(.sofia(size, .bold)).lineLimit(1).minimumScaleFactor(0.8) }
}
