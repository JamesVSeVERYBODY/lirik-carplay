import XCTest
@testable import LajuKit

final class LogicTests: XCTestCase {
    static func sample() throws -> JSON { JSON(data: try Data(contentsOf: Bundle.module.url(forResource: "polar", withExtension: "json")!))! }

    func testReadsPolar() throws {
        let j = try Self.sample()
        let n = try XCTUnwrap(Snapshot.Night(j["sleep"]))
        XCTAssertEqual(n.asleep, 422)
        XCTAssertEqual(n.start, "23:48")
        XCTAssertEqual(n.end, "07:06")
        XCTAssertEqual(n.score, 82)
        XCTAssertEqual(n.parts.first?.stage, .light)
        XCTAssertEqual(n.parts.last?.to, 438)
        XCTAssertTrue(zip(n.parts, n.parts.dropFirst()).allSatisfy { $0.to == $1.from && $0.stage != $1.stage })
        let r = try XCTUnwrap(Snapshot.Recharge(j["recharge"]))
        XCTAssertEqual(r.hrv, 62); XCTAssertEqual(r.resting, 49); XCTAssertEqual(r.name, "Good")
        let t = try XCTUnwrap(Snapshot.Today(j["activity"], day: "2026-12-26"))
        XCTAssertEqual(t.steps, 6840); XCTAssertEqual(t.active, 600); XCTAssertTrue(t.hours.isEmpty)
        XCTAssertGreaterThan(Snapshot.beats(j["heart"]).count, 10)
        XCTAssertNil(Snapshot.Night(JSON(nil))); XCTAssertNil(Snapshot.Today(JSON(["steps": NSNull()]), day: "x"))
    }

    func testHoursAndExercises() throws {
        let day = JSON(["steps": 300, "calories": 1000, "samples": ["steps": ["interval_ms": 60000, "samples": [["steps": 100, "timestamp": "2026-12-30T08:01:00"], ["steps": 200, "timestamp": "17:30:00"]]]]])
        let t = try XCTUnwrap(Snapshot.Today(day, day: "2026-12-30"))
        XCTAssertEqual(t.hours[8], 100); XCTAssertEqual(t.hours[17], 200)
        let e = try XCTUnwrap(Snapshot.Exercise(JSON(["id": "a", "start_time": "2026-12-30T17:00:00", "duration": "PT1H2M3.5S", "calories": 410, "sport": "OTHER", "detailed_sport_info": "STRENGTH_TRAINING", "heart_rate": ["average": 121, "maximum": 160]])))
        XCTAssertEqual(e.seconds, 3723.5); XCTAssertEqual(e.sport, .gym)
        XCTAssertEqual(Sport(polar: "RUNNING"), .run); XCTAssertEqual(Sport(polar: "ROAD_BIKING"), .ride)
        var w = Workout(sport: .gym, start: e.start.addingTimeInterval(120))
        w.end = e.start.addingTimeInterval(3600); w.calories = 300
        w.merge([e])
        XCTAssertEqual(w.calories, 410); XCTAssertTrue(w.isFromBand); XCTAssertEqual(w.average, 121)
        var other = Workout(sport: .gym, start: e.start.addingTimeInterval(9000)); other.end = other.start.addingTimeInterval(600)
        other.merge([e]); XCTAssertFalse(other.isFromBand)
    }

    func testFormats() {
        XCTAssertEqual(Show.pace(342), "5:42"); XCTAssertEqual(Show.pace(nil), "–:––"); XCTAssertEqual(Show.pace(.infinity), "–:––")
        XCTAssertEqual(Show.clock(1726), "28:46"); XCTAssertEqual(Show.clock(3725), "1:02:05"); XCTAssertEqual(Show.number(6840), "6,840")
        XCTAssertEqual(Show.hours(422), "7h 02m")
        XCTAssertEqual(Day.key(Day.date("2026-02-28")!.addingTimeInterval(36 * 3600)), "2026-03-01")
        XCTAssertEqual(Day.moment("2026-12-30T17:20:05+07:00").map { Day.key($0) }, "2026-12-30")
    }

