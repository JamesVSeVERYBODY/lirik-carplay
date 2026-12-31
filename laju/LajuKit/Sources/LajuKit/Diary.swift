import Foundation

/// Everything Polar told, day by day. Polar only looks back about four weeks, the phone keeps it for good.
public struct Diary: Codable, Equatable {
    public var days: [String: DiaryDay] = [:]
    public var exercises: [Workout] = []
    public var body: Body?
    public var fetchedAt: Date?
    /// What came for each part, to see at a glance what is missing.
    public var parts: [Part] = []
    public var hasOldDays = false
    /// Days whose heart rate was asked for, so that empty ones aren't asked again and again.
    public var asked: Set<String> = []
    public init() {}

    public struct Part: Codable, Equatable, Identifiable {
        public var name: String, text: String
        public var id: String { name }
        public init(name: String, text: String) { self.name = name; self.text = text }
    }
    public struct Body: Codable, Equatable {
        public var vo2: Int?, resting: Int?, maximum: Int?, aerobic: Int?, anaerobic: Int?
        public var height: Double?, weight: Double?
    }

    /// The last days, oldest first, with a blank where nothing is known.
    public func last(_ count: Int, until now: Date) -> [DiaryDay] {
        (0..<count).reversed().map { let key = Day.key(Day.before(now, days: $0)); return days[key] ?? DiaryDay(day: key) }
    }
    /// The bedtime that comes next, or the last one known.
    public func bedtime(_ now: Date) -> DiaryDay.Bed? {
        days[Day.key(now)]?.bed ?? days.values.filter { $0.bed != nil && $0.day > Day.key(Day.before(now, days: 4)) }.max { $0.day < $1.day }?.bed
    }
    public func load(_ now: Date) -> DiaryDay.Load? { days.values.filter { $0.load != nil && $0.day > Day.key(Day.before(now, days: 3)) }.max { $0.day < $1.day }?.load }
}

public struct DiaryDay: Codable, Equatable, Identifiable {
    public var day: String
    public var steps: Int?, calories: Int?, active: Int?
    public var activeMinutes: Int?, meters: Double?
    /// Percent of the goal that Polar set for the day.
    public var goal: Double?
    public var hours: [Int]?
    /// Minutes sitting, in light, medium and hard movement.
    public var zones: [Int]?
    /// "14:05", when Polar noticed a long time of sitting still.
    public var stamps: [String]?
    /// The heart rate, one for each five minutes of the day. 0 where there is none.
    public var pulse: [Int]?
    public var sleep: Sleep?
    public var recharge: Recharge?
    public var load: Load?
    public var energy: Energy?
    public var bed: Bed?
    public var skin: Double?
    public var oxygen: Int?
    public var id: String { day }
    public init(day: String) { self.day = day }

    public struct Sleep: Codable, Equatable {
        public var night: Snapshot.Night
        public var light = 0, deep = 0, rem = 0, awake = 0  // Minutes.
        public var goal: Int?, cycles: Int?, continuity: Double?, rating: Int?, charge: Int?
        /// 0 to 100: long enough, unbroken, and enough deep and REM sleep.
        public var amount: Double?, solid: Double?, regeneration: Double?
        public var pulse: [Int]?
    }
    public struct Recharge: Codable, Equatable {
        public var status: Int, hrv: Int, resting: Int
        public var breathing: Double?, ans: Double?, ansStatus: Int?
        public var hrvLine: [Double]?, breathLine: [Double]?
        public var name: String { Snapshot.Recharge(day: "", status: status, hrv: 0, resting: 0).name }
        public var ansName: String { ["", "Much below usual", "Below usual", "Usual", "Above usual", "Much above usual"][min(5, max(0, ansStatus ?? 0))] }
    }
    public struct Load: Codable, Equatable {
        public var load: Double, status: String
        public var strain: Double?, tolerance: Double?, ratio: Double?
        public var name: String {
            switch status {
            case "DETRAINING": "Losing shape"; case "MAINTAINING": "Keeping up"; case "PRODUCTIVE", "PRODUCTIVE_DROPPED_FROM_OVERREACHING": "Getting fitter"
            case "PRODUCTIVE_ALMOST_OVERREACHING": "Close to too much"; case "OVERREACHING": "Too much"; case "RECOVERY_AFTER_OVERREACHING": "Recovering"
            default: "Still learning"
            }
        }
        public var about: String {
            switch status {
            case "DETRAINING": "You train less than your body is used to."
            case "MAINTAINING": "Enough to hold on to what you have. A little more would build on it."
            case "PRODUCTIVE", "PRODUCTIVE_DROPPED_FROM_OVERREACHING": "You train a bit more than you're used to, and that is what makes you fitter."
            case "PRODUCTIVE_ALMOST_OVERREACHING": "Good work, but keep the next days easy."
            case "OVERREACHING": "Much more than you're used to. Rest before the next hard one."
            case "RECOVERY_AFTER_OVERREACHING": "You did a lot. Take it easy a while longer."
            default: "Polar needs a few weeks of training with the band first."
            }
        }
    }
    /// How awake Polar thinks you are, hour by hour.
    public struct Energy: Codable, Equatable {
        public struct Hour: Codable, Equatable { public var start: Date, level: Int }  // 1 to 5.
        public var hours: [Hour], grade: Double?, name: String
    }
    /// When the body would like to sleep, by the phone's clock.
    public struct Bed: Codable, Equatable {
        public var start: Date, end: Date
        public var gate: Date?
        public var isSure: Bool
    }
}

