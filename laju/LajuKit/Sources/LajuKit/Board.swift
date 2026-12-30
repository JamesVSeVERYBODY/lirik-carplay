import Foundation

/// All that a widget draws. The app hands the login over once, and from then on the widgets ask Polar themselves.
public struct Board: Codable, Equatable {
    public struct Brief: Codable, Equatable {
        public var sport: Sport, start: Date
        public init(sport: Sport, start: Date) { self.sport = sport; self.start = start }
    }
    /// The workout that is running now.
    public struct Active: Codable, Equatable {
        public var sport: Sport
        public var since: Date       // The start, moved by the pauses, so a clock from here shows the right time.
        public var paused: Double?   // Seconds on the clock while it stands still.
        public init(sport: Sport, since: Date, paused: Double?) { self.sport = sport; self.since = since; self.paused = paused }
    }
    public var isConnected = false
    public var snapshot: Snapshot?
    public var goals = Goals()
    public var workouts: [Brief] = []
    public var active: Active?
    public init() {}

    /// Today's figures, unless they are from another day.
    public func today(_ now: Date) -> Snapshot.Today? { snapshot?.today?.day == Day.key(now) ? snapshot?.today : nil }
    public func beats(_ now: Date) -> [Snapshot.Beat] { snapshot?.today?.day == Day.key(now) ? snapshot?.beats ?? [] : [] }
    /// "09:12" when the band last synced more than two hours ago.
    public func old(_ now: Date) -> String? {
        guard let last = beats(now).last else { return nil }
        let c = Calendar.current.dateComponents([.hour, .minute], from: now), minute = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        return minute - last.minute > 120 ? String(format: "%02d:%02d", last.minute / 60, last.minute % 60) : nil
    }
    /// Workouts of the last seven days, today included: the phone's own, and what the band recorded besides.
    public func week(_ now: Date) -> [Brief] {
        let from = Calendar.current.startOfDay(for: Day.before(now, days: 6))
        var all = workouts.filter { $0.start >= from }
        for e in snapshot?.exercises ?? [] where e.start >= from && !all.contains(where: { abs($0.start.timeIntervalSince(e.start)) < 1800 }) { all.append(Brief(sport: e.sport, start: e.start)) }
        return all.sorted { $0.start < $1.start }
    }
}

public enum Address {
    public static let scheme = "laju"
    public static func start(_ sport: Sport) -> URL { URL(string: "laju://start/\(sport.rawValue)")! }
    public static let home = URL(string: "laju://today")!
    public static let trends = URL(string: "laju://trends")!
    public static let more = URL(string: "laju://start")!
    public static let live = URL(string: "laju://live")!
}
