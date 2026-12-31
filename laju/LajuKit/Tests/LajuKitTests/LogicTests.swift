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

    func testDiary() throws {
        var d = Diary()
        let j = try Self.sample()
        XCTAssertEqual(d.take(nights: JSON(["nights": [j["sleep"].value!]])), 1)
        XCTAssertEqual(d.take(recharges: JSON(["recharges": [j["recharge"].value!]])), 1)
        XCTAssertEqual(d.days["2026-12-26"]?.sleep?.night.asleep, 422)
        XCTAssertEqual(d.days["2026-12-26"]?.sleep?.deep, 78)
        XCTAssertEqual(d.days["2026-12-26"]?.recharge?.ans, 4.5)
        d.take(pulse: j["heart"], day: "2026-12-26")
        XCTAssertEqual(d.days["2026-12-26"]?.pulse?.count, 288)
        XCTAssertGreaterThan(d.days["2026-12-26"]?.pulse?.max() ?? 0, 50)
        let day: [String: Any] = ["start_time": "2026-12-28T00:00:00", "active_duration": "PT2H10M", "daily_activity": 81.5, "calories": 2300, "active_calories": 700, "steps": 9000, "distance_from_steps": 6600.0,
            "samples": ["date": "2026-12-28", "steps": ["samples": [["steps": 500, "timestamp": "2026-12-28T07:10:00"]]],
                        "activity_zones": ["samples": [["zone": "SEDENTARY", "timestamp": "2026-12-28T07:00:00"], ["zone": "LIGHT", "timestamp": "2026-12-28T08:00:00"], ["zone": "VIGOROUS", "timestamp": "2026-12-28T08:30:00"], ["zone": "SEDENTARY", "timestamp": "2026-12-28T08:45:30"]]],
                        "inactivity_stamps": [["stamp": "2026-12-28T14:05"]]]]
        XCTAssertEqual(d.take(activities: JSON([day])), 1)
        let x = try XCTUnwrap(d.days["2026-12-28"])
        XCTAssertEqual(x.zones, [60, 30, 0, 15]); XCTAssertEqual(x.activeMinutes, 130); XCTAssertEqual(x.stamps, ["14:05"]); XCTAssertEqual(x.hours?[7], 500); XCTAssertEqual(x.goal, 81.5)
        d.take(loads: JSON([["date": "2026-12-28", "cardio_load_status": "LOAD_STATUS_NOT_AVAILABLE", "cardio_load": -1.0, "strain": -1.0]] as [[String: Any]]))
        XCTAssertEqual(d.days["2026-12-28"]?.load?.load, 0); XCTAssertNil(d.days["2026-12-28"]?.load?.strain); XCTAssertEqual(d.days["2026-12-28"]?.load?.name, "Still learning")
        let hourly = (1..<8).map { (n: Int) -> [String: String] in ["start_time": "2026-12-28T0\(n):00:00", "alertness_level": "ALERTNESS_LEVEL_VERY_LOW"] }
        let alert: [String: Any] = ["grade": 8.1, "grade_classification": "GRADE_CLASSIFICATION_STRONG", "hourly_data": hourly]
        XCTAssertEqual(d.take(energy: JSON([alert])), 1)
        XCTAssertEqual(d.days.values.compactMap(\.energy).first?.hours.first?.level, 2)
        XCTAssertEqual(d.take(bedtimes: JSON([["quality": "CIRCADIAN_BEDTIME_QUALITY_CLEARLY_RECOGNIZABLE", "preferred_sleep_period_start_time": "2026-12-28T15:45:00", "preferred_sleep_period_end_time": "2026-12-28T23:15:00"]])), 1)
        XCTAssertEqual(d.days.values.compactMap(\.bed).first?.isSure, true)
        XCTAssertEqual(try JSONDecoder().decode(Diary.self, from: JSONEncoder().encode(d)), d)
        XCTAssertEqual(d.last(3, until: Day.date("2026-12-28")!).map(\.day), ["2026-12-26", "2026-12-27", "2026-12-28"])
    }

    func testBandWorkouts() throws {
        let beats = (0...20).map { (n: Int) -> String in n == 3 ? "null" : String(120 + n) }.joined(separator: ",")
        let far = (0...20).map { (n: Int) -> String in String(n * 125) }.joined(separator: ",")
        let zones: [[String: Any]] = [["index": 2, "lower-limit": 114, "upper-limit": 133, "in-zone": "PT5M"], ["index": 1, "lower-limit": 95, "upper-limit": 114, "in-zone": "PT15M"]]
        let samples: [[String: Any]] = [["recording-rate": 60, "sample-type": "0", "data": beats], ["recording-rate": 60, "sample-type": "10", "data": far]]
        let route: [[String: Any]] = [["latitude": -6.2, "longitude": 106.8, "time": "PT0S"], ["latitude": -6.21, "longitude": 106.8, "time": "PT9S"]]
        var raw: [String: Any] = ["id": "2AC312F", "start_time": "2026-12-28T17:00:00", "duration": "PT20M", "calories": 230, "distance": 2500.0, "sport": "RUNNING", "detailed_sport_info": "ROAD_RUNNING"]
        raw["running_index"] = 51
        raw["heart_rate"] = ["average": 140, "maximum": 165]
        raw["training_load_pro"] = ["cardio-load": 33.4]
        raw["heart_rate_zones"] = zones
        raw["samples"] = samples
        raw["route"] = route
        let j = JSON(raw)
        let w = try XCTUnwrap(Workout(band: j))
        XCTAssertEqual(w.zones, [900, 300, 0, 0, 0]); XCTAssertEqual(w.splits.map(\.seconds), [480, 480]); XCTAssertEqual(w.route.count, 2)
        XCTAssertEqual(w.band?.load, 33.4); XCTAssertEqual(w.band?.index, 51); XCTAssertEqual(w.pulse?.count, 21); XCTAssertEqual(w.id, Workout(band: j)?.id)
        var phone = Workout(sport: .run, start: w.start.addingTimeInterval(60))
        phone.end = phone.start.addingTimeInterval(1100); phone.seconds = 1100; phone.calories = 200
        var other = Workout(sport: .gym, start: w.start.addingTimeInterval(9000)); other.end = other.start.addingTimeInterval(600); other.seconds = 600
        let all = Workout.all(phone: [phone, other], band: [w])
        XCTAssertEqual(all.count, 2); XCTAssertEqual(all[0].id, phone.id); XCTAssertEqual(all[0].calories, 230); XCTAssertEqual(all[0].band?.index, 51)
        // Workouts saved by the first version still open.
        let old = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","sport":"gym","start":0,"end":60,"seconds":60,"meters":0,"climb":0,"calories":5,"isFromBand":false,"average":0,"maximum":0,"zones":[0,0,0,0,0],"splits":[],"laps":[],"route":[],"sets":[]}"#
        XCTAssertEqual(try JSONDecoder().decode(Workout.self, from: Data(old.utf8)).sport, .gym)
        XCTAssertEqual(Sport(polar: "TREADMILL_RUNNING"), .treadmill); XCTAssertEqual(Sport(polar: "FUTSAL"), .football); XCTAssertEqual(Sport(polar: "TABLE_TENNIS"), .other); XCTAssertEqual(Sport(polar: "INDOOR_CYCLING"), .spin)
        let aim = Aim(.distance, 5)
        XCTAssertEqual(aim.part(seconds: 0, meters: 2500, calories: 0), 0.5); XCTAssertEqual(aim.text, "5 km"); XCTAssertEqual(Aim(.distance, 7.5).text, "7.5 km")
        let best = Best.all(Previews.sessions(Day.date("2026-12-30")!))
        XCTAssertTrue(best.contains { $0.name == "Longest run" }); XCTAssertTrue(best.contains { $0.name == "Bench press" })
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