// MARK: From Polar's answers

public extension Diary {
    mutating func change(_ day: String, _ edit: (inout DiaryDay) -> Void) { edit(&days[day, default: DiaryDay(day: day)]) }

    static let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    static func moment(utc text: String?) -> Date? { text.flatMap { Day.moment($0.count == 16 ? $0 + ":00" : $0, utc) } }
    /// Figures by the clock, "23:48": 61. A night starts in the evening, so noon comes first.
    static func line(_ j: JSON) -> [Double] {
        j.fields.compactMap { k, v -> (Int, Double)? in
            let p = k.split(separator: ":").compactMap { Int($0) }
            guard p.count > 1, let n = v.number, n > 0 else { return nil }
            return ((p[0] * 60 + p[1] + 720) % 1440, n)
        }.sorted { $0.0 < $1.0 }.map(\.1)
    }

    @discardableResult mutating func take(activities j: JSON) -> Int {
        var n = 0
        for a in j.items {
            guard let start = a["start_time"].string, start.count >= 10 else { continue }
            // Midnight on the band, or the same moment in UTC.
            let isLocal = start.count < 16 || start.dropFirst(11).prefix(5) == "00:00"
            let key = a["samples"]["date"].string ?? (isLocal ? String(start.prefix(10)) : Self.moment(utc: start).map { Day.key($0) } ?? String(start.prefix(10)))
            n += 1
            change(key) { d in
                d.steps = a["steps"].int ?? d.steps
                d.calories = a["calories"].int ?? d.calories
                d.active = a["active_calories"].int ?? d.active
                if let t = a["active_duration"].string { d.activeMinutes = Int(Show.seconds(iso: t) / 60) }
                d.meters = a["distance_from_steps"].number ?? d.meters
                d.goal = a["daily_activity"].number ?? d.goal
                if let t = Snapshot.Today(a, day: key), !t.hours.isEmpty { d.hours = t.hours }
                let z = Self.zones(a["samples"]["activity_zones"])
                if z.reduce(0, +) > 0 { d.zones = z }
                let stamps = a["samples"]["inactivity_stamps"].items.compactMap { $0["stamp"].string.map { String($0.dropFirst(11).prefix(5)) } }
                if !stamps.isEmpty { d.stamps = stamps }
            }
        }
        return n
    }
    /// Each mark holds until the next one.
    internal static func zones(_ j: JSON) -> [Int] {
        let names = ["SEDENTARY", "LIGHT", "MODERATE", "VIGOROUS"]
        let marks = (j.items.isEmpty ? j["samples"].items : j.items).compactMap { s -> (Int, String)? in
            guard let t = s["timestamp"].string, let zone = s["zone"].string else { return nil }
            let p = (t.contains("T") ? String(t.split(separator: "T").last ?? "") : t).split(separator: ":").compactMap { Int($0.prefix(2)) }
            return p.count > 1 ? (p[0] * 3600 + p[1] * 60 + (p.count > 2 ? p[2] : 0), zone.uppercased()) : nil
        }.sorted { $0.0 < $1.0 }
        var out = [0, 0, 0, 0]
        for (i, m) in marks.enumerated() where i + 1 < marks.count { if let k = names.firstIndex(where: { m.1.contains($0) }) { out[k] += marks[i + 1].0 - m.0 } }
        return out.map { $0 / 60 }
    }

