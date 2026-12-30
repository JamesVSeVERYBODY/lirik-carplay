import SwiftUI

/// What a running workout looks like at one moment.
public struct Live: Equatable {
    public enum GPS: Equatable { case searching, good, off }
    public var sport: Sport = .run
    public var kind: RunKind = .free
    public var seconds = 0.0
    public var meters = 0.0
    public var kmh = 0.0
    public var climb = 0.0
    public var calories = 0.0
    public var bpm: Int?
    public var maxBpm = 190
    public var zone: Int?
    public var target: Int?
    public var isPaused = false
    public var isAutoPaused = false
    public var gps = GPS.searching
    public var lap = 1
    public var trace: [Int] = []       // One for each second, the last minute.
    public var sets: [Workout.GymSet] = []
    public var restedFor: Double?      // Seconds since the last set.
    public init() {}

    public var pace: Double? { kmh > 1.2 ? 3600 / kmh : nil }
    public var averagePace: Double? { meters > 50 ? seconds / meters * 1000 : nil }
    public var cue: String? {
        guard let z = zone, let t = target else { return nil }
        return z > t ? "Ease off" : z < t ? "Pick it up" : "On target"
    }
    public var ground: Color { bpm == nil ? .amber : Zone.color(zone) }
    public var ink: Color { bpm == nil ? .night : Zone.ink(zone) }
    var title: String { isAutoPaused ? "Paused, waiting for you" : isPaused ? "Paused" : (sport == .run && kind != .free ? "\(kind.name) run" : sport.name) }
}

public struct WideButton: ButtonStyle {
    let ground: Color, ink: Color, isOutline: Bool, height: CGFloat
    public init(_ ground: Color, _ ink: Color, outline: Bool = false, height: CGFloat = 68) { self.ground = ground; self.ink = ink; isOutline = outline; self.height = height }
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.sofia(22, .heavy)).lineLimit(1).minimumScaleFactor(0.6)
            .foregroundStyle(isOutline ? ground : ink)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity).frame(height: height)
            .background { if isOutline { Capsule().strokeBorder(ground, lineWidth: 3) } else { Capsule().fill(ground) } }
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Five boxes, the one you are in filled, the one to be in with a thick edge.
struct ZoneScale: View {
    let live: Live
    var body: some View {
        HStack(spacing: 4) {
            ForEach(1..<6) { z in
                let on = z == live.zone
                Text(String(z)).font(.sofia(17, .heavy))
                    .foregroundStyle(on ? live.ground : live.ink)
                    .frame(maxWidth: .infinity).frame(height: 32)
                    .background { RoundedRectangle(cornerRadius: 10).fill(on ? live.ink : .clear) }
                    .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(live.ink, lineWidth: z == live.target ? 3 : 1) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Heart rate zone \(live.zone ?? 0) of 5")
    }
}

struct Stat: View {
    let name: String, value: String, unit: String, size: CGFloat
    init(_ name: String, _ value: String, _ unit: String = "", size: CGFloat = 46) { self.name = name; self.value = value; self.unit = unit; self.size = size }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(name).font(.sofia(16)).lineLimit(1)
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                Figure(value, size)
                if !unit.isEmpty { Text(unit).font(.big(size * 0.55)).padding(.vertical, -size * 0.16) }
            }
        }
    }
}

