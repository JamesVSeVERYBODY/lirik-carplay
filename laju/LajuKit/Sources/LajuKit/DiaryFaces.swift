import SwiftUI

/// What a tap in the diary opens.
public enum Detail: Equatable, Identifiable {
    case sleep(String), recovery(String)
    public var id: String { switch self { case .sleep(let d): "sleep" + d; case .recovery(let d): "recovery" + d } }
}

// MARK: Small parts

struct Part<Content: View>: View {
    let name: String, note: String?
    @ViewBuilder var content: Content
    init(_ name: String, _ note: String? = nil, @ViewBuilder content: () -> Content) { self.name = name; self.note = note; self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(name).font(.sofia(22, .heavy)).accessibilityAddTraits(.isHeader)
                Spacer()
                if let note { Text(note).font(.sofia(16)).foregroundStyle(Color.rose).lineLimit(1) }
            }
            content.padding(.top, 14)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(.top, 30)
    }
}

/// One line, cut into colors, with a word and a value for each.
struct SplitBar: View {
    struct Piece { var name: String, value: Int, color: Color }
    let pieces: [Piece], text: (Int) -> String
    init(_ pieces: [Piece], text: @escaping (Int) -> String = { Show.short($0) }) { self.pieces = pieces.filter { $0.value > 0 }; self.text = text }
    var body: some View {
        let all = max(1, pieces.map(\.value).reduce(0, +))
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { g in
                let room = g.size.width - CGFloat(max(0, pieces.count - 1)) * 2
                HStack(spacing: 2) { ForEach(pieces, id: \.name) { p in RoundedRectangle(cornerRadius: 4).fill(p.color).frame(width: max(3, room * CGFloat(p.value) / CGFloat(all))) } }
            }
            .frame(height: 16).clipped()
            HStack(alignment: .top, spacing: 4) {
                ForEach(pieces, id: \.name) { p in
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) { RoundedRectangle(cornerRadius: 3).fill(p.color).frame(width: 11, height: 11); Text(p.name) }
                        Text(text(p.value)).font(.sofia(17, .bold))
                    }
                    if p.name != pieces.last?.name { Spacer(minLength: 2) }
                }
            }
            .font(.sofia(14)).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

/// The heart rate through the day, or through a workout. A blank stays a blank.
struct PulseChart: View {
    let values: [Int], color: Color
    init(_ values: [Int], color: Color = .coral) { self.values = values; self.color = color }
    var body: some View {
        Canvas { context, size in
            let known = values.filter { $0 > 0 }
            guard known.count > 1, let low = known.min(), let high = known.max() else { return }
            let span = Double(max(10, high - low))
            func at(_ i: Int) -> CGPoint { CGPoint(x: CGFloat(i) / CGFloat(max(1, values.count - 1)) * size.width, y: 3 + (size.height - 6) * (1 - CGFloat(Double(values[i] - low) / span))) }
            var line = Path(), last = -10
            for i in values.indices where values[i] > 0 {
                if i - last <= 3 { line.addLine(to: at(i)) } else { line.move(to: at(i)) }
                last = i
            }
            context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        }
        .accessibilityLabel("Heart rate, from \(values.filter { $0 > 0 }.min() ?? 0) to \(values.max() ?? 0)")
    }
}

