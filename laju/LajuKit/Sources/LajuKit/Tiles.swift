import SwiftUI
import WidgetKit

/// The room every small widget has: everything starts at the top left.
struct Tile<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(15)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// On a tinted or clear Home Screen iOS takes the colors away, and dark letters would be lost.
struct Inked: ViewModifier {
    @Environment(\.widgetRenderingMode) private var mode
    let color: Color
    func body(content: Content) -> some View { content.foregroundStyle(mode == .fullColor ? color : Color.white) }
}
extension View { func inked(_ color: Color) -> some View { modifier(Inked(color: color)) } }

func empty(_ board: Board) -> String { board.isConnected ? "Sync your band in Polar Flow" : "Open Laju to connect Polar" }

public struct StepsTile: View {
    let board: Board, now: Date
    public init(_ board: Board, now: Date) { self.board = board; self.now = now }
    static let soft = Color(hex: 0x6b3420)
    public var body: some View {
        let day = board.today(now), hour = Calendar.current.component(.hour, from: now)
        Tile {
            Caption("Steps").inked(Self.soft)
            Figure(day.map { Show.number($0.steps) } ?? "–", 56).inked(.night).padding(.top, 13)
            if let day {
                let left = board.goals.steps - day.steps
                Text(board.old(now).map { "From \($0)" } ?? (left > 0 ? "\(Show.number(left)) to go" : "Goal reached"))
                    .font(.sofia(14)).inked(Self.soft).lineLimit(1).padding(.top, 9)
                Spacer(minLength: 6)
                if day.hours.isEmpty { Meter(Double(day.steps) / Double(max(1, board.goals.steps)), ink: .night, dim: Color(hex: 0xe0a27c)).frame(height: 10) }
                else { HourBars(day.hours, now: hour, ink: .night, dim: Color(hex: 0xe0a27c)).frame(maxHeight: 34) }
            } else {
                Spacer(minLength: 0)
                Text(empty(board)).font(.sofia(14, .bold)).inked(Self.soft).lineLimit(3)
            }
        }
    }
    public static var background: some View { Color.peach }
}

public struct BurnTile: View {
    let board: Board, now: Date
    public init(_ board: Board, now: Date) { self.board = board; self.now = now }
    var day: Snapshot.Today? { board.today(now) }
    var part: Double { min(1, Double(day?.calories ?? 0) / Double(max(1, board.goals.calories))) }
    public var body: some View {
        // The letters change color where the fill has reached them.
        ZStack {
            words(.rose, .cream).mask { level(under: false) }
            words(.night, .night).mask { level(under: true) }.accessibilityHidden(true)
        }
    }
    func words(_ soft: Color, _ strong: Color) -> some View {
        Tile {
            Caption("Burned, kcal").inked(soft)
            Spacer(minLength: 0)
            Figure(day.map { Show.number($0.calories) } ?? "–", 56).inked(strong)
            Text(day.map { d in board.old(now).map { "From \($0)" } ?? "\(Show.number(d.active)) from moving" } ?? empty(board))
                .font(.sofia(14, .bold)).inked(soft).lineLimit(day == nil ? 3 : 1).padding(.top, 9)
        }
    }
    func level(under: Bool) -> some View {
        GeometryReader { g in
            VStack(spacing: 0) {
                Color.black.opacity(under ? 0 : 1)
                Color.black.opacity(under ? 1 : 0).frame(height: g.size.height * part)
            }
        }
    }
    /// The tile fills up as the day burns.
    public var background: some View {
        GeometryReader { g in
            VStack(spacing: 0) { Color.ground; Color.coral.frame(height: g.size.height * part) }
        }
    }
}