/// Run and ride. `map` fills what is left.
public struct RoadFace<Map: View>: View {
    let live: Live, pause: () -> Void, lap: () -> Void, finish: () -> Void, map: Map
    public init(_ live: Live, pause: @escaping () -> Void, lap: @escaping () -> Void, finish: @escaping () -> Void, @ViewBuilder map: () -> Map) {
        self.live = live; self.pause = pause; self.lap = lap; self.finish = finish; self.map = map()
    }
    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(live.title)
                Spacer()
                Text(live.gps == .good ? "GPS good" : live.gps == .off ? "No location" : "Finding GPS")
            }
            .font(.sofia(18, .bold)).lineLimit(1)
            Text(live.sport == .ride ? "Speed, km per hour" : "Pace, min per km").font(.sofia(18, .bold)).padding(.top, 14)
            Figure(live.sport == .ride ? String(format: "%.1f", live.kmh) : Show.pace(live.pace), live.bpm == nil ? 216 : 190).padding(.top, 14)
            if let bpm = live.bpm {
                HStack(alignment: .lastTextBaseline, spacing: 12) {
                    Figure(String(bpm), 112)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) { Image(systemName: "heart.fill"); Text("bpm") }.font(.sofia(18, .bold))
                        Text(live.cue ?? "Zone \(live.zone ?? 1)").font(.sofia(25, .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                .padding(.top, 22)
                ZoneScale(live: live).padding(.top, 14)
            }
            HStack(alignment: .top) {
                Stat("Distance", Show.km(live.meters / 1000), "km", size: 40)
                Spacer(minLength: 8)
                Stat("Time", Show.clock(live.seconds), size: 40)
                Spacer(minLength: 8)
                if live.sport == .ride { Stat("Climb", String(Int(live.climb)), "m", size: 40) } else { Stat("Average", Show.pace(live.averagePace), size: 40) }
                Spacer(minLength: 8)
                Stat("Burned", String(Int(live.calories)), size: 40)
            }
            .padding(.top, 22)
            map.frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.vertical, 16)
            HStack(spacing: 10) {
                if live.isPaused {
                    Button("Resume", action: pause).buttonStyle(WideButton(live.ink, live.ground))
                    Button("Finish", action: finish).buttonStyle(WideButton(live.ink, live.ground, outline: true))
                } else {
                    Button("Pause", action: pause).buttonStyle(WideButton(live.ink, live.ground))
                    Button("Lap \(live.lap)", action: lap).buttonStyle(WideButton(live.ink, live.ground, outline: true)).frame(width: 120)
                }
            }
        }
        .foregroundStyle(live.ink)
        .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 8)
        .background(live.ground.ignoresSafeArea())
        .animation(.easeInOut(duration: 0.5), value: live.zone)
    }
}

