import Foundation

/// Everything the widgets and the app know from Polar.
public struct Snapshot: Codable, Equatable {
    public var fetchedAt: Date
    public var today: Today?
    public var night: Night?
    public var recharge: Recharge?
    public var beats: [Beat] = []
    public var history: [PastDay] = []
    public var load: [LoadDay] = []
    public var exercises: [Exercise] = []

    public init(fetchedAt: Date) { self.fetchedAt = fetchedAt }

    public struct Today: Codable, Equatable {
        public var day: String
        public var steps: Int
        public var calories: Int
        public var active: Int
        /// Steps in each hour of the day. Empty when Polar doesn't tell.
        public var hours: [Int]
        public init(day: String, steps: Int, calories: Int, active: Int, hours: [Int]) {
            self.day = day; self.steps = steps; self.calories = calories; self.active = active; self.hours = hours
        }
    }

    public struct Night: Codable, Equatable {
        public enum Stage: Int, Codable { case awake, rem, light, deep }
        public struct Part: Codable, Equatable {
            public var stage: Stage
            public var from: Int, to: Int  // Minutes since falling asleep.
        }
        public var day: String
        public var start: String, end: String  // "23:48"
        public var asleep: Int
        public var score: Int
        public var parts: [Part]
    }

    public struct Recharge: Codable, Equatable {
        public var day: String
        public var status: Int  // 1 very poor to 6 very good.
        public var hrv: Int
        public var resting: Int
        public var name: String { ["No data", "Very poor", "Poor", "Compromised", "OK", "Good", "Very good"][min(6, max(0, status))] }
    }

    public struct Beat: Codable, Equatable { public var minute: Int, bpm: Int }

    public struct PastDay: Codable, Equatable, Identifiable {
        public var day: String
        public var asleep: Int?
        public var hrv: Int?
        public var resting: Int?
        public var id: String { day }
    }

    public struct LoadDay: Codable, Equatable, Identifiable {
        public var day: String
        public var load: Double
        public var status: String
        public var id: String { day }
    }

    public struct Exercise: Codable, Equatable, Identifiable {
        public var id: String
        public var start: Date
        public var seconds: Double
        public var calories: Int
        public var meters: Double
        public var average: Int
        public var maximum: Int
        public var sport: Sport
    }
}

public enum Sport: String, Codable, CaseIterable, Identifiable {
    case run, ride, gym, walk, hike, treadmill, spin, football, badminton, basketball, tennis, swim, hiit, yoga, other
    /// What the large figure shows.
    public enum Measure { case pace, speed, calories }

    public var id: String { rawValue }
    public var name: String { switch self { case .spin: "Indoor ride"; case .hiit: "HIIT"; default: rawValue.capitalized } }
    public var symbol: String {
        switch self {
        case .run: "figure.run"; case .ride: "bicycle"; case .gym: "dumbbell.fill"; case .walk: "figure.walk"; case .hike: "figure.hiking"
        case .treadmill: "figure.run.treadmill"; case .spin: "figure.indoor.cycle"; case .football: "figure.indoor.soccer"; case .badminton: "figure.badminton"
        case .basketball: "figure.basketball"; case .tennis: "figure.tennis"; case .swim: "figure.pool.swim"; case .hiit: "figure.highintensity.intervaltraining"
        case .yoga: "figure.yoga"; case .other: "figure.mixed.cardio"
        }
    }
    public var usesGPS: Bool { [.run, .ride, .walk, .hike].contains(self) }
    public var measure: Measure { self == .ride ? .speed : usesGPS ? .pace : .calories }

    public init(polar name: String) {
        let n = name.uppercased()
        func has(_ words: String...) -> Bool { words.contains { n.contains($0) } }
        if has("TREADMILL") { self = .treadmill }
        else if has("RUNNING", "JOGGING") { self = .run }
        else if has("INDOOR_CYCLING", "SPINNING") { self = .spin }
        else if has("CYCLING", "BIKING") { self = .ride }
        else if has("WALKING") { self = .walk } else if has("HIKING", "TREKKING") { self = .hike }
        else if has("SOCCER", "FUTSAL", "FOOTBALL") { self = .football } else if has("BASKETBALL") { self = .basketball }
        else if has("BADMINTON") { self = .badminton } else if has("TENNIS") && !has("TABLE") { self = .tennis }
        else if has("SWIMMING") { self = .swim } else if has("HIIT", "HIGH_INTENSITY") { self = .hiit }
        else if has("YOGA", "PILATES", "STRETCHING") { self = .yoga }
        else if has("STRENGTH", "FITNESS", "CORE", "BODYBUILDING", "CROSS_TRAINING") { self = .gym }
        else { self = .other }
    }
}

// MARK: From Polar's answers

