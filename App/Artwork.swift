import UIKit

enum Artwork {
    static func load(_ url: URL) async -> UIImage? {
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        return UIImage(data: data)
    }

    /// The cover's most colorful tone, darkened until white text reads well on it.
    static func tint(of image: UIImage) -> CardTint {
        let side = 8
        guard let cover = image.cgImage, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return .standard }
        context.interpolationQuality = .medium
        context.draw(cover, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { return .standard }

        // An average where vivid pixels count most, so a small bright area beats a gray background.
        var red = 0.0, green = 0.0, blue = 0.0, total = 0.0
        for pixel in 0..<(side * side) {
            let r = Double(bytes[pixel * 4]) / 255
            let g = Double(bytes[pixel * 4 + 1]) / 255
            let b = Double(bytes[pixel * 4 + 2]) / 255
            let weight = max(r, g, b) - min(r, g, b) + 0.03
            red += r * weight; green += g * weight; blue += b * weight
            total += weight
        }
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0
        UIColor(red: red / total, green: green / total, blue: blue / total, alpha: 1)
            .getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: nil)
        let dark = UIColor(hue: hue, saturation: min(saturation * 1.25, 0.8), brightness: min(max(brightness, 0.26), 0.40), alpha: 1)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        dark.getRed(&r, green: &g, blue: &b, alpha: nil)
        return CardTint(red: r, green: g, blue: b)
    }

    /// Cover for the test song.
    static let demo: UIImage = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 300)).image { context in
        let colors = [UIColor(red: 1.0, green: 0.62, blue: 0.25, alpha: 1), UIColor(red: 0.62, green: 0.16, blue: 0.42, alpha: 1)]
        if let gradient = CGGradient(colorsSpace: nil, colors: colors.map(\.cgColor) as CFArray, locations: nil) {
            context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 300, y: 300), options: [])
        }
    }
}