    @discardableResult mutating func take(nights j: JSON) -> Int {
        var n = 0
        for s in j["nights"].items {
            guard let night = Snapshot.Night(s) else { continue }
            func minutes(_ key: String) -> Int { Int(((s[key].number ?? 0) / 60).rounded()) }
            var d = DiaryDay.Sleep(night: night)
            d.deep = minutes("deep_sleep"); d.rem = minutes("rem_sleep"); d.light = minutes("light_sleep") + minutes("unrecognized_sleep_stage")
            d.awake = minutes("total_interruption_duration")
            d.goal = s["sleep_goal"].int.flatMap { $0 > 0 ? $0 / 60 : nil }
            d.cycles = s["sleep_cycles"].int.flatMap { $0 > 0 ? $0 : nil }
            d.continuity = s["continuity"].number.flatMap { $0 > 0 ? $0 : nil }
            d.rating = s["sleep_rating"].int.flatMap { $0 > 0 ? $0 : nil }
            d.charge = s["sleep_charge"].int.flatMap { $0 > 0 ? $0 : nil }
            d.amount = s["group_duration_score"].number; d.solid = s["group_solidity_score"].number; d.regeneration = s["group_regeneration_score"].number
            let beats = Self.line(s["heart_rate_samples"]).map { Int($0) }
            d.pulse = beats.count > 3 ? beats : nil
            n += 1
            change(night.day) { $0.sleep = d }
        }
        return n
    }

    @discardableResult mutating func take(recharges j: JSON) -> Int {
        var n = 0
        for r in j["recharges"].items {
            guard let base = Snapshot.Recharge(r) else { continue }
            var d = DiaryDay.Recharge(status: base.status, hrv: base.hrv, resting: base.resting)
            d.breathing = r["breathing_rate_avg"].number.flatMap { $0 > 0 ? $0 : nil }
            d.ans = r["ans_charge"].number; d.ansStatus = r["ans_charge_status"].int
            let h = Self.line(r["hrv_samples"]), b = Self.line(r["breathing_samples"])
            d.hrvLine = h.count > 3 ? h : nil; d.breathLine = b.count > 3 ? b : nil
            n += 1
            change(base.day) { $0.recharge = d }
        }
        return n
    }

    @discardableResult mutating func take(loads j: JSON) -> Int {
        var n = 0
        for l in j.items {
            guard let day = l["date"].string else { continue }
            let status = (l["cardio_load_status"].string ?? "").replacingOccurrences(of: "LOAD_STATUS_", with: "")
            func above(_ key: String) -> Double? { l[key].number.flatMap { $0 >= 0 ? $0 : nil } }
            let d = DiaryDay.Load(load: above("cardio_load") ?? 0, status: status, strain: above("strain"), tolerance: above("tolerance"), ratio: above("cardio_load_ratio"))
            if d.load > 0 || d.strain ?? 0 > 0 { n += 1 }
            change(day) { $0.load = d }
        }
        return n
    }

    @discardableResult mutating func take(energy j: JSON) -> Int {
        var n = 0
        let names = ["MINIMAL", "VERY_LOW", "LOW", "HIGH", "VERY_HIGH"]
        for e in j.items {
            let hours = e["hourly_data"].items.compactMap { h -> DiaryDay.Energy.Hour? in
                guard let start = Self.moment(utc: h["start_time"].string), let name = h["alertness_level"].string?.replacingOccurrences(of: "ALERTNESS_LEVEL_", with: ""), let i = names.firstIndex(of: name) else { return nil }
                return .init(start: start, level: i + 1)
            }.sorted { $0.start < $1.start }
            // The day is the one that most of the hours are in.
            guard hours.count > 2 else { continue }
            let key = Day.key(hours[hours.count / 2].start), grade = (e["grade_classification"].string ?? "").replacingOccurrences(of: "GRADE_CLASSIFICATION_", with: "")
            if let old = days[key]?.energy, old.hours.count > hours.count { continue }
            n += 1
            change(key) { $0.energy = .init(hours: hours, grade: e["grade"].number, name: grade == "UNKNOWN" ? "" : grade.capitalized) }
        }
        return n
    }