    func testZonesAndCalories() {
        var p = Profile(); p.maxOverride = 190
        XCTAssertEqual([100, 120, 146, 160, 180, 60, 220].map { p.zone($0) }, [1, 2, 3, 4, 5, 1, 5])
        // A 70 kg person burns about 70 kcal for each kilometer.
        XCTAssertEqual(Energy.perMinute(sport: .run, kmh: 10, profile: p) * 6, 71, accuracy: 3)
        XCTAssertEqual(Energy.perMinute(sport: .gym, kmh: 0, profile: p) * 60, 350, accuracy: 1)
        p.birthYear = Calendar.current.component(.year, from: .now) - 25
        let hard = Energy.perMinute(bpm: 150, profile: p)
        XCTAssertGreaterThan(hard, 11); XCTAssertLessThan(hard, 16)
        XCTAssertGreaterThan(Energy.perMinute(bpm: 60, profile: p), 1)
    }

    func testTrack() {
        var t = Track()
        // 3 meters a second for 10 minutes, with some noise.
        for i in 0...600 { _ = t.add(x: Double(i) * 3 + (i % 2 == 0 ? 0.6 : -0.6), y: i % 3 == 0 ? 0.8 : 0, time: Double(i), accuracy: 6, altitude: Double(i) / 20) }
        XCTAssertEqual(t.meters, 1800, accuracy: 60)
        XCTAssertEqual(t.kmh, 10.8, accuracy: 0.9)
        XCTAssertEqual(t.climb, 30, accuracy: 4)
        let far = t.meters
        // Standing still in a wandering place adds next to nothing.
        for i in 601...900 { _ = t.add(x: 1800 + Double(i % 5) - 2, y: Double(i % 3) - 1, time: Double(i), accuracy: 10, altitude: 30) }
        XCTAssertLessThan(t.meters - far, 60); XCTAssertLessThan(t.kmh, 2)
        _ = t.add(x: 9000, y: 0, time: 901, accuracy: 5, altitude: nil)
        XCTAssertLessThan(t.meters - far, 60)
        // With the phone's own speed: the same way, and a walk that is slow but real.
        var u = Track()
        for i in 0...600 { _ = u.add(x: Double(i) * 1.1 + (i % 2 == 0 ? 0.6 : -0.6), y: 0, time: Double(i), accuracy: 8, altitude: nil, speed: 1.1) }
        XCTAssertEqual(u.meters, 660, accuracy: 40); XCTAssertEqual(u.kmh, 4, accuracy: 0.1)
        for i in 601...700 { _ = u.add(x: 660 + Double(i % 5) * 3, y: 0, time: Double(i), accuracy: 12, altitude: nil, speed: 0.1) }
        XCTAssertEqual(u.meters, 660, accuracy: 40); XCTAssertEqual(u.kmh, 0)
        XCTAssertFalse(t.add(x: 9003, y: 0, time: 902, accuracy: 80, altitude: nil))
    }

    func testAdvice() {
        let now = Day.date("2026-12-30")!.addingTimeInterval(8 * 3600)
        var s = Previews.snapshot(now)
        XCTAssertEqual(Advice(s, now: now).verdict, .push)
        XCTAssertEqual(Advice(s, now: now).reason, "Your HRV is above your usual, and you slept well.")
        s.recharge?.status = 1; XCTAssertEqual(Advice(s, now: now).verdict, .rest)
        s.recharge?.status = 6; s.night?.asleep = 250; XCTAssertEqual(Advice(s, now: now).verdict, .easy)
        XCTAssertEqual(Advice(s, now: now.addingTimeInterval(86400)).verdict, .unknown)
        XCTAssertEqual(Advice(nil).verdict, .unknown)
        XCTAssertEqual(RunKind.intervals.zone(100), 2); XCTAssertEqual(RunKind.intervals.zone(500), 4); XCTAssertEqual(RunKind.intervals.zone(700), 2)
    }

    func testBoard() throws {
        let now = Day.date("2026-12-30")!.addingTimeInterval(17.4 * 3600)
        let b = Previews.board(now)
        XCTAssertEqual(try JSONDecoder().decode(Board.self, from: JSONEncoder().encode(b)), b)
        XCTAssertNotNil(b.today(now)); XCTAssertNil(b.today(now.addingTimeInterval(86400)))
        XCTAssertEqual(b.week(now).count, 4)
        XCTAssertNil(b.old(now)); XCTAssertNotNil(b.old(now.addingTimeInterval(4 * 3600)))
        let sealed = try XCTUnwrap(Handoff.seal(Handoff(token: "t", user: "1", board: b, profile: Profile())))
        XCTAssertEqual(Handoff.open(sealed)?.board, b); XCTAssertNil(Handoff.open(sealed.dropLast() + [0]))
        XCTAssertNil(sealed.range(of: Data("token".utf8)))
    }
}