public extension Snapshot.Today {
    init?(_ j: JSON, day: String) {
        guard let steps = j["steps"].int else { return nil }
        var hours = [Int](repeating: 0, count: 24), found = false
        for s in j["samples"]["steps"]["samples"].items {
            // "2026-12-30T08:00:00" or "08:00:00".
            guard let n = s["steps"].int, let t = s["timestamp"].string else { continue }
            let clock = t.contains("T") ? String(t.split(separator: "T").last ?? "") : t
            guard let h = Int(clock.prefix(2)), (0..<24).contains(h) else { continue }
            hours[h] += n
            found = found || n > 0
        }
        self.init(day: day, steps: steps, calories: j["calories"].int ?? 0, active: j["active_calories"].int ?? 0, hours: found ? hours : [])
    }
}

public extension Snapshot.Night {
    init?(_ j: JSON) {
        func minutes(_ key: String) -> Int { Int(((j[key].number ?? 0) / 60).rounded()) }
        func clock(_ s: String) -> Int { let p = s.split(separator: ":").compactMap { Int($0) }; return p.count > 1 ? p[0] * 60 + p[1] : 0 }
        guard let from = j["sleep_start_time"].string, let to = j["sleep_end_time"].string, from.count >= 16, to.count >= 16, let day = j["date"].string else { return nil }
        self.day = day
        start = String(from.dropFirst(11).prefix(5))
        end = String(to.dropFirst(11).prefix(5))
        asleep = minutes("rem_sleep") + minutes("light_sleep") + minutes("unrecognized_sleep_stage") + minutes("deep_sleep")
        score = j["sleep_score"].int ?? 0
        let first = clock(start), whole = (clock(end) - first + 1440) % 1440
        // A mark just before the start would otherwise land a day later.
        let marks = j["hypnogram"].fields
            .map { (at: (clock($0.key) - first + 1440) % 1440, stage: $0.value.int ?? 5) }
            .map { (at: $0.at > whole + 60 ? 0 : $0.at, stage: $0.stage) }
            .sorted { $0.at < $1.at }
        var parts: [Part] = []
        for (i, m) in marks.enumerated() {
            let to = min(whole, i + 1 < marks.count ? marks[i + 1].at : whole)
            // 0 awake, 1 REM, 2 and 3 light, 4 deep, 5 not recognized.
            let stage: Stage = m.stage <= 0 ? .awake : m.stage == 1 ? .rem : m.stage == 4 ? .deep : .light
            if to <= m.at { continue }
            if parts.last?.stage == stage { parts[parts.count - 1].to = to } else { parts.append(Part(stage: stage, from: m.at, to: to)) }
        }
        self.parts = parts
    }
}

public extension Snapshot.Recharge {
    init?(_ j: JSON) {
        guard let day = j["date"].string else { return nil }
        self.init(day: day, status: j["nightly_recharge_status"].int ?? 0, hrv: j["heart_rate_variability_avg"].int ?? 0, resting: j["heart_rate_avg"].int ?? 0)
    }
}

public extension Snapshot.Exercise {
    init?(_ j: JSON) {
        guard let id = j["id"].string, let start = j["start_time"].string.flatMap({ Day.moment($0) }) else { return nil }
        // "OTHER" says more in the detailed field.
        let detail = j["detailed_sport_info"].string ?? "", sport = Sport(polar: detail) == .other ? Sport(polar: j["sport"].string ?? "") : Sport(polar: detail)
        self.init(id: id, start: start, seconds: Show.seconds(iso: j["duration"].string ?? ""), calories: j["calories"].int ?? 0, meters: j["distance"].number ?? 0,
                  average: j["heart_rate"]["average"].int ?? 0, maximum: j["heart_rate"]["maximum"].int ?? 0, sport: sport)
    }
}

public extension Snapshot {
    static func beats(_ j: JSON) -> [Beat] {
        j["heart_rate_samples"].items.compactMap { s in
            guard let bpm = s["heart_rate"].int, bpm > 20, let t = s["sample_time"].string else { return nil }
            let p = t.split(separator: ":").compactMap { Int($0) }
            return p.count > 1 ? Beat(minute: p[0] * 60 + p[1], bpm: bpm) : nil
        }.sorted { $0.minute < $1.minute }
    }

    static func history(nights: JSON, recharges: JSON) -> [PastDay] {
        var days: [String: PastDay] = [:]
        for n in nights["nights"].items.compactMap({ Night($0) }) { days[n.day, default: PastDay(day: n.day)].asleep = n.asleep }
        for r in recharges["recharges"].items.compactMap({ Recharge($0) }) {
            if r.hrv > 0 { days[r.day, default: PastDay(day: r.day)].hrv = r.hrv }
            if r.resting > 0 { days[r.day, default: PastDay(day: r.day)].resting = r.resting }
        }
        return days.values.sorted { $0.day < $1.day }
    }

    static func load(_ j: JSON) -> [LoadDay] {
        j.items.compactMap { d in d["date"].string.map { LoadDay(day: $0, load: max(0, d["cardio_load"].number ?? 0), status: d["cardio_load_status"].string ?? "") } }
            .sorted { $0.day < $1.day }
    }
}
