import Foundation

/// Made-up figures, for the widget gallery and the checks.
public enum Previews {
    nonisolated(unsafe) static var isDrawing = false
    public static func snapshot(_ now: Date) -> Snapshot {
        var s = Snapshot(fetchedAt: now)
        let today = Day.key(now)
        s.today = .init(day: today, steps: 6840, calories: 1842, active: 512, hours: [0, 0, 0, 0, 0, 0, 120, 640, 910, 210, 160, 240, 1180, 420, 180, 260, 350, 2170, 0, 0, 0, 0, 0, 0])
        let stages: [(Snapshot.Night.Stage, Int)] = [(.light, 22), (.deep, 34), (.light, 26), (.rem, 10), (.awake, 3), (.light, 38), (.deep, 26), (.light, 30), (.rem, 22), (.light, 44), (.awake, 5), (.deep, 18), (.light, 36), (.rem, 30), (.light, 28), (.awake, 4), (.rem, 34), (.light, 24), (.awake, 4)]
        var parts: [Snapshot.Night.Part] = [], at = 0
        for (stage, minutes) in stages { parts.append(.init(stage: stage, from: at, to: at + minutes)); at += minutes }
        s.night = .init(day: today, start: "23:48", end: "07:06", asleep: 422, score: 82, parts: parts)
        s.recharge = .init(day: today, status: 5, hrv: 63, resting: 51)
        let bpm = [58, 55, 53, 52, 51, 52, 56, 64, 82, 78, 70, 68, 72, 66, 64, 71, 88, 68]
        s.beats = bpm.enumerated().map { Snapshot.Beat(minute: $0.offset * 60 + 5, bpm: $0.element) }
        let hrv = [54, 57, 52, 49, 55, 58, 56, 51, 46, 50, 54, 57, 59, 55, 53, 56, 58, 54, 50, 55, 57, 60, 58, 56, 63]
        s.history = hrv.enumerated().map { i, v in Snapshot.PastDay(day: Day.key(Day.before(now, days: hrv.count - 1 - i)), asleep: i == hrv.count - 1 ? 422 : 370 + (i * 37) % 95, hrv: v, resting: i == hrv.count - 1 ? 51 : 50 + (i * 7) % 6) }
        s.load = (0..<28).map { Snapshot.LoadDay(day: Day.key(Day.before(now, days: 27 - $0)), load: Double(40 + ($0 * 29) % 60), status: "PRODUCTIVE") }
        return s
    }
    public static func board(_ now: Date) -> Board {
        var b = Board()
        b.isConnected = true
        b.snapshot = snapshot(now)
        b.workouts = [(6, Sport.run), (4, .ride), (2, .run), (1, .gym)].map { Board.Brief(sport: $0.1, start: Day.before(now, days: $0.0)) }
        return b
    }
    public static func run(_ now: Date) -> Workout {
        var w = Workout(sport: .run, start: now.addingTimeInterval(-2300))
        w.end = now; w.seconds = 2112; w.meters = 6000; w.calories = 431; w.average = 147; w.maximum = 171
        w.splits = [(368.0, 136), (358, 142), (352, 147), (350, 149), (346, 152), (338, 156)].map { Workout.Split(seconds: $0.0, bpm: $0.1) }
        w.zones = [80, 370, 1172, 490, 0]
        w.route = (0...180).map { i -> Workout.Point in
            let a = Double(i) / 180 * 2 * .pi, r = 0.0075 + 0.0018 * sin(3 * a) + 0.0008 * cos(5 * a)
            return Workout.Point(latitude: -6.2183 + r * 0.55 * sin(a), longitude: 106.8022 + r * cos(a), zone: i < 30 ? 2 : i < 120 ? 3 : 4)
        }
        return w
    }
}