/// The gym: what you have burned, the sets, and the rest between them.
public struct GymFace: View {
    let live: Live, last: Workout.GymSet?
    @Binding var draft: Workout.GymSet
    let pause: () -> Void, done: () -> Void, finish: () -> Void
    public init(_ live: Live, draft: Binding<Workout.GymSet>, last: Workout.GymSet?, pause: @escaping () -> Void, done: @escaping () -> Void, finish: @escaping () -> Void) {
        self.live = live; _draft = draft; self.last = last; self.pause = pause; self.done = done; self.finish = finish
    }
    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(live.isPaused ? "Gym, paused" : "Gym")
                Spacer()
                Text(Show.clock(live.seconds))
            }
            .font(.sofia(18, .bold))
            Text(live.bpm == nil ? "Burned, about" : "Burned").font(.sofia(18, .bold)).padding(.top, 14)
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Figure(String(Int(live.calories)), 190)
                Text("kcal").font(.sofia(22, .heavy))
                Spacer(minLength: 0)
                if let bpm = live.bpm {
                    VStack(alignment: .trailing, spacing: 8) {
                        HStack(spacing: 6) { Image(systemName: "heart.fill"); Text("Zone \(live.zone ?? 1)") }.font(.sofia(16, .bold))
                        Figure(String(bpm), 64)
                    }
                }
            }
            .padding(.top, 14)
            VStack(spacing: 0) {
                Group {
                    if Previews.isDrawing { Text(draft.exercise).frame(maxWidth: .infinity, alignment: .leading) }
                    else { TextField("Exercise", text: $draft.exercise).textFieldStyle(.plain).submitLabel(.done) }
                }
                .font(.sofia(21, .heavy)).frame(height: 48)
                HStack(spacing: 14) {
                    stepper("kg", draft.kg == draft.kg.rounded() ? String(Int(draft.kg)) : String(format: "%.1f", draft.kg), less: { draft.kg = max(0, draft.kg - 2.5) }, more: { draft.kg += 2.5 })
                    stepper("reps", String(draft.reps), less: { draft.reps = max(1, draft.reps - 1) }, more: { draft.reps += 1 }).frame(width: 122)
                }
                if let last { Text("Last time \(last.text)").font(.sofia(15)).opacity(0.8).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 10) }
            }
            .padding(.horizontal, 18).padding(.bottom, 16)
            .background(live.ink.opacity(0.1), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding(.top, 22)
            HStack {
                Text(live.sets.isEmpty ? "No sets yet" : live.sets.count == 1 ? "1 set" : "\(live.sets.count) sets")
                Spacer()
                if let r = live.restedFor { Text("Resting \(Show.clock(r))") }
            }
            .font(.sofia(18, .bold)).padding(.top, 18)
            Group { if Previews.isDrawing { sets } else { ScrollView { sets } } }
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.vertical, 6)
            HStack(spacing: 10) {
                if live.isPaused {
                    Button("Resume", action: pause).buttonStyle(WideButton(live.ink, live.ground))
                    Button("Finish", action: finish).buttonStyle(WideButton(live.ink, live.ground, outline: true))
                } else {
                    Button("Done with set \(live.sets.count + 1)", action: done).buttonStyle(WideButton(live.ink, live.ground))
                    Button("Pause", action: pause).buttonStyle(WideButton(live.ink, live.ground, outline: true)).frame(width: 120)
                }
            }
        }
        .foregroundStyle(live.ink)
        .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 8)
        .background(live.ground.ignoresSafeArea())
        .animation(.easeInOut(duration: 0.5), value: live.zone)
    }
    var sets: some View {
        VStack(spacing: 0) {
            ForEach(Array(live.sets.enumerated().reversed()), id: \.element.id) { i, s in
                HStack { Text(s.exercise.isEmpty ? "Set \(i + 1)" : s.exercise).lineLimit(1); Spacer(); Text(s.text); if s.peak > 0 { Text("\(s.peak) bpm").frame(width: 76, alignment: .trailing) } }
                    .font(.sofia(17)).frame(height: 34)
            }
        }
    }
    func stepper(_ name: String, _ value: String, less: @escaping () -> Void, more: @escaping () -> Void) -> some View {
        HStack(spacing: 4) {
            round("minus", "Less \(name)", less)
            VStack(spacing: 5) { Figure(value, 44); Text(name).font(.sofia(14, .bold)) }.frame(maxWidth: .infinity)
            round("plus", "More \(name)", more)
        }
    }
    func round(_ symbol: String, _ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 18, weight: .heavy)).frame(width: 42, height: 42)
                .background(live.ink.opacity(0.14), in: Circle()).contentShape(Circle())
        }
        .buttonStyle(.plain).buttonRepeatBehavior(.enabled).accessibilityLabel(name)
    }
}