/// How awake you are likely to be, a bar for each hour. The hour of now stands out.
struct EnergyBars: View {
    let energy: DiaryDay.Energy, now: Date
    static let names = ["", "Very low", "Low", "Fair", "High", "Very high"]
    static let colors: [Color] = [.raised, Color(hex: 0x8a4a50), Color(hex: 0xb8605f), .coral, .peach, .amber]
    private func isNow(_ h: DiaryDay.Energy.Hour) -> Bool { now >= h.start && now < h.start.addingTimeInterval(3600) }
    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { g in
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(Array(energy.hours.enumerated()), id: \.offset) { _, h in
                        VStack(spacing: 4) {
                            Spacer(minLength: 0)
                            if isNow(h) { Circle().fill(Color.cream).frame(width: 7, height: 7) }
                            RoundedRectangle(cornerRadius: 4).fill(Self.colors[h.level]).frame(height: max(6, (g.size.height - 14) * CGFloat(h.level) / 5))
                        }
                    }
                }
            }
            HStack {
                if let a = energy.hours.first?.start { Text(a, format: .english.hour().minute()) }
                Spacer()
                if let b = energy.hours.last?.start { Text(b.addingTimeInterval(3600), format: .english.hour().minute()) }
            }
            .font(.sofia(14)).foregroundStyle(Color.rose)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Energy for each hour of the day")
    }
    func level(_ now: Date) -> Int? { energy.hours.first { isNow($0) }?.level }
}

struct Bars: View {
    let values: [Double], color: Color, goal: Double?
    init(_ values: [Double], color: Color, goal: Double? = nil) { self.values = values; self.color = color; self.goal = goal }
    var body: some View {
        Canvas { context, size in
            guard !values.isEmpty else { return }
            let top = max(1, max(values.max() ?? 1, goal ?? 0)), step = size.width / CGFloat(values.count), w = max(1, step - (values.count > 60 ? 0.5 : 2.5))
            for (i, v) in values.enumerated() where v > 0 {
                let h = max(2, size.height * CGFloat(v / top))
                context.fill(Path(roundedRect: CGRect(x: CGFloat(i) * step, y: size.height - h, width: w, height: h), cornerRadius: min(4, w / 2)), with: .color(color))
            }
            if let goal {
                var line = Path()
                line.move(to: CGPoint(x: 0, y: size.height * (1 - goal / top))); line.addLine(to: CGPoint(x: size.width, y: size.height * (1 - goal / top)))
                context.stroke(line, with: .color(.cream), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
            }
        }
    }
}

struct Fact: View {
    let name: String, value: String, about: String?
    init(_ name: String, _ value: String, _ about: String? = nil) { self.name = name; self.value = value; self.about = about }
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                if let about { Text(about).font(.sofia(15)).foregroundStyle(Color.rose).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 12)
            Text(value).font(.sofia(18, .heavy)).multilineTextAlignment(.trailing)
        }
        .font(.sofia(18)).padding(.vertical, 10)
    }
}

/// A row that opens a workout.
struct SessionRow: View {
    let workout: Workout, showsDay: Bool, open: (Workout) -> Void
    var body: some View {
        let w = workout, far = w.sport.usesGPS && w.meters > 0
        let style: Date.FormatStyle = showsDay ? Date.FormatStyle.english.weekday().day().month() : Date.FormatStyle.english.hour().minute()
        Button { open(w) } label: {
            HStack(spacing: 14) {
                Image(systemName: w.sport.symbol).font(.system(size: 19, weight: .bold)).foregroundStyle(WeekTile.color(w.sport)).frame(width: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(far ? "\(w.name) \(Show.km(w.meters / 1000)) km" : w.name).font(.sofia(18, .bold)).lineLimit(1)
                    Text(w.start, format: style).font(.sofia(15)).foregroundStyle(Color.rose)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) { Text(Show.clock(w.seconds)).font(.sofia(18, .bold)); Text("\(Int(w.calories)) kcal").font(.sofia(15)).foregroundStyle(Color.rose) }
            }
            .frame(height: 62).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct Arrow: View {
    let symbol: String, name: String, isOff: Bool, action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 18, weight: .heavy)).frame(width: 44, height: 44).background(Color.raised, in: Circle()).contentShape(Circle())
        }
        .buttonStyle(.plain).disabled(isOff).opacity(isOff ? 0.35 : 1).accessibilityLabel(name)
    }
}

// MARK: Today, the rest of it

