import Foundation

/// Reads JSON where any part may be missing, as in Polar's answers.
public struct JSON {
    public let value: Any?
    public init(_ value: Any?) { self.value = value }
    public init?(data: Data) {
        guard let v = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else { return nil }
        value = v
    }
    /// Polar writes some names with a hyphen where the others have an underscore.
    public subscript(key: String) -> JSON {
        guard let d = value as? [String: Any] else { return JSON(nil) }
        return JSON(d[key] ?? d[key.replacingOccurrences(of: "_", with: "-")])
    }
    public var items: [JSON] { (value as? [Any])?.map { JSON($0) } ?? [] }
    public var fields: [String: JSON] { (value as? [String: Any])?.mapValues { JSON($0) } ?? [:] }
    public var number: Double? { (value as? NSNumber)?.doubleValue ?? (value as? String).flatMap { Double($0) } }
    public var int: Int? { number.map { Int($0.rounded()) } }
    public var string: String? { value as? String }
}

public enum Day {
    /// "2026-12-30", by the phone's own clock.
    public static func key(_ date: Date, _ calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    public static func date(_ key: String, _ calendar: Calendar = .current) -> Date? {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }
    public static func before(_ date: Date, days: Int, _ calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: -days, to: date) ?? date
    }
    /// "2026-12-30T17:20:05", with or without a zone. Without one it is the phone's own time.
    public static func moment(_ text: String, _ calendar: Calendar = .current) -> Date? {
        guard text.count >= 19, let day = date(String(text.prefix(10)), calendar) else { return nil }
        let t = text.dropFirst(11).prefix(8).split(separator: ":").compactMap { Int($0) }
        guard t.count == 3 else { return nil }
        return calendar.date(bySettingHour: t[0], minute: t[1], second: min(59, t[2]), of: day)
    }
}

public enum Show {
    public static func number(_ value: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US")
        return f.string(from: NSNumber(value: value)) ?? String(value)
    }
    /// 28:46, or 1:02:05.
    public static func clock(_ seconds: Double) -> String {
        let s = Int(max(0, seconds).rounded(.down))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
    /// 5:42, or dashes when standing still.
    public static func pace(_ secondsPerKm: Double?) -> String {
        guard let p = secondsPerKm, p.isFinite, p > 0, p < 1800 else { return "–:––" }
        let s = Int(p.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }
    public static func hours(_ minutes: Int) -> String { String(format: "%dh %02dm", minutes / 60, minutes % 60) }
    /// 2h 05m, or 45m.
    public static func short(_ minutes: Int) -> String { minutes >= 60 ? hours(minutes) : "\(minutes)m" }
    public static func km(_ km: Double) -> String { String(format: km < 100 ? "%.2f" : "%.1f", km) }
    /// "PT2H44M10.5S" in seconds.
    public static func seconds(iso text: String) -> Double {
        var total = 0.0, digits = ""
        for c in text.drop(while: { $0 != "T" }) {
            if c.isNumber || c == "." { digits.append(c); continue }
            let n = Double(digits) ?? 0
            digits = ""
            if c == "H" { total += n * 3600 } else if c == "M" { total += n * 60 } else if c == "S" { total += n }
        }
        return total
    }
}

public extension FormatStyle where Self == Date.FormatStyle {
    /// The app is in English, whatever the phone speaks.
    static var english: Date.FormatStyle { Date.FormatStyle(locale: Locale(identifier: "en_GB")) }
}