    @discardableResult mutating func take(bedtimes j: JSON) -> Int {
        var n = 0
        for b in j.items {
            guard let start = Self.moment(utc: b["preferred_sleep_period_start_time"].string), let end = Self.moment(utc: b["preferred_sleep_period_end_time"].string), end > start else { continue }
            // Half past midnight still belongs to the evening before.
            let key = Day.key(start.addingTimeInterval(-8 * 3600)), quality = b["quality"].string ?? ""
            n += 1
            change(key) { $0.bed = .init(start: start, end: end, gate: Self.moment(utc: b["sleep_gate_start_time"].string), isSure: quality.contains("CLEARLY")) }
        }
        return n
    }

    /// The heart rate of one day, evened out to five minutes.
    mutating func take(pulse j: JSON, day: String) {
        var sum = [Int](repeating: 0, count: 288), count = sum
        for b in Snapshot.beats(j) where (0..<1440).contains(b.minute) { sum[b.minute / 5] += b.bpm; count[b.minute / 5] += 1 }
        guard count.contains(where: { $0 > 0 }) else { return }
        change(day) { $0.pulse = zip(sum, count).map { $1 > 0 ? $0 / $1 : 0 } }
    }

    mutating func take(skin j: JSON) { for s in j.items { if let day = s["sleep_date"].string, let v = s["deviation_from_baseline_celsius"].number { change(day) { $0.skin = v } } } }
    mutating func take(oxygen j: JSON) {
        for o in j.items {
            guard let v = o["blood_oxygen_percent"].int, v > 50, let t = o["test_time"].number else { continue }
            change(Day.key(Date(timeIntervalSince1970: t > 1e11 ? t / 1000 : t))) { $0.oxygen = v }
        }
    }
    mutating func take(body j: JSON) {
        func above(_ key: String) -> Int? { j[key].int.flatMap { $0 > 0 ? $0 : nil } }
        body = Body(vo2: above("vo2_max"), resting: above("resting_heart_rate"), maximum: above("maximum_heart_rate"), aerobic: above("aerobic_threshold"), anaerobic: above("anaerobic_threshold"),
                    height: j["height"].number, weight: j["weight"].number)
    }
    @discardableResult mutating func take(exercises j: JSON) -> Int {
        let new = j.items.compactMap { Workout(band: $0) }, ids = Set(new.map(\.id))
        exercises = (exercises.filter { !ids.contains($0.id) } + new).sorted { $0.start < $1.start }
        return new.count
    }
}

// MARK: The band's own workouts

public extension Workout {
    /// What only the band knows about a workout.
    struct Band: Codable, Equatable {
        public var id: String
        public var name: String
        public var load: Double?, loadLevel: String?
        public var index: Int?   // Running index.
        public var fat: Int?     // Percent of the calories.
        public var pulse: [Int]?
    }