/// Under the advice: how the day will feel, and when to go to bed.
public struct AheadFace: View {
    let diary: Diary, now: Date
    public init(_ diary: Diary, now: Date) { self.diary = diary; self.now = now }
    public static func hasAny(_ d: Diary, _ now: Date) -> Bool { d.days[Day.key(now)]?.energy != nil || d.bedtime(now) != nil || d.load(now) != nil }
    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let e = diary.days[Day.key(now)]?.energy {
                let bars = EnergyBars(energy: e, now: now)
                Part("Energy", bars.level(now).map { "Now " + EnergyBars.names[$0].lowercased() }) { bars.frame(height: 96) }
            }
            if let b = diary.bedtime(now) {
                Part("Tonight") {
                    HStack(alignment: .lastTextBaseline, spacing: 10) {
                        Figure(b.start.formatted(.english.hour().minute()), 60).foregroundStyle(Color.lagoon)
                        Text("to bed, up at \(b.end.formatted(.english.hour().minute()))").font(.sofia(18, .bold))
                    }
                    if !b.isSure { Text("A first guess. It gets better when you sleep at regular times.").font(.sofia(15)).foregroundStyle(Color.rose).fixedSize(horizontal: false, vertical: true).padding(.top, 12) }
                }
            }
            if let l = diary.load(now), l.strain ?? 0 > 0 {
                Part("Training", l.name) { Text(l.about).font(.sofia(18)).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .foregroundStyle(Color.cream)
    }
}

// MARK: The diary

public struct DiaryFace: View {
    let day: Date, now: Date, diary: Diary, goals: Goals, sessions: [Workout]
    let go: (Date) -> Void, open: (Workout) -> Void, detail: (Detail) -> Void
    public init(day: Date, now: Date, diary: Diary, goals: Goals, sessions: [Workout], go: @escaping (Date) -> Void, open: @escaping (Workout) -> Void, detail: @escaping (Detail) -> Void) {
        self.day = day; self.now = now; self.diary = diary; self.goals = goals; self.sessions = sessions; self.go = go; self.open = open; self.detail = detail
    }
    private var key: String { Day.key(day) }
    private var isToday: Bool { key == Day.key(now) }
    public var body: some View {
        let d = diary.days[key] ?? DiaryDay(day: key), done = sessions.filter { Day.key($0.start) == key }
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(isToday ? "Today" : day.formatted(.english.weekday(.wide))).font(.sofia(26, .heavy)).foregroundStyle(Color.peach)
                    Text(day, format: .english.day().month(.wide).year()).font(.sofia(16)).foregroundStyle(Color.rose)
                }
                Spacer()
                Arrow(symbol: "chevron.left", name: "Day before", isOff: false) { go(Day.before(day, days: 1)) }
                Arrow(symbol: "chevron.right", name: "Next day", isOff: isToday) { go(Day.before(day, days: -1)) }
            }
            week.padding(.top, 18)
            moves(d).padding(.top, 28)
            if let s = d.sleep { night(s) }
            if let r = d.recharge { recovery(r) }
            if let p = d.pulse { heart(p) }
            if let e = d.energy, !isToday { Part("Energy", e.name.isEmpty ? nil : e.name) { EnergyBars(energy: e, now: now).frame(height: 84) } }
            if !done.isEmpty { Part("Workouts") { VStack(spacing: 0) { ForEach(done) { SessionRow(workout: $0, showsDay: false, open: open) } } } }
            if d.steps == nil && d.sleep == nil && d.pulse == nil && done.isEmpty {
                Text(isToday ? "Nothing yet. The band sends its figures through Polar Flow." : "Nothing from this day.").font(.sofia(18)).padding(.top, 26)
            }
        }
        .foregroundStyle(Color.cream)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
    /// The seven days that end a week with this one in it, as high as the steps.
    private var week: some View {
        let back = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: day), to: Calendar.current.startOfDay(for: now)).day ?? 0
        let first = Day.before(now, days: back / 7 * 7 + 6)
        return HStack(alignment: .bottom, spacing: 6) {
            ForEach(0..<7, id: \.self) { i in
                let date = Day.before(first, days: -i), k = Day.key(date), steps = diary.days[k]?.steps ?? 0
                Button { go(date) } label: {
                    VStack(spacing: 6) {
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 8).fill(Color.raised)
                            RoundedRectangle(cornerRadius: 8).fill(k == key ? Color.peach : Color(hex: 0x9c5a55)).frame(height: steps == 0 ? 0 : max(6, 46 * min(1, CGFloat(steps) / CGFloat(max(1, goals.steps)))))
                        }
                        .frame(height: 46)
                        Text(date, format: .english.weekday(.narrow)).font(.sofia(15, k == key ? .heavy : .semibold)).foregroundStyle(k == key ? Color.peach : Color.rose)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(date.formatted(.english.weekday(.wide).day())), \(steps) steps")
            }
        }
    }
    @ViewBuilder private func moves(_ d: DiaryDay) -> some View {
        if let steps = d.steps {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .lastTextBaseline, spacing: 8) {
                    Figure(Show.number(steps), 92).foregroundStyle(Color.peach)
                    Text("steps").font(.sofia(20, .heavy))
                    Spacer(minLength: 0)
                }
                if let h = d.hours { HourBars(h, now: isToday ? Calendar.current.component(.hour, from: now) : 23, ink: .peach, dim: .raised).frame(height: 40).padding(.top, 18) }
                HStack(alignment: .top) {
                    Stat("Burned", d.calories.map { Show.number($0) } ?? "–", "kcal", size: 38)
                    if let m = d.activeMinutes { Spacer(minLength: 8); Stat("Active", Show.short(m), size: 38) }
                    if let m = d.meters, m > 0 { Spacer(minLength: 8); Stat("Distance", String(format: "%.1f", m / 1000), "km", size: 38) }
                }
                .padding(.top, 20)
                if let g = d.goal, g > 0 {
                    HStack { Text("Polar's goal for the day"); Spacer(); Text("\(Int(g))%").font(.sofia(17, .heavy)) }.font(.sofia(17)).padding(.top, 20)
                    Meter(g / 100, ink: g >= 100 ? .amber : .coral, dim: .raised).frame(height: 12).padding(.top, 9)
                }
                if let z = d.zones, z.dropFirst().reduce(0, +) > 0 {
                    SplitBar([.init(name: "Light", value: z[1], color: Zone.colors[1]), .init(name: "Medium", value: z[2], color: Zone.colors[2]), .init(name: "Hard", value: z[3], color: Zone.colors[3])]).padding(.top, 20)
                }
                if let s = d.stamps { Text("Sat still for a long time \(s.count == 1 ? "once" : "\(s.count) times"), at \(s.prefix(4).joined(separator: ", ")).").font(.sofia(15)).foregroundStyle(Color.rose).fixedSize(horizontal: false, vertical: true).padding(.top, 14) }
            }
        }
    }
    private func night(_ s: DiaryDay.Sleep) -> some View {
        Button { detail(.sleep(key)) } label: {
            Part("Sleep", "Details") {
                HStack(alignment: .bottom) {
                    Figure(Show.hours(s.night.asleep), 54)
                    Spacer()
                    if s.night.score > 0 { Stat("Score", String(s.night.score), size: 34) }
                }
                NightChart(s.night.parts).frame(height: 52).padding(.top, 16)
                HStack { Text(s.night.start); Spacer(); Text(s.night.end) }.font(.sofia(14)).foregroundStyle(Color.rose).padding(.top, 6)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
    private func recovery(_ r: DiaryDay.Recharge) -> some View {
        Button { detail(.recovery(key)) } label: {
            Part("Recovery", "Details") {
                HStack(alignment: .bottom) {
                    Figure(r.name, 54)
                    Spacer()
                    Stat("HRV", r.hrv > 0 ? String(r.hrv) : "–", "ms", size: 34)
                    Stat("Resting", r.resting > 0 ? String(r.resting) : "–", size: 34).padding(.leading, 14)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
    private func heart(_ p: [Int]) -> some View {
        let known = p.filter { $0 > 0 }
        return Part("Heart", "\(known.min() ?? 0) to \(known.max() ?? 0) bpm") {
            PulseChart(p).frame(height: 76)
            HStack { Text("00:00"); Spacer(); Text("12:00"); Spacer(); Text("24:00") }.font(.sofia(14)).foregroundStyle(Color.rose).padding(.top, 6)
        }
    }
}

// MARK: The night

public struct SleepFace: View {
    let day: DiaryDay, past: [DiaryDay], bed: DiaryDay.Bed?
    public init(_ day: DiaryDay, past: [DiaryDay], bed: DiaryDay.Bed?) { self.day = day; self.past = past; self.bed = bed }
    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Day.date(day.day).map { "Night to " + $0.formatted(.english.weekday(.wide).day().month(.wide)) } ?? "").font(.sofia(17)).foregroundStyle(Color.rose)
            if let s = day.sleep {
                HStack(alignment: .bottom) {
                    Figure(Show.hours(s.night.asleep), 86).foregroundStyle(Color.peach)
                    Spacer()
                    if s.night.score > 0 { Stat("Score", String(s.night.score), size: 44) }
                }
                .padding(.top, 22)
                NightChart(s.night.parts, bar: 11).frame(height: 96).padding(.top, 24)
                HStack { Text(s.night.start); Spacer(); Text(s.night.end) }.font(.sofia(15)).foregroundStyle(Color.rose).padding(.top, 8)
                SplitBar([.init(name: "Deep", value: s.deep, color: NightChart.colors[3]), .init(name: "Light", value: s.light, color: NightChart.colors[2]),
                          .init(name: "REM", value: s.rem, color: NightChart.colors[1]), .init(name: "Awake", value: s.awake, color: NightChart.colors[0])]).padding(.top, 20)
                if s.amount != nil || s.solid != nil { Part("What makes the score") { VStack(spacing: 14) { score("Long enough", s.amount); score("Unbroken", s.solid); score("Deep and REM", s.regeneration) } } }
                Part("The night") {
                    VStack(spacing: 0) {
                        if let g = s.goal { Fact("Your sleep goal", Show.hours(g), s.night.asleep >= g ? "Reached" : "\(Show.short(g - s.night.asleep)) short") }
                        if let c = s.cycles { Fact("Sleep cycles", String(c), "Most people have four to six") }
                        if let c = s.continuity { Fact("Continuity", String(format: "%.1f of 5", c), "How little your sleep was broken up") }
                        if let c = s.charge { Fact("Against your usual", ["", "Much below", "Below", "As usual", "Above", "Much above"][min(5, max(0, c))]) }
                        if let b = bed { Fact("Best time to sleep", "\(b.start.formatted(.english.hour().minute())) to \(b.end.formatted(.english.hour().minute()))", b.isSure ? nil : "A first guess") }
                        if let t = day.skin { Fact("Skin temperature", String(format: "%+.1f °C", t), "Against your usual") }
                    }
                }
                if let p = s.pulse { Part("Heart rate", "\(p.min() ?? 0) to \(p.max() ?? 0) bpm") { PulseChart(p).frame(height: 70) } }
            }
            let all = past.map { Double($0.sleep?.night.asleep ?? 0) / 60 }
            if all.filter({ $0 > 0 }).count > 2 { Part("Last four weeks", "Hours") { Bars(all, color: .lagoon, goal: day.sleep?.goal.map { Double($0) / 60 }).frame(height: 80) } }
        }
        .foregroundStyle(Color.cream)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
    @ViewBuilder private func score(_ name: String, _ value: Double?) -> some View {
        if let value {
            VStack(spacing: 8) {
                HStack { Text(name); Spacer(); Text(String(Int(value))).font(.sofia(17, .heavy)) }.font(.sofia(17))
                Meter(value / 100, ink: value >= 80 ? .peach : .coral, dim: .raised).frame(height: 12)
            }
        }
    }
}

public struct RecoveryFace: View {
    let day: DiaryDay, past: [DiaryDay]
    public init(_ day: DiaryDay, past: [DiaryDay]) { self.day = day; self.past = past }
    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Day.date(day.day).map { "Recovery on " + $0.formatted(.english.weekday(.wide).day().month(.wide)) } ?? "").font(.sofia(17)).foregroundStyle(Color.rose)
            if let r = day.recharge {
                Figure(r.name, 86).foregroundStyle(Color.peach).padding(.top, 22)
                if let ans = r.ans {
                    Part("Calm nerves", r.ansName) {
                        scale(ans)
                        HStack { Text("-10"); Spacer(); Text("Usual"); Spacer(); Text("+10") }.font(.sofia(14)).foregroundStyle(Color.rose).padding(.top, 6)
                        Text("How far your body wound down in the first four hours of sleep. Polar calls it ANS charge.").font(.sofia(15)).foregroundStyle(Color.rose).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
                    }
                }
                Part("In the first hours") {
                    VStack(spacing: 0) {
                        Fact("Heart rate variability", r.hrv > 0 ? "\(r.hrv) ms" : "–", usual(\.hrv, "ms"))
                        Fact("Heart rate", r.resting > 0 ? "\(r.resting) bpm" : "–", usual(\.resting, "bpm"))
                        if let b = r.breathing { Fact("Breathing", String(format: "%.1f a minute", b)) }
                        if let o = day.oxygen { Fact("Blood oxygen", "\(o)%") }
                    }
                }
                if let l = r.hrvLine { Part("HRV through the night") { LineChart(l, color: .peach).frame(height: 70) } }
                if let l = r.breathLine { Part("Breathing through the night") { LineChart(l, color: .lagoon).frame(height: 70) } }
            }
            let hrv = past.compactMap { $0.recharge?.hrv }.filter { $0 > 0 }
            if hrv.count > 2 { Part("HRV, last four weeks") { LineChart(hrv.map { Double($0) }, color: .peach, usual: Advice.Usual(hrv), dot: true).frame(height: 80) } }
        }
        .foregroundStyle(Color.cream)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
    private func usual(_ path: KeyPath<DiaryDay.Recharge, Int>, _ unit: String) -> String? {
        Advice.Usual(past.compactMap { $0.recharge?[keyPath: path] }.filter { $0 > 0 }).map { "Usually \($0.low) to \($0.high) \(unit)" }
    }
    private func scale(_ value: Double) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.raised).frame(height: 14)
                Capsule().fill(Color(hex: 0x8a4a50)).frame(width: g.size.width * 0.2, height: 14).offset(x: g.size.width * 0.4)
                Circle().fill(value < -2 ? Color.coral : Color.peach).stroke(Color.ground, lineWidth: 3).frame(width: 24, height: 24).offset(x: g.size.width * CGFloat(min(1, max(0, (value + 10) / 20))) - 12)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 26)
        .accessibilityElement(children: .ignore).accessibilityLabel(String(format: "%+.1f", value))
    }
}