public struct SleepTile: View {
    let board: Board, now: Date
    public init(_ board: Board, now: Date) { self.board = board; self.now = now }
    public var body: some View {
        Tile {
            if let night = board.snapshot?.night, night.day == Day.key(now) || night.day == Day.key(Day.before(now, days: 1)) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 0) {
                        Caption(night.day == Day.key(now) ? "Sleep" : "Sleep, the night before").inked(.rose)
                        Figure(Show.hours(night.asleep), 46).inked(.cream).padding(.top, 11)
                    }
                    Spacer(minLength: 8)
                    fact("Score", night.score > 0 ? String(night.score) : "–")
                    if let r = board.snapshot?.recharge, r.day == night.day { fact("Recovery", r.name).padding(.leading, 18) }
                }
                Spacer(minLength: 8)
                NightChart(night.parts).frame(maxHeight: 44)
                HStack { Text(night.start); Spacer(); Text(night.end) }.font(.sofia(13)).inked(.rose).padding(.top, 5)
            } else {
                Caption("Sleep").inked(.rose)
                Spacer(minLength: 0)
                Headline(board.isConnected ? "Still adding up\nyour night" : "Not connected yet", 38).inked(.cream)
                Text(empty(board)).font(.sofia(14, .bold)).inked(.rose).padding(.top, 6)
            }
        }
        .padding(.bottom, -3)
    }
    func fact(_ name: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Caption(name, 14).inked(.rose)
            Text(value).font(.sofia(19, .heavy)).inked(.cream).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

public struct StartTile: View {
    let board: Board
    public init(_ board: Board) { self.board = board }
    public var body: some View {
        if let a = board.active { running(a) } else {
            HStack(spacing: 8) {
                door(.run, .coral)
                door(.gym, .amber)
                VStack(spacing: 8) {
                    small(Address.start(.ride)) { VStack(spacing: 2) { Image(systemName: Sport.ride.symbol).font(.system(size: 20, weight: .semibold)); Text("Ride").font(.sofia(15, .bold)) } }
                    small(Address.more) { Text("More").font(.sofia(15, .bold)) }
                }
                .frame(width: 66)
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
    func door(_ sport: Sport, _ color: Color) -> some View {
        Door(Address.start(sport)) {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: sport.symbol).font(.system(size: 27, weight: .bold))
                Spacer(minLength: 0)
                Figure(sport.name, 46)
            }
            .inked(.night)
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(color, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .accessibilityLabel("Start \(sport.name.lowercased())")
    }
    func small<V: View>(_ url: URL, @ViewBuilder _ label: () -> V) -> some View {
        Door(url) {
            label().inked(.cream).frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.raised, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }
    func running(_ a: Board.Active) -> some View {
        Door(Address.live) {
            Tile {
                HStack { Caption(a.sport.name); Spacer(); Image(systemName: a.sport.symbol).font(.system(size: 20, weight: .bold)) }
                Spacer(minLength: 0)
                Group {
                    if let p = a.paused { Text(Show.clock(p)) } else { Text(a.since, style: .timer) }
                }
                .font(.big(92)).lineLimit(1).minimumScaleFactor(0.5).padding(.top, -20).padding(.bottom, -25)
                Spacer(minLength: 0)
                Text(a.paused == nil ? "Tap for the live figures" : "Paused").font(.sofia(15, .bold))
            }
            .inked(.night)
        }
    }
    @ViewBuilder public var background: some View { if board.active == nil { Color.ground } else { Color.amber } }
}

public struct ReadyTile: View {
    let board: Board, now: Date
    public init(_ board: Board, now: Date) { self.board = board; self.now = now }
    public var body: some View {
        Tile {
            Caption("Today").inked(.rose)
            Spacer(minLength: 0)
            Headline(board.isConnected ? Advice(board.snapshot, now: now).title : "Not\nconnected", 46).inked(.peach)
        }
    }
}

public struct HeartTile: View {
    let board: Board, now: Date
    public init(_ board: Board, now: Date) { self.board = board; self.now = now }
    public var body: some View {
        let beats = board.beats(now)
        Tile {
            HStack { Caption("Heart").inked(.rose); Spacer(); Image(systemName: "heart.fill").font(.system(size: 15)).inked(.coral) }
            Figure(beats.last.map { String($0.bpm) } ?? "–", 52).inked(.cream).padding(.top, 12)
            if beats.count > 1 {
                Text(board.old(now).map { "From \($0)" } ?? board.snapshot?.recharge.map { "Resting \($0.resting)" } ?? "bpm").font(.sofia(14)).inked(.rose).lineLimit(1).padding(.top, 9)
                Spacer(minLength: 6)
                LineChart(thin(beats), color: .coral).frame(maxHeight: 38)
            } else {
                Spacer(minLength: 0)
                Text(empty(board)).font(.sofia(14, .bold)).inked(.rose).lineLimit(3)
            }
        }
    }
    /// About 24 points, each the average of what is around it.
    func thin(_ beats: [Snapshot.Beat]) -> [Double] {
        let size = max(1, beats.count / 24)
        return stride(from: 0, to: beats.count, by: size).map { i in
            let part = beats[i..<min(beats.count, i + size)]
            return Double(part.map(\.bpm).reduce(0, +)) / Double(part.count)
        }
    }
}

public struct WeekTile: View {
    let board: Board, now: Date
    public init(_ board: Board, now: Date) { self.board = board; self.now = now }
    static func color(_ s: Sport) -> Color { switch s { case .run, .treadmill: .coral; case .gym, .hiit: .amber; case .ride, .spin, .swim: .lagoon; case .walk, .hike: .peach; default: .rose } }
    public var body: some View {
        let week = board.week(now), days = (0..<7).reversed().map { Day.before(now, days: $0) }
        Tile {
            Caption("Last 7 days").inked(.rose)
            HStack(alignment: .lastTextBaseline, spacing: 6) {
                Figure(String(week.count), 52).inked(.cream)
                Text(week.count == 1 ? "workout" : "workouts").font(.sofia(16, .bold)).inked(.cream).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.top, 12)
            Spacer(minLength: 6)
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(days, id: \.self) { day in
                    let done = week.filter { Day.key($0.start) == Day.key(day) }.map(\.sport)
                    VStack(spacing: 5) {
                        VStack(spacing: 2) {
                            if done.isEmpty { Circle().fill(Color.raised).frame(width: 13, height: 13) }
                            ForEach(Array(done.prefix(2).enumerated()), id: \.offset) { _, s in Capsule().fill(Self.color(s)).frame(width: 13, height: done.count > 1 ? 20 : 40) }
                        }
                        Text(day, format: .english.weekday(.narrow)).font(.sofia(12)).inked(.rose)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.bottom, -3)
    }
}

/// Everything in one, for the large size.
public struct AllTile: View {
    let board: Board, now: Date
    public init(_ board: Board, now: Date) { self.board = board; self.now = now }
    public var body: some View {
        let day = board.today(now), night = board.snapshot?.night
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                stat("Steps", day.map { Show.number($0.steps) }, day.map { d in d.steps >= board.goals.steps ? "Goal reached" : "\(Show.number(board.goals.steps - d.steps)) to go" })
                Spacer()
                stat("Burned", day.map { Show.number($0.calories) }, day.map { "kcal, \(Show.number($0.active)) from moving" })
            }
            if let day, !day.hours.isEmpty { HourBars(day.hours, now: Calendar.current.component(.hour, from: now), ink: .peach, dim: .raised).frame(height: 26).padding(.top, 14) }
            else { Meter(Double(day?.steps ?? 0) / Double(max(1, board.goals.steps)), ink: .peach, dim: .raised).frame(height: 10).padding(.top, 16) }
            Spacer(minLength: 10)
            if let night {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Caption("Sleep").inked(.rose)
                    Figure(Show.hours(night.asleep), 34).inked(.cream)
                    Spacer()
                    if let r = board.snapshot?.recharge { Text("Recovery \(r.name.lowercased())").font(.sofia(15, .bold)).inked(.cream).lineLimit(1).minimumScaleFactor(0.7) }
                }
                NightChart(night.parts).frame(height: 40).padding(.top, 8)
            } else { Text(empty(board)).font(.sofia(16, .bold)).inked(.rose) }
            Spacer(minLength: 12)
            HStack(spacing: 8) { door(.run, .coral); door(.gym, .amber) }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    func stat(_ name: String, _ value: String?, _ about: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Caption(name).inked(.rose)
            Figure(value ?? "–", 60).inked(.cream).padding(.top, 13)
            Text(about ?? "Not synced yet").font(.sofia(14)).inked(.rose).lineLimit(1).minimumScaleFactor(0.8).padding(.top, 9)
        }
    }
    func door(_ sport: Sport, _ color: Color) -> some View {
        Door(Address.start(sport)) {
            HStack(spacing: 9) { Image(systemName: sport.symbol).font(.system(size: 22, weight: .bold)); Figure(sport.name, 36) }
                .inked(.night).frame(maxWidth: .infinity).frame(height: 60)
                .background(color, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }
}

// MARK: On the Lock Screen, where iOS picks the color

public struct RingFace: View {
    let value: String, name: String, part: Double
    public init(_ value: String, _ name: String, _ part: Double) { self.value = value; self.name = name; self.part = part }
    public var body: some View {
        ZStack {
            Circle().stroke(.primary.opacity(0.25), lineWidth: 5)
            Circle().trim(from: 0, to: part <= 0 ? 0 : min(1, max(0.02, part))).stroke(.primary, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
            VStack(spacing: 5) {
                Figure(value, 21)
                Text(name).font(.sofia(10, .bold)).lineLimit(1)
            }
            .padding(9)
        }
        .padding(3)
    }
    public static func steps(_ b: Board, _ now: Date) -> RingFace {
        let s = b.today(now)?.steps
        return RingFace(s.map { $0 < 1000 ? String($0) : $0 < 10_000 ? String(format: "%.1fk", Double($0 / 100) / 10) : "\($0 / 1000)k" } ?? "–", "steps", Double(s ?? 0) / Double(max(1, b.goals.steps)))
    }
    public static func burned(_ b: Board, _ now: Date) -> RingFace {
        let c = b.today(now)?.calories
        return RingFace(c.map { Show.number($0) } ?? "–", "kcal", Double(c ?? 0) / Double(max(1, b.goals.calories)))
    }
}

public struct SleepLine: View {
    let board: Board, now: Date
    public init(_ board: Board, now: Date) { self.board = board; self.now = now }
    public var body: some View {
        let night = board.snapshot?.night.flatMap { $0.day == Day.key(now) ? $0 : nil }
        VStack(alignment: .leading, spacing: 1) {
            Text(night.map { "Slept \(Show.hours($0.asleep))" } ?? "No sleep yet").font(.sofia(16, .heavy))
            Text(night == nil ? empty(board) : "Recovery \(board.snapshot?.recharge?.name.lowercased() ?? "–"), \(night!.score)").font(.sofia(14))
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