    init?(band j: JSON) {
        guard let e = Snapshot.Exercise(j), e.seconds > 0 else { return nil }
        self.init(sport: e.sport, start: e.start)
        id = Self.id(from: e.id)
        end = e.start.addingTimeInterval(e.seconds)
        seconds = e.seconds; meters = e.meters; calories = Double(e.calories); average = e.average; maximum = e.maximum
        isFromBand = true
        isBandOnly = true
        for (i, z) in j["heart_rate_zones"].items.sorted(by: { ($0["lower_limit"].number ?? 0) < ($1["lower_limit"].number ?? 0) }).prefix(5).enumerated() { zones[i] = Show.seconds(iso: z["in_zone"].string ?? "") }

        var lines: [Int: (rate: Double, values: [Double])] = [:]
        for s in j["samples"].items {
            guard let type = s["sample_type"].int, let data = s["data"].string else { continue }
            lines[type] = (max(1, s["recording_rate"].number ?? 1), data.split(separator: ",", omittingEmptySubsequences: false).map { Double($0.trimmingCharacters(in: .whitespaces)) ?? 0 })
        }
        let beats = lines[0]?.values ?? []
        if maximum == 0 { maximum = Int(beats.max() ?? 0) }
        if let far = lines[10], (far.values.max() ?? 0) > 1000 {
            // Where each kilometer was full.
            var from = 0
            for (i, v) in far.values.enumerated() where v >= Double(splits.count + 1) * 1000 {
                let part = beats.count == far.values.count ? beats[from...i].filter { $0 > 0 } : []
                splits.append(.init(seconds: Double(i - from) * far.rate, bpm: part.isEmpty ? 0 : Int(part.reduce(0, +) / Double(part.count))))
                from = i
            }
        }
        if let high = lines[3]?.values.filter({ $0 != 0 }), var low = high.first { for h in high { if h > low + 2 { climb += h - low; low = h } else if h < low - 2 { low = h } } }
        let points = j["route"].items.compactMap { p -> Point? in
            guard let a = p["latitude"].number, let o = p["longitude"].number, a != 0 || o != 0 else { return nil }
            return Point(latitude: a, longitude: o, zone: 0)
        }
        route = stride(from: 0, to: points.count, by: max(1, points.count / 400)).map { points[$0] }

        let pro = j["training_load_pro"], name = (j["detailed_sport_info"].string ?? j["sport"].string ?? "").replacingOccurrences(of: "_", with: " ").lowercased()
        band = Band(id: e.id, name: name.prefix(1).uppercased() + name.dropFirst(), load: pro["cardio_load"].number ?? j["training_load"].number, loadLevel: pro["cardio_load_interpretation"].string,
                    index: j["running_index"].int.flatMap { $0 > 0 ? $0 : nil }, fat: j["fat_percentage"].int.flatMap { $0 > 0 ? $0 : nil }, pulse: Self.thin(beats.map { Int($0) }, to: 240))
    }

    /// Always the same id for the same exercise.
    static func id(from text: String) -> UUID {
        var a: UInt64 = 0xcbf29ce484222325, b: UInt64 = 0x9e3779b97f4a7c15
        for c in text.utf8 { a = (a ^ UInt64(c)) &* 0x100000001b3; b = (b &+ UInt64(c)) &* 0xff51afd7ed558ccd; b ^= b >> 29 }
        let s = [a, b].flatMap { (n: UInt64) -> [UInt8] in (0..<8).map { UInt8(truncatingIfNeeded: n >> (UInt64($0) * 8)) } }
        return UUID(uuid: (s[0], s[1], s[2], s[3], s[4], s[5], s[6], s[7], s[8], s[9], s[10], s[11], s[12], s[13], s[14], s[15]))
    }
    /// Fewer points, each the average of the ones around it. Blanks don't count.
    static func thin(_ values: [Int], to most: Int) -> [Int]? {
        guard values.filter({ $0 > 0 }).count > 5 else { return nil }
        let size = max(1, Int((Double(values.count) / Double(most)).rounded(.up)))
        return stride(from: 0, to: values.count, by: size).map { i in
            let part = values[i..<min(values.count, i + size)].filter { $0 > 0 }
            return part.isEmpty ? 0 : part.reduce(0, +) / part.count
        }
    }

    /// The phone's workouts and the band's, each training once.
    static func all(phone: [Workout], band: [Workout]) -> [Workout] {
        var left = band, out: [Workout] = []
        for var w in phone {
            if let i = left.indices.max(by: { w.shared(left[$0]) < w.shared(left[$1]) }), w.shared(left[i]) > 0.5 { w.take(left.remove(at: i)) }
            out.append(w)
        }
        return (out + left).sorted { $0.start < $1.start }
    }
    private func shared(_ o: Workout) -> Double {
        let short = min(end.timeIntervalSince(start), o.end.timeIntervalSince(o.start))
        return short > 0 ? max(0, min(end, o.end).timeIntervalSince(max(start, o.start))) / short : 0
    }
    private mutating func take(_ b: Workout) {
        band = b.band
        if b.calories > 0 { calories = b.calories; isFromBand = true }
        if average == 0 { average = b.average; maximum = b.maximum }
        if zones.reduce(0, +) < 30 { zones = b.zones }
    }
    var pulse: [Int]? { trace.flatMap { $0.count > 5 ? $0 : nil } ?? band?.pulse }
    /// The better name of the two: "Badminton" instead of "Other".
    var name: String { sport == .other ? band.flatMap { $0.name.isEmpty ? nil : $0.name } ?? sport.name : sport.name }
}

