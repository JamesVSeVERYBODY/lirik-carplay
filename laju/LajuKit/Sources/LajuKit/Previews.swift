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
    private static func beat(_ n: Int, until: Int) -> Int {
        if n > until || (n >= 100 && n < 106) { return 0 }
        if n < 84 { return 52 + (n * 7) % 6 }
        let awake = 68 + (n * 13) % 17
        return n > 210 && n < 226 ? awake + 62 : awake
    }
    public static func diary(_ now: Date) -> Diary {
        var d = Diary()
        let s = snapshot(now), midnight = Calendar.current.startOfDay(for: now)
        for i in 0..<364 {
            let day = Day.key(Day.before(now, days: i)), wave = (i * 37 + i / 7 * 11) % 60
            d.change(day) { x in
                x.steps = i == 0 ? 6840 : 5200 + wave * 130; x.calories = i == 0 ? 1842 : 2080 + wave * 14; x.active = 380 + wave * 5
                guard i < 28 else { return }
                x.activeMinutes = 95 + wave * 3; x.meters = Double(x.steps!) * 0.74; x.goal = i == 0 ? 74 : 70 + Double(wave)
                x.hours = s.today?.hours; x.zones = [610, 142 + wave, 38, 21]; x.stamps = ["10:20", "14:05"]
                x.pulse = (0..<288).map { beat($0, until: i == 0 ? 208 : 288) }
                if var night = s.night {
                    night.day = day; night.asleep = i == 0 ? 422 : 370 + (i * 37) % 95
                    var sleep = DiaryDay.Sleep(night: night)
                    sleep.deep = 78; sleep.light = 248; sleep.rem = 96; sleep.awake = 16; sleep.goal = 450; sleep.cycles = 5; sleep.continuity = 3.8; sleep.charge = 4
                    sleep.amount = 86; sleep.solid = 74; sleep.regeneration = 88; sleep.pulse = (0..<80).map { 50 + ($0 * 5) % 8 }
                    x.sleep = sleep
                }
                let h = s.history[s.history.count > i ? s.history.count - 1 - i : 0]
                var r = DiaryDay.Recharge(status: [5, 4, 3, 5, 6][i % 5], hrv: h.hrv ?? 55, resting: h.resting ?? 52)
                r.breathing = 13.8 + Double(i % 4) * 0.2; r.ans = i == 0 ? 3.4 : Double(wave) / 6 - 5; r.ansStatus = 4
                r.hrvLine = (0..<48).map { 52 + Double(($0 * 17) % 23) }; r.breathLine = (0..<48).map { 13.2 + Double(($0 * 7) % 9) / 6 }
                x.recharge = r
                x.load = .init(load: i % 3 == 1 ? 0 : Double(40 + (i * 29) % 60), status: "PRODUCTIVE", strain: 62, tolerance: 51, ratio: 1.2)
                let levels = [2, 3, 4, 5, 5, 4, 3, 3, 4, 4, 4, 3, 3, 2, 2, 1]
                x.energy = .init(hours: levels.enumerated().map { .init(start: Day.before(midnight, days: i).addingTimeInterval(Double(7 + $0.offset) * 3600), level: $0.element) }, grade: 8.1, name: "Strong")
                x.bed = .init(start: midnight.addingTimeInterval(22.75 * 3600), end: midnight.addingTimeInterval(30.4 * 3600), gate: nil, isSure: true)
            }
        }
        d.body = .init(vo2: 47, resting: 50, maximum: 193, aerobic: 145, anaerobic: 171, height: 175, weight: 70)
        return d
    }
    public static func sessions(_ now: Date) -> [Workout] {
        let sports: [Sport] = [.gym, .run, .gym, .ride, .badminton, .gym, .run, .walk, .gym, .run, .gym]
        return sports.enumerated().map { i, sport -> Workout in
            var w = run(Day.before(now, days: i * 5 / 2 + 1))
            w.sport = sport
            if sport != .run { w.route = []; w.splits = [] }
            if !sport.usesGPS { w.meters = 0 }
            if sport == .ride { w.meters = 21_400; w.seconds = 3300; w.end = w.start.addingTimeInterval(3300) }
            if sport == .gym { w.sets = [.init(exercise: "Bench press", kg: 60 + Double(i), reps: 8, peak: 0), .init(exercise: "Squat", kg: 80, reps: 6, peak: 0)] }
            w.meters += sport.usesGPS ? Double(i) * 210 : 0
            w.band = .init(id: String(i), name: sport.name, load: 64, loadLevel: "MEDIUM", index: sport == .run ? 52 : nil, fat: 34, pulse: (0..<200).map { 110 + min(40, $0) + ($0 * 7) % 11 })
            return w
        }.sorted { $0.start < $1.start }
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