// MARK: Training

public struct TrainingFace: View {
    let month: Date, now: Date, diary: Diary, sessions: [Workout]
    let go: (Date) -> Void, open: (Workout) -> Void
    public init(month: Date, now: Date, diary: Diary, sessions: [Workout], go: @escaping (Date) -> Void, open: @escaping (Workout) -> Void) {
        self.month = month; self.now = now; self.diary = diary; self.sessions = sessions; self.go = go; self.open = open
    }
    private var calendar: Calendar { var c = Calendar.current; c.firstWeekday = 2; return c }
    public var body: some View {
        let mine = sessions.filter { calendar.isDate($0.start, equalTo: month, toGranularity: .month) }, best = Best.all(sessions)
        VStack(alignment: .leading, spacing: 0) {
            Headline("Training", 72).foregroundStyle(Color.peach)
            HStack(spacing: 10) {
                Text(month, format: .english.month(.wide).year()).font(.sofia(22, .heavy))
                Spacer()
                Arrow(symbol: "chevron.left", name: "Month before", isOff: false) { move(-1) }
                Arrow(symbol: "chevron.right", name: "Next month", isOff: calendar.isDate(month, equalTo: now, toGranularity: .month)) { move(1) }
            }
            .padding(.top, 14)
            grid(mine).padding(.top, 14)
            totals(Totals(mine)).padding(.top, 22)
            if let l = diary.load(now) { load(l) }
            if !best.isEmpty {
                Part("Your best") {
                    VStack(spacing: 0) {
                        ForEach(best) { b in
                            Button { if let w = sessions.first(where: { $0.id == b.workout }) { open(w) } } label: { Fact(b.name, b.value, b.date.formatted(.english.day().month().year())).contentShape(Rectangle()) }.buttonStyle(.plain)
                        }
                    }
                }
            }
            if let b = diary.body, b.vo2 != nil || b.maximum != nil {
                Part("Fitness", "From Polar") {
                    VStack(spacing: 0) {
                        if let v = b.vo2 { Fact("VO2 max", String(v), "How much oxygen you can use") }
                        if let v = sessions.last(where: { $0.band?.index != nil })?.band?.index { Fact("Running index", String(v), "Your last run with the band") }
                        if let v = b.maximum { Fact("Highest heart rate", "\(v) bpm") }
                        if let v = b.resting { Fact("Resting heart rate", "\(v) bpm") }
                    }
                }
            }
            Part(mine.isEmpty ? "Workouts" : "Workouts this month") {
                if mine.isEmpty { Text("None in this month.").font(.sofia(17)).foregroundStyle(Color.rose) }
                VStack(spacing: 0) { ForEach(mine.reversed()) { SessionRow(workout: $0, showsDay: true, open: open) } }
            }
        }
        .foregroundStyle(Color.cream)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
    private func move(_ n: Int) { if let m = calendar.date(byAdding: .month, value: n, to: month) { go(m) } }
    private func grid(_ mine: [Workout]) -> some View {
        let first = calendar.dateInterval(of: .month, for: month)?.start ?? month, count = calendar.range(of: .day, in: .month, for: month)?.count ?? 30
        let blank = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        let byDay = Dictionary(grouping: mine) { calendar.component(.day, from: $0.start) }, today = calendar.isDate(month, equalTo: now, toGranularity: .month) ? calendar.component(.day, from: now) : 0
        return VStack(spacing: 5) {
            HStack(spacing: 5) { ForEach(Array(["M", "T", "W", "T", "F", "S", "S"].enumerated()), id: \.offset) { Text($0.element).font(.sofia(14)).foregroundStyle(Color.rose).frame(maxWidth: .infinity) } }
            ForEach(0..<((blank + count + 6) / 7), id: \.self) { row in
                HStack(spacing: 5) {
                    ForEach(0..<7, id: \.self) { column in
                        let n = row * 7 + column - blank + 1
                        if n < 1 || n > count { Color.clear.frame(maxWidth: .infinity).frame(height: 40) }
                        else { cell(n, byDay[n] ?? [], isToday: n == today) }
                    }
                }
            }
        }
    }
    @ViewBuilder private func cell(_ n: Int, _ done: [Workout], isToday: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let face = Text(String(n)).font(.sofia(16, done.isEmpty ? .semibold : .heavy))
            .foregroundStyle(done.isEmpty ? Color.rose : Color.night)
            .frame(maxWidth: .infinity).frame(height: 40)
            .background { if let w = done.first { shape.fill(WeekTile.color(w.sport)) } else { shape.fill(Color.raised) } }
            .overlay(alignment: .bottomTrailing) { if done.count > 1 { Circle().fill(WeekTile.color(done[1].sport)).stroke(Color.ground, lineWidth: 2).frame(width: 14, height: 14).offset(x: 3, y: 3) } }
            .overlay { if isToday { shape.strokeBorder(Color.cream, lineWidth: 2) } }
        if let w = done.last { Button { open(w) } label: { face }.buttonStyle(.plain).accessibilityLabel("\(n), \(done.map(\.name).joined(separator: " and "))") } else { face }
    }
    private func totals(_ t: Totals) -> some View {
        HStack(alignment: .top) {
            Stat(t.count == 1 ? "Workout" : "Workouts", String(t.count), size: 42)
            Spacer(minLength: 8)
            Stat("Time", Show.short(Int(t.seconds / 60)), size: 42)
            Spacer(minLength: 8)
            Stat("Distance", String(format: t.meters < 100_000 ? "%.1f" : "%.0f", t.meters / 1000), "km", size: 42)
            Spacer(minLength: 8)
            Stat("Burned", Show.number(Int(t.calories)), size: 42)
        }
    }
    private func load(_ l: DiaryDay.Load) -> some View {
        let days = diary.last(28, until: now).map { $0.load?.load ?? 0 }
        return Part("Training load", l.name) {
            Text(l.about).font(.sofia(17)).fixedSize(horizontal: false, vertical: true)
            if let s = l.strain, let t = l.tolerance, t > 0 {
                let top = max(s, t)
                VStack(spacing: 14) {
                    line("Last 7 days", s, top, s > t * 1.3 ? .coral : .amber)
                    line("Used to, last 28 days", t, top, Color(hex: 0x9c5a55))
                }
                .padding(.top, 18)
            }
            if days.contains(where: { $0 > 0 }) {
                Bars(days, color: .amber).frame(height: 70).padding(.top, 22)
                HStack { Text("4 weeks ago"); Spacer(); Text("Today") }.font(.sofia(14)).foregroundStyle(Color.rose).padding(.top, 6)
            }
        }
    }
    private func line(_ name: String, _ value: Double, _ top: Double, _ color: Color) -> some View {
        VStack(spacing: 8) {
            HStack { Text(name); Spacer(); Text(String(Int(value.rounded()))).font(.sofia(17, .heavy)) }.font(.sofia(17))
            Meter(value / max(1, top), ink: color, dim: .raised).frame(height: 14)
        }
    }
}

// MARK: Something to share

/// A picture of a workout, 4 to 5.
public struct ShareFace: View {
    let workout: Workout
    public init(_ workout: Workout) { self.workout = workout }
    public var body: some View {
        let w = workout, far = w.sport.usesGPS && w.meters > 0
        VStack(alignment: .leading, spacing: 0) {
            HStack { Text(w.name); Spacer(); Text(w.start, format: .english.day().month(.wide)) }.font(.sofia(17, .bold))
            if w.route.count > 2 { RouteShape(w.route, width: 8).frame(maxHeight: .infinity).padding(.vertical, 16) }
            else if let p = w.pulse { Spacer(); PulseChart(p, color: .night).frame(height: 110); Spacer() }
            else { Spacer(); Image(systemName: w.sport.symbol).font(.system(size: 110, weight: .bold)); Spacer() }
            HStack(alignment: .lastTextBaseline, spacing: 6) {
                Figure(far ? Show.km(w.meters / 1000) : Show.short(Int(w.seconds / 60)), 118)
                if far { Text("km").font(.big(44)).padding(.vertical, -8) }
            }
            HStack(alignment: .top) {
                if far { Stat("Time", Show.clock(w.seconds), size: 34); Spacer(); if w.sport.measure == .speed { Stat("Speed", String(format: "%.1f", w.kmh), size: 34) } else { Stat("Pace", Show.pace(w.pace), size: 34) }; Spacer() }
                Stat("Burned", String(Int(w.calories)), "kcal", size: 34)
                if w.average > 0 { Spacer(); Stat("Heart", String(w.average), size: 34) }
                if !w.sets.isEmpty { Spacer(); Stat("Sets", String(w.sets.count), size: 34) }
            }
            .padding(.top, 24)
        }
        .foregroundStyle(w.route.count > 2 ? Color.cream : Color.night)
        .padding(26)
        .frame(width: 360, height: 450)
        .background(w.route.count > 2 ? Color.ground : WeekTile.color(w.sport))
    }
}