public struct TodayFace: View {
    let board: Board, now: Date, message: String?, start: (Sport) -> Void, plan: (RunKind) -> Void
    public init(_ board: Board, now: Date, message: String?, start: @escaping (Sport) -> Void, plan: @escaping (RunKind) -> Void) {
        self.board = board; self.now = now; self.message = message; self.start = start; self.plan = plan
    }
    public var body: some View {
        let s = board.snapshot, advice = Advice(s, now: now)
        VStack(alignment: .leading, spacing: 0) {
            Text(now, format: .english.weekday(.wide).day().month(.wide)).font(.sofia(17)).foregroundStyle(Color.rose)
            Headline(advice.title, 92).foregroundStyle(Color.peach).padding(.top, 14)
            Text(message ?? advice.reason).font(.sofia(18)).foregroundStyle(message == nil ? Color.cream : Color.warning).fixedSize(horizontal: false, vertical: true).padding(.top, 16)
            VStack(spacing: 0) {
                signal("HRV", s?.recharge?.hrv, "ms", s?.history.compactMap(\.hrv) ?? [])
                signal("Resting heart", s?.recharge?.resting, "bpm", s?.history.compactMap(\.resting) ?? [], lowIsGood: true)
                signal("Sleep", s?.night?.asleep, "", s?.history.compactMap(\.asleep) ?? [])
            }
            .padding(.top, 16)
            if (s?.history.count ?? 0) > 7 { Text("The lighter part of each bar is your usual.").font(.sofia(15)).foregroundStyle(Color.rose).padding(.top, 2) }
            HStack(spacing: 22) {
                Stat("Steps", board.today(now).map { Show.number($0.steps) } ?? "–", size: 48)
                Stat("Burned", board.today(now).map { Show.number($0.calories) } ?? "–", "kcal", size: 48)
                Spacer(minLength: 0)
            }
            .padding(.top, 20)
            Spacer(minLength: 16)
            if let p = advice.plan {
                Button { plan(p.kind) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.name).font(.sofia(22, .heavy))
                            Text(p.about).font(.sofia(16))
                        }
                        Spacer()
                        Text("Start").font(.sofia(18, .heavy))
                    }
                    .foregroundStyle(Color.night).padding(.horizontal, 18).padding(.vertical, 15)
                    .background(Color.coral, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 10) {
                ForEach([Sport.run, .ride, .gym]) { sport in
                    Button { start(sport) } label: {
                        HStack(spacing: 8) { Image(systemName: sport.symbol).font(.system(size: 19, weight: .bold)); Text(sport.name).font(.sofia(18, .bold)) }
                            .foregroundStyle(Color.cream).frame(maxWidth: .infinity).frame(height: 58)
                            .background(Color.raised, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 12)
        }
        .foregroundStyle(Color.cream)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    /// Where the value stands against the usual ones.
    @ViewBuilder func signal(_ name: String, _ value: Int?, _ unit: String, _ past: [Int], lowIsGood: Bool = false) -> some View {
        let usual = Advice.Usual(past), v = value.flatMap { $0 > 0 ? $0 : nil }
        HStack(spacing: 12) {
            Text(name).font(.sofia(17)).frame(width: 108, alignment: .leading)
            GeometryReader { g in
                let low = Double(min(past.min() ?? 0, v ?? .max)), high = Double(max(past.max() ?? 1, v ?? 0)), span = max(1, high - low)
                let x = { (n: Int) -> CGFloat in g.size.width * (0.06 + 0.88 * (Double(n) - low) / span) }
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.raised).frame(height: 14)
                    if let u = usual {
                        Capsule().fill(Color(hex: 0x8a4a50)).frame(width: max(14, x(u.high) - x(u.low)), height: 14).offset(x: x(u.low))
                        if let v { Circle().fill((lowIsGood ? v > u.high : v < u.low) ? Color.coral : v < u.low || v > u.high ? Color.peach : Color.cream).stroke(Color.ground, lineWidth: 3).frame(width: 22, height: 22).offset(x: x(v) - 11) }
                    }
                }
                .frame(maxHeight: .infinity)
            }
            Text(v.map { unit.isEmpty ? Show.hours($0) : "\($0) \(unit)" } ?? "–").font(.sofia(17, .bold)).frame(width: 74, alignment: .trailing).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(height: 40)
    }
}

public struct SummaryFace: View {
    let workout: Workout, compare: String?, profile: Profile
    public init(_ workout: Workout, compare: String?, profile: Profile) { self.workout = workout; self.compare = compare; self.profile = profile }
    public var body: some View {
        let w = workout, road = w.sport.usesGPS
        VStack(alignment: .leading, spacing: 0) {
            Text("\(w.sport.name), \(w.start.formatted(.english.weekday(.wide).day().month(.wide).hour().minute()))").font(.sofia(17)).foregroundStyle(Color.rose).lineLimit(1).minimumScaleFactor(0.7)
            HStack(alignment: .bottom) {
                HStack(alignment: .lastTextBaseline, spacing: 5) {
                    Figure(road ? Show.km(w.meters / 1000) : String(Int(w.calories)), 92)
                    Text(road ? "km" : "kcal").font(.big(38)).padding(.vertical, -8)
                }
                .foregroundStyle(Color.peach)
                Spacer(minLength: 14)
                Stat("Time", Show.clock(w.seconds), size: 36)
                if road { if w.sport == .run { Stat("Pace", Show.pace(w.pace), size: 36).padding(.leading, 12) } else { Stat("Speed", String(format: "%.1f", w.kmh), size: 36).padding(.leading, 12) } }
            }
            .padding(.top, 20)
            if w.route.count > 2 { RouteShape(w.route).frame(height: 160).padding(.top, 14) }
            if let compare { Text(compare).font(.sofia(24, .heavy)).fixedSize(horizontal: false, vertical: true).padding(.top, 16) }
            HStack(spacing: 24) {
                if road { Stat("Burned", String(Int(w.calories)), "kcal", size: 36) }
                if w.average > 0 { Stat("Heart, average", String(w.average), "bpm", size: 36); Stat("Highest", String(w.maximum), size: 36) }
                if w.sport == .ride { Stat("Climb", String(Int(w.climb)), "m", size: 36) }
            }
            .padding(.top, 20)
            Text(w.isFromBand ? "Calories from your Polar band." : "Calories are an estimate. The band's own figure takes over after it syncs, if it recorded this workout.")
                .font(.sofia(14)).foregroundStyle(Color.rose).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            if w.splits.count > 0 { splits.padding(.top, 18) }
            if w.zones.reduce(0, +) > 30 { zones.padding(.top, 18) }
            if !w.laps.isEmpty { laps.padding(.top, 18) }
            if !w.sets.isEmpty { sets.padding(.top, 18) }
        }
        .foregroundStyle(Color.cream)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
    var splits: some View {
        let slow = workout.splits.map(\.seconds).max() ?? 1, fast = workout.splits.map(\.seconds).min() ?? 1
        return VStack(spacing: 4) {
            ForEach(Array(workout.splits.enumerated()), id: \.offset) { i, s in
                HStack(spacing: 10) {
                    Text(String(i + 1)).frame(width: 22, alignment: .leading)
                    GeometryReader { g in
                        Text(Show.pace(s.seconds)).foregroundStyle(Color.night).padding(.leading, 9)
                            .frame(width: g.size.width * (0.45 + 0.55 * (slow - s.seconds) / max(1, slow - fast)), height: 24, alignment: .leading)
                            .background(Zone.color(s.bpm > 0 ? profile.zone(s.bpm) : nil), in: RoundedRectangle(cornerRadius: 4))
                    }
                    .frame(height: 24)
                    if s.bpm > 0 { Text("\(s.bpm) bpm").frame(width: 68, alignment: .trailing) }
                }
                .font(.sofia(16, .bold))
            }
        }
    }
    var zones: some View {
        let all = max(1, workout.zones.reduce(0, +)), some = (0..<5).filter { workout.zones[$0] >= 30 }
        return VStack(alignment: .leading, spacing: 9) {
            GeometryReader { g in
                HStack(spacing: 2) { ForEach(some, id: \.self) { z in RoundedRectangle(cornerRadius: 4).fill(Zone.colors[z]).frame(width: max(4, (g.size.width - 8) * workout.zones[z] / all)) } }
            }
            .frame(height: 16)
            HStack {
                ForEach(some, id: \.self) { z in
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) { RoundedRectangle(cornerRadius: 3).fill(Zone.colors[z]).frame(width: 11, height: 11); Text("Zone \(z + 1)") }
                        Text(Show.clock(workout.zones[z])).font(.sofia(17, .bold))
                    }
                    if z != some.last { Spacer(minLength: 4) }
                }
            }
            .font(.sofia(14)).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
    var laps: some View {
        VStack(spacing: 0) {
            ForEach(Array(workout.laps.enumerated()), id: \.offset) { i, l in
                HStack { Text("Lap \(i + 1)"); Spacer(); Text("\(Show.km(l.meters / 1000)) km").foregroundStyle(Color.rose); Text(Show.clock(l.seconds)).frame(width: 76, alignment: .trailing) }.font(.sofia(17)).frame(height: 34)
            }
        }
    }
    var sets: some View {
        VStack(spacing: 0) {
            ForEach(Array(workout.sets.enumerated()), id: \.element.id) { i, s in
                HStack { Text(s.exercise.isEmpty ? "Set \(i + 1)" : s.exercise); Spacer(); Text(s.text) }.font(.sofia(17)).frame(height: 34)
            }
        }
    }
}

public struct TrendsFace: View {
    let board: Board, workouts: [Workout], open: (Workout) -> Void
    public init(_ board: Board, workouts: [Workout], open: @escaping (Workout) -> Void) { self.board = board; self.workouts = workouts; self.open = open }
    public var body: some View {
        let h = board.snapshot?.history ?? [], hrv = h.compactMap(\.hrv), rest = h.compactMap(\.resting), asleep = h.compactMap(\.asleep)
        let runs = workouts.filter { $0.sport == .run && $0.meters > 1500 }.suffix(20), load = board.snapshot?.load ?? []
        VStack(alignment: .leading, spacing: 0) {
            Headline("Trends", 72).foregroundStyle(Color.peach)
            if hrv.count > 2 { chart("HRV", "\(hrv.last!) ms", hrv.map { Double($0) }, .peach, Advice.Usual(hrv)) }
            if rest.count > 2 { chart("Resting heart", "\(rest.last!) bpm", rest.map { Double($0) }, .coral, Advice.Usual(rest)) }
            if asleep.count > 2 { chart("Sleep", Show.hours(asleep.last!), asleep.map { Double($0) }, .lagoon, Advice.Usual(asleep)) }
            if load.count > 6 { chart("Training load", String(Int(load.last!.load)), load.suffix(28).map(\.load), .amber, nil) }
            // Upside down, so that higher is faster.
            if runs.count > 2 { chart("Run pace, higher is faster", Show.pace(runs.last!.pace), runs.map { -($0.pace ?? 0) }, Color(hex: 0xf0675a), nil) }
            if hrv.count <= 2 && runs.count <= 2 { Text("Your nights and workouts collect here. Come back after a few days with the band.").font(.sofia(18)).padding(.top, 14) }
            Text("Workouts").font(.sofia(22, .heavy)).padding(.top, 30)
            if workouts.isEmpty { Text("None yet").font(.sofia(17)).foregroundStyle(Color.rose).padding(.top, 8) }
            ForEach(workouts.reversed()) { w in
                Button { open(w) } label: {
                    HStack(spacing: 14) {
                        Image(systemName: w.sport.symbol).font(.system(size: 19, weight: .bold)).foregroundStyle(WeekTile.color(w.sport)).frame(width: 30)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(w.sport.usesGPS ? "\(w.sport.name) \(Show.km(w.meters / 1000)) km" : w.sport.name).font(.sofia(18, .bold))
                            Text(w.start, format: .english.weekday().day().month()).font(.sofia(15)).foregroundStyle(Color.rose)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) { Text(Show.clock(w.seconds)).font(.sofia(18, .bold)); Text("\(Int(w.calories)) kcal").font(.sofia(15)).foregroundStyle(Color.rose) }
                    }
                    .frame(height: 62).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundStyle(Color.cream)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
    func chart(_ name: String, _ value: String, _ values: [Double], _ color: Color, _ usual: Advice.Usual?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .lastTextBaseline) { Text(name).font(.sofia(19, .bold)); Spacer(); Figure(value, 34) }
            LineChart(values, color: color, usual: usual, dot: true).frame(height: 70)
        }
        .padding(.top, 26)
    }
}