// MARK: Records and totals

public struct Totals: Equatable {
    public var count = 0, seconds = 0.0, meters = 0.0, calories = 0.0
    public init(_ all: [Workout]) { for w in all { count += 1; seconds += w.seconds; meters += w.sport.usesGPS || w.meters > 0 ? w.meters : 0; calories += w.calories } }
}

public struct Best: Equatable, Identifiable {
    public var name: String, value: String, workout: UUID, date: Date
    public var id: String { name }
    public static func all(_ sessions: [Workout]) -> [Best] {
        var out: [Best] = []
        func add(_ name: String, _ of: [Workout], _ value: (Workout) -> Double?, _ text: (Double) -> String) {
            if let top = of.compactMap({ w in value(w).map { (w, $0) } }).max(by: { $0.1 < $1.1 }), top.1 != 0 { out.append(Best(name: name, value: text(top.1), workout: top.0.id, date: top.0.start)) }
        }
        let runs = sessions.filter { $0.sport == .run && $0.meters > 1000 }, rides = sessions.filter { $0.sport == .ride && $0.meters > 1000 }
        add("Longest run", runs, { $0.meters }) { Show.km($0 / 1000) + " km" }
        add("Fastest kilometer", runs, { $0.splits.map(\.seconds).filter { $0 > 120 }.min().map { -$0 } }) { Show.pace(-$0) }
        add("Best pace over 5 km", runs.filter { $0.meters >= 5000 }, { $0.pace.map { -$0 } }) { Show.pace(-$0) }
        add("Longest ride", rides, { $0.meters }) { Show.km($0 / 1000) + " km" }
        add("Most burned", sessions, { $0.calories > 0 ? $0.calories : nil }) { Show.number(Int($0)) + " kcal" }
        // The heaviest set of the exercises that come up most.
        var sets: [String: [(Workout, GymSet)]] = [:]
        for w in sessions { for s in w.sets where s.kg > 0 && !s.exercise.isEmpty { sets[s.exercise.lowercased(), default: []].append((w, s)) } }
        for (_, list) in sets.sorted(by: { ($0.value.count, $1.key) > ($1.value.count, $0.key) }).prefix(4) {
            if let top = list.max(by: { ($0.1.kg, $0.1.reps) < ($1.1.kg, $1.1.reps) }) { out.append(Best(name: top.1.exercise, value: top.1.text, workout: top.0.id, date: top.0.start)) }
        }
        return out
    }
    typealias GymSet = Workout.GymSet
}

/// What to reach in a workout.
public struct Aim: Codable, Equatable {
    public enum Kind: String, Codable, CaseIterable, Identifiable {
        case distance, time, calories
        public var id: String { rawValue }
        public var name: String { rawValue.capitalized }
        public var step: Double { switch self { case .distance: 0.5; case .time: 5; case .calories: 50 } }
        public var usual: Double { switch self { case .distance: 5; case .time: 30; case .calories: 300 } }
        public var most: Double { switch self { case .distance: 200; case .time: 600; case .calories: 5000 } }
    }
    public var kind: Kind
    public var value: Double  // Kilometers, minutes or kcal.
    public init(_ kind: Kind, _ value: Double) { self.kind = kind; self.value = value }
    public var text: String { switch kind { case .distance: (value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)) + " km"; case .time: "\(Int(value)) min"; case .calories: "\(Int(value)) kcal" } }
    public func part(seconds: Double, meters: Double, calories: Double) -> Double {
        let done = switch kind { case .distance: meters / 1000; case .time: seconds / 60; case .calories: calories }
        return value > 0 ? done / value : 0
    }
}
