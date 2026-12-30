import Foundation

public struct Profile: Codable, Equatable {
    public var weight = 70.0
    public var birthYear = 2000
    public var isMale = true
    /// 0 means worked out from the age.
    public var maxOverride = 0
    public init() {}

    public func age(_ now: Date = .now) -> Double { Double(max(10, min(90, Calendar.current.component(.year, from: now) - birthYear))) }
    public func maxBpm(_ now: Date = .now) -> Int { maxOverride > 0 ? maxOverride : Int((208 - 0.7 * age(now)).rounded()) }
    /// 1 to 5, each a tenth of the highest heart rate, from half of it up.
    public func zone(_ bpm: Int) -> Int { max(1, min(5, Int(((Double(bpm) / Double(maxBpm()) - 0.5) * 10).rounded(.down)) + 1)) }
}

public struct Goals: Codable, Equatable {
    public var steps = 10_000
    public var calories = 2_600
    public init() {}
}

/// Calories, as an estimate. After the sync the band's own figure takes its place.
public enum Energy {
    /// From the heart rate (Keytel and others, 2005). Below about 90 it says too little, so rest is the least.
    public static func perMinute(bpm: Int, profile: Profile) -> Double {
        let h = Double(bpm), w = profile.weight, a = profile.age()
        let kj = profile.isMale ? -55.0969 + 0.6309 * h + 0.1988 * w + 0.2017 * a : -20.4022 + 0.4472 * h - 0.1263 * w + 0.074 * a
        return max(kj / 4.184, w * 1.3 / 60)
    }
    /// Without a heart rate: what the sport usually takes for this weight.
    public static func perMinute(sport: Sport, kmh: Double, profile: Profile) -> Double {
        let met: Double
        switch sport {
        case .run: met = kmh < 0.8 ? 1.5 : kmh < 6 ? 3.5 : kmh * 1.02  // About 1 kcal for each kilo and kilometer.
        case .ride: met = kmh < 2 ? 1.5 : kmh < 16 ? 4 : kmh < 19 ? 6.8 : kmh < 22.5 ? 8 : kmh < 25.7 ? 10 : 12
        case .gym: met = 5
        case .other: met = 5
        }
        return met * profile.weight / 60
    }
}

public struct Workout: Codable, Equatable, Identifiable {
    public struct Point: Codable, Equatable {
        public var latitude: Double, longitude: Double
        public var zone: Int  // 0 without a heart rate.
        public init(latitude: Double, longitude: Double, zone: Int) { self.latitude = latitude; self.longitude = longitude; self.zone = zone }
    }
    public struct Split: Codable, Equatable {
        public var seconds: Double, bpm: Int
        public init(seconds: Double, bpm: Int) { self.seconds = seconds; self.bpm = bpm }
    }
    public struct Lap: Codable, Equatable {
        public var seconds: Double, meters: Double
        public init(seconds: Double, meters: Double) { self.seconds = seconds; self.meters = meters }
    }
    public struct GymSet: Codable, Equatable, Identifiable {
        public var id = UUID()
        public var exercise: String, kg: Double, reps: Int, peak: Int
        public init(exercise: String, kg: Double, reps: Int, peak: Int) { self.exercise = exercise; self.kg = kg; self.reps = reps; self.peak = peak }
        public var text: String { (kg == 0 ? "" : (kg == kg.rounded() ? String(Int(kg)) : String(format: "%.1f", kg)) + " kg × ") + String(reps) + (kg == 0 ? " reps" : "") }
    }

    public var id = UUID()
    public var sport: Sport
    public var start: Date
    public var end: Date
    public var seconds = 0.0  // Without the pauses.
    public var meters = 0.0
    public var climb = 0.0
    public var calories = 0.0
    /// Where the calories and the heart rate come from.
    public var isFromBand = false
    public var average = 0
    public var maximum = 0
    public var zones = [Double](repeating: 0, count: 5)  // Seconds in each.
    public var splits: [Split] = []
    public var laps: [Lap] = []  // Only when the button was pressed.
    public var route: [Point] = []
    public var sets: [GymSet] = []

    public init(sport: Sport, start: Date) { self.sport = sport; self.start = start; end = start }

    public var pace: Double? { meters > 50 ? seconds / meters * 1000 : nil }
    public var kmh: Double { seconds > 0 ? meters / seconds * 3.6 : 0 }

    /// Takes the band's figures from the exercise that ran at the same time.
    public mutating func merge(_ all: [Snapshot.Exercise]) {
        guard !isFromBand, let best = all.max(by: { overlap($0) < overlap($1) }), overlap(best) > 0.5 else { return }
        if best.calories > 0 { calories = Double(best.calories); isFromBand = true }
        if average == 0, best.average > 0 { average = best.average; maximum = best.maximum }
    }
    /// How much of this workout the exercise covers.
    func overlap(_ e: Snapshot.Exercise) -> Double {
        let from = max(start, e.start), to = min(end, e.start.addingTimeInterval(e.seconds)), whole = end.timeIntervalSince(start)
        return whole > 0 ? max(0, to.timeIntervalSince(from)) / whole : 0
    }
}

/// Smooths what the GPS says and adds it up.
public struct Track {
    public private(set) var meters = 0.0
    public private(set) var climb = 0.0
    public private(set) var kmh = 0.0
    private var last: (x: Double, y: Double, time: Double)?
    private var speeds: [(time: Double, value: Double)] = []
    private var height: Double?
    public init() {}

    /// Returns whether the place counts. Meters east and north of any fixed place, seconds, accuracy in meters.
    public mutating func add(x: Double, y: Double, time: Double, accuracy: Double, altitude: Double?) -> Bool {
        guard accuracy >= 0, accuracy <= 30 else { return false }
        guard let from = last else { last = (x, y, time); height = altitude; return true }
        let dt = time - from.time, d = ((x - from.x) * (x - from.x) + (y - from.y) * (y - from.y)).squareRoot()
        guard dt > 0.2 else { return false }
        if d / dt > 30 { last = (x, y, time); return false }  // A jump, not a person.
        // Standing still, the place wanders by a few meters.
        guard d >= max(2, min(accuracy * 0.35, 8)) || dt > 8 else { settle(time); return false }
        if d < 2 { last?.time = time; note(0, time); return false }
        meters += d
        note(d / dt * 3.6, time)
        if let a = altitude {
            if let h = height { if a > h + 2 { climb += a - h; height = a } else if a < h - 2 { height = a } } else { height = a }
        }
        last = (x, y, time)
        return true
    }
    /// After a pause: the way in between doesn't count.
    public mutating func lift() { last = nil; speeds = []; kmh = 0 }

    private mutating func note(_ v: Double, _ time: Double) { speeds.append((time, v)); settle(time) }
    private mutating func settle(_ time: Double) {
        speeds.removeAll { time - $0.time > 14 }
        kmh = speeds.isEmpty ? 0 : speeds.map(\.value).reduce(0, +) / Double(speeds.count)
        if let t = speeds.last?.time, time - t > 6 { kmh = 0 }
    }
}
