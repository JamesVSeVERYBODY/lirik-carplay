import Foundation

/// What to do today, from the night and the training of the last weeks.
public struct Advice: Equatable {
    public enum Verdict: String { case push, easy, rest, unknown }
    public var verdict: Verdict
    public var reason: String

    public var title: String {
        switch verdict { case .push: "Good day to\u{a0}push"; case .easy: "Take it\u{a0}easy"; case .rest: "Rest\u{a0}today"; case .unknown: "No recovery\u{a0}yet" }
    }
    /// What to try, for people who don't have a plan.
    public struct Plan: Equatable { public var name: String, about: String, kind: RunKind }
    public var plan: Plan? {
        switch verdict {
        case .push: return Plan(name: "Intervals, 5 × 3 min", about: "Zone 4, with 2 min easy between", kind: .intervals)
        case .easy: return Plan(name: "Easy run, 30 min", about: "Zone 2, you can still talk", kind: .easy)
        case .rest, .unknown: return nil
        }
    }

    public init(_ s: Snapshot?, now: Date = .now) {
        guard let s, let r = s.recharge, r.status > 0, r.day == Day.key(now) else {
            verdict = .unknown
            reason = "Wear the band tonight and sync it in the morning."
            return
        }
        let hrv = Usual(s.history.dropLast().compactMap { $0.hrv }), asleep = s.night?.day == r.day ? s.night?.asleep : nil
        let overdone = ["OVERREACHING", "LOAD_STATUS_OVERREACHING"].contains(s.load.last?.status ?? "")
        var level = r.status >= 5 ? 2 : r.status >= 3 ? 1 : 0
        if let a = asleep, a < 330 { level -= 1 }
        if overdone { level = min(level, 1) }
        verdict = level >= 2 ? .push : level == 1 ? .easy : .rest

        var parts: [String] = []
        if let h = hrv, r.hrv > 0 { parts.append(r.hrv > h.high ? "your HRV is above your usual" : r.hrv < h.low ? "your HRV is below your usual" : "your HRV is as usual") }
        else { parts.append("your recovery is \(r.name.lowercased())") }
        if let a = asleep { parts.append(a >= 400 ? "you slept well" : a >= 330 ? "you slept \(Show.hours(a))" : "you only slept \(Show.hours(a))") }
        if overdone { parts.append("you trained more than you're used to") }
        let text = parts.count > 1 ? parts.dropLast().joined(separator: ", ") + ", and " + parts.last! : parts[0]
        reason = text.prefix(1).uppercased() + text.dropFirst() + "."
    }

    /// Where most days fall.
    public struct Usual: Equatable {
        public var low: Int, high: Int
        public init?(_ values: [Int]) {
            guard values.count >= 7 else { return nil }
            let v = values.sorted()
            low = v[Int(Double(v.count - 1) * 0.2)]
            high = v[Int((Double(v.count - 1) * 0.8).rounded(.up))]
        }
    }
}

public enum RunKind: String, Codable, CaseIterable, Identifiable {
    case intervals, easy, steady, free
    public var id: String { rawValue }
    public var name: String { switch self { case .intervals: "Intervals"; case .easy: "Easy"; case .steady: "Steady"; case .free: "Just go" } }
    public var about: String { switch self { case .intervals: "3 min hard, 2 easy"; case .easy: "Zone 2"; case .steady: "Zone 3"; case .free: "No target" } }
    /// The zone to be in after so many seconds.
    public func zone(_ seconds: Double) -> Int? {
        switch self {
        case .easy: return 2
        case .steady: return 3
        case .free: return nil
        case .intervals:
            if seconds < 480 { return 2 }  // Warm up.
            let t = seconds - 480
            return t < 1500 ? (t.truncatingRemainder(dividingBy: 300) < 180 ? 4 : 2) : 2
        }
    }
}
