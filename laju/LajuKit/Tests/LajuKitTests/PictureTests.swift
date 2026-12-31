#if os(macOS)
import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import XCTest
@testable import LajuKit

/// Draws the screens and widgets to pictures, to look at them without a phone.
@MainActor final class PictureTests: XCTestCase {
    let now = Day.date("2026-12-30")!.addingTimeInterval(17.34 * 3600)

    override func setUp() async throws { Previews.isDrawing = true }
    override func tearDown() async throws { Previews.isDrawing = false }

    func draw(_ name: String, _ w: CGFloat, _ h: CGFloat, _ view: some View) throws {
        let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["PICTURES"] ?? NSTemporaryDirectory() + "laju")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let r = ImageRenderer(content: view.frame(width: w, height: h).environment(\.colorScheme, .dark))
        r.scale = 2
        let image = try XCTUnwrap(r.cgImage)
        let to = try XCTUnwrap(CGImageDestinationCreateWithURL(folder.appendingPathComponent(name + ".png") as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(to, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(to))
    }
    func tile(_ w: CGFloat, _ h: CGFloat, _ view: some View, _ ground: some View) -> some View {
        view.frame(width: w, height: h).background(ground).clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    func testWidgets() throws {
        let b = Previews.board(now)
        var none = Board(), waiting = Board(), running = b, late = b
        none.goals = Goals(); waiting.isConnected = true
        running.active = .init(sport: .run, since: Date.now.addingTimeInterval(-1726), paused: 1726)
        late.snapshot?.today?.calories = 610
        late.snapshot?.today?.hours = []
        late.snapshot?.beats.removeLast(6)
        func set(_ b: Board) -> some View {
            VStack(spacing: 22) {
                HStack(spacing: 22) {
                    tile(158, 158, StepsTile(b, now: now), StepsTile.background)
                    tile(158, 158, BurnTile(b, now: now), BurnTile(b, now: now).background)
                }
                tile(338, 158, SleepTile(b, now: now), Color.ground)
                tile(338, 158, StartTile(b), StartTile(b).background)
                HStack(spacing: 22) {
                    tile(158, 158, ReadyTile(b, now: now), Color.ground)
                    tile(158, 158, HeartTile(b, now: now), Color.ground)
                }
                HStack(spacing: 22) {
                    tile(158, 158, WeekTile(b, now: now), Color.ground)
                    ZStack { Color(hex: 0xa9bcc4); VStack { HStack { RingFace.steps(b, now).frame(width: 66, height: 66); RingFace.burned(b, now).frame(width: 66, height: 66) }; SleepLine(b, now: now).frame(width: 150) } }.foregroundStyle(.black).frame(width: 158, height: 158)
                }
                tile(338, 354, AllTile(b, now: now), Color.ground)
            }
        }
        try draw("widgets", 1870, 1320, HStack(alignment: .top, spacing: 26) { set(b); set(late); set(waiting); set(none); set(running) }.padding(24).background(Color(hex: 0x7d97a1)))
    }

    func testScreens() throws {
        let b = Previews.board(now), w: CGFloat = 393, h: CGFloat = 759
        var road = Live()
        road.kind = .steady; road.seconds = 1726; road.meters = 4820; road.kmh = 10.53; road.calories = 348; road.gps = .good; road.lap = 5
        var beat = road
        beat.bpm = 146; beat.zone = 3; beat.target = 3
        var ride = beat
        ride.sport = .ride; ride.kmh = 27.4; ride.meters = 18600; ride.climb = 124; ride.bpm = 158; ride.zone = 4; ride.target = 3
        var gym = Live()
        gym.sport = .gym; gym.seconds = 1930; gym.calories = 188; gym.restedFor = 72
        gym.sets = [.init(exercise: "Bench press", kg: 60, reps: 8, peak: 0), .init(exercise: "Bench press", kg: 60, reps: 8, peak: 0)]
        func face(_ l: Live) -> some View { RoadFace(l, pause: {}, lap: {}, finish: {}) { Color.black.opacity(0.15) } }
        var strapped = gym
        strapped.bpm = 171; strapped.zone = 5; strapped.isPaused = true
        let run = Previews.run(now)
        var lift = Workout(sport: .gym, start: now); lift.seconds = 3180; lift.calories = 291; lift.sets = gym.sets
        try draw("live", 2110, h, HStack(spacing: 20) {
            face(road).frame(width: w); face(beat).frame(width: w); face(ride).frame(width: w)
            GymFace(gym, draft: .constant(.init(exercise: "Bench press", kg: 62.5, reps: 8, peak: 0)), last: gym.sets[0], pause: {}, done: {}, finish: {}).frame(width: w)
            GymFace(strapped, draft: .constant(.init(exercise: "Deadlift", kg: 102.5, reps: 12, peak: 0)), last: nil, pause: {}, done: {}, finish: {}).frame(width: w)
        })
        try draw("app", 2100, 1000, HStack(alignment: .top, spacing: 20) {
            TodayFace(b, now: now, message: nil, start: { _ in }, plan: { _ in }).padding(24).frame(width: w, height: 700).background(Color.ground)
            SummaryFace(run, compare: "14 seconds per km faster than your last run.", profile: Profile()).padding(24).frame(width: w).background(Color.ground)
            SummaryFace(lift, compare: nil, profile: Profile()).padding(24).frame(width: w).background(Color.ground)
            ShareFace(run); ShareFace(lift)
        }.background(.gray))
        let d = Previews.diary(now), all = Previews.sessions(now), today = d.days[Day.key(now)]!, past = d.last(28, until: now)
        func page(_ v: some View) -> some View { v.padding(24).frame(width: w).background(Color.ground) }
        try draw("diary", 2110, 1500, HStack(alignment: .top, spacing: 20) {
            page(DiaryFace(day: now, now: now, diary: d, goals: Goals(), sessions: all, go: { _ in }, open: { _ in }, detail: { _ in }))
            page(DiaryFace(day: Day.before(now, days: 1), now: now, diary: d, goals: Goals(), sessions: all, go: { _ in }, open: { _ in }, detail: { _ in }))
            page(SleepFace(today, past: past, bed: today.bed))
            page(RecoveryFace(today, past: past))
            VStack(spacing: 20) { page(AheadFace(d, now: now)); page(DiaryFace(day: now, now: now, diary: Diary(), goals: Goals(), sessions: [], go: { _ in }, open: { _ in }, detail: { _ in })) }
        }.background(.gray))
        try draw("training", 1700, 2300, HStack(alignment: .top, spacing: 20) {
            page(TrainingFace(month: now, now: now, diary: d, sessions: all, go: { _ in }, open: { _ in }))
            page(TrendsFace(b, diary: d, sessions: all, now: now, span: .month) { _ in })
            page(TrendsFace(b, diary: d, sessions: all, now: now, span: .year) { _ in })
            page(TrainingFace(month: now, now: now, diary: Diary(), sessions: [], go: { _ in }, open: { _ in }))
        }.background(.gray))
        var spin = Live(), aimed = beat, resting = gym
        spin.sport = .badminton; spin.seconds = 2410; spin.calories = 268; spin.aim = Aim(.calories, 400); spin.gps = .off
        aimed.aim = Aim(.distance, 7.5); resting.restFor = 90; resting.aim = Aim(.time, 60)
        try draw("live2", 2110, h, HStack(spacing: 20) {
            GymFace(spin, draft: .constant(.init(exercise: "", kg: 0, reps: 1, peak: 0)), last: nil, pause: {}, done: {}, finish: {}).frame(width: w)
            face(aimed).frame(width: w)
            GymFace(resting, draft: .constant(.init(exercise: "Bench press", kg: 62.5, reps: 8, peak: 0)), last: gym.sets[0], pause: {}, done: {}, finish: {}).frame(width: w)
            ChooseFace(chosen: .constant(.run), kind: .constant(.easy), aim: .constant(Aim(.distance, 7.5)), usesStrap: false, start: {}).frame(width: w).background(Color.ground)
            ChooseFace(chosen: .constant(.gym), kind: .constant(.free), aim: .constant(nil), usesStrap: false, start: {}).frame(width: w).background(Color.ground)
        })
    }
}
#endif
