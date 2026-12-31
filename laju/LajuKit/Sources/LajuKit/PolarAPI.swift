import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Polar AccessLink. It has what the band has synced to Polar Flow, and nothing newer.
public struct PolarAPI {
    public enum Failure: Error, Equatable {
        case signedOut, consent, offline, server(Int)
        public var text: String {
            switch self {
            case .signedOut: "Polar signed you out. Connect it again."
            case .consent: "Polar needs your consent first. Open flow.polar.com and accept it."
            case .offline: "No internet right now."
            case .server(let code): "Polar answered with error \(code). Try again later."
            }
        }
    }

    public static let authorize = "https://flow.polar.com/oauth2/authorization"
    let token: String
    let session: URLSession

    public init(token: String) {
        self.token = token
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 12
        c.waitsForConnectivity = false
        session = URLSession(configuration: c)
    }

    /// Nil when Polar has nothing there.
    func get(_ path: String) async throws -> JSON? {
        var r = URLRequest(url: URL(string: "https://www.polaraccesslink.com/v3/" + path)!)
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        r.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        let answer: (Data, URLResponse)
        do { answer = try await session.data(for: r) } catch { throw Failure.offline }
        switch (answer.1 as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200: return JSON(data: answer.0)
        case 204, 404: return nil
        case 401: throw Failure.signedOut
        case 403: throw Failure.consent
        case let code: throw Failure.server(code)
        }
    }

    /// What the parts have in common is a day's figures. A part that fails keeps what `old` had.
    public func snapshot(old: Snapshot?, now: Date = .now) async throws -> Snapshot {
        let today = Day.key(now), yesterday = Day.key(Day.before(now, days: 1))
        // The first call decides whether Polar can be reached at all.
        let day = try await get("users/activities/\(today)?steps=true")
        async let heart = try? get("users/continuous-heart-rate/\(today)")
        async let nights = try? get("users/sleep")
        async let recharges = try? get("users/nightly-recharge")
        async let load = try? get("users/cardio-load")
        async let exercises = try? get("exercises")
        let got = await (heart: heart, nights: nights, recharges: recharges, load: load, exercises: exercises)

        var s = Snapshot(fetchedAt: now)
        s.today = day.flatMap { Snapshot.Today($0, day: today) }
        s.beats = got.heart.map { Snapshot.beats($0) } ?? []
        // Before the band has synced in the morning, the night before is still the latest.
        if let j = got.nights {
            let all = j["nights"].items.compactMap { Snapshot.Night($0) }
            s.night = all.last { $0.day == today } ?? all.last { $0.day == yesterday }
        } else { s.night = old?.night }
        if let j = got.recharges {
            let all = j["recharges"].items.compactMap { Snapshot.Recharge($0) }
            s.recharge = all.last { $0.day == today } ?? all.last { $0.day == yesterday }
        } else { s.recharge = old?.recharge }
        let history = Snapshot.history(nights: got.nights ?? JSON(nil), recharges: got.recharges ?? JSON(nil))
        s.history = history.isEmpty ? old?.history ?? [] : history
        s.load = got.load.map { Snapshot.load($0) } ?? old?.load ?? []
        s.exercises = got.exercises?.items.compactMap { Snapshot.Exercise($0) }.sorted { $0.start < $1.start } ?? old?.exercises ?? []
        return s
    }

    /// Adds to `old` all that Polar has. A part that fails stays as it was.
    public func diary(old: Diary, now: Date = .now) async -> Diary {
        var d = old, parts: [Diary.Part] = []
        let today = Day.key(now), from = Day.key(Day.before(now, days: 27)), range = "from=\(from)&to=\(today)"
        @Sendable func ask(_ path: String) async -> Result<JSON, Failure> {
            do { return .success(try await get(path) ?? JSON(nil)) } catch { return .failure(error as? Failure ?? .offline) }
        }
        func note(_ name: String, _ r: Result<JSON, Failure>, _ unit: String, _ take: (JSON) -> Int) {
            switch r {
            case .success(let j): let n = take(j); parts.append(.init(name: name, text: n == 0 ? "Nothing yet" : "\(n) \(n == 1 ? unit : unit + "s")"))
            case .failure(.server(let code)): parts.append(.init(name: name, text: "Error \(code)"))
            case .failure(let f): parts.append(.init(name: name, text: f == .offline ? "No answer" : "No access"))
            }
        }
        async let activities = ask("users/activities?\(range)&steps=true&activity_zones=true&inactivity_stamps=true")
        async let nights = ask("users/sleep")
        async let recharges = ask("users/nightly-recharge")
        async let loads = ask("users/cardio-load")
        async let energy = ask("users/sleepwise/alertness")
        async let bedtimes = ask("users/sleepwise/circadian-bedtime")
        async let exercises = ask("exercises?samples=true&zones=true&route=true")
        async let skin = ask("users/biosensing/skintemperature")
        async let oxygen = ask("users/biosensing/spo2")
        async let body = ask("users/physical-info")
        note("Activity", await activities, "day") { d.take(activities: $0) }
        note("Sleep", await nights, "night") { d.take(nights: $0) }
        note("Nightly Recharge", await recharges, "night") { d.take(recharges: $0) }
        note("Cardio load", await loads, "day") { d.take(loads: $0) }
        note("Alertness", await energy, "day") { d.take(energy: $0) }
        note("Bedtime", await bedtimes, "day") { d.take(bedtimes: $0) }
        note("Workouts", await exercises, "workout") { d.take(exercises: $0) }
        if case .success(let j) = await skin { d.take(skin: j) }
        if case .success(let j) = await oxygen { d.take(oxygen: j) }
        if case .success(let j) = await body, !j.fields.isEmpty { d.take(body: j) }

        // The heart rate comes a day at a time. Today and yesterday can still grow.
        var beats = 0
        for i in 0..<28 {
            let key = Day.key(Day.before(now, days: i))
            if i > 1, d.days[key]?.pulse != nil { beats += 1; continue }
            if i > 5, d.asked.contains(key) { continue }
            guard case .success(let j) = await ask("users/continuous-heart-rate/\(key)") else { break }
            d.take(pulse: j, day: key)
            d.asked.insert(key)
            if d.days[key]?.pulse != nil { beats += 1 }
        }
        parts.append(.init(name: "Heart rate", text: beats == 0 ? "Nothing yet" : "\(beats) days"))

        // Once: steps and calories of the whole past year, four weeks at a time.
        if !d.hasOldDays {
            var isDone = true
            for i in 1..<13 {
                let a = Day.key(Day.before(now, days: i * 28 + 27)), b = Day.key(Day.before(now, days: i * 28))
                guard case .success(let j) = await ask("users/activities?from=\(a)&to=\(b)") else { isDone = false; break }
                d.take(activities: j)
            }
            d.hasOldDays = isDone
        }
        d.parts = parts
        d.fetchedAt = now
        return d
    }

    /// Weight, birth year and sex, which the calories depend on.
    public func profile(user: String) async -> Profile? {
        guard let j = try? await get("users/\(user)") else { return nil }
        var b = Profile()
        if let w = j["weight"].number, w > 25 { b.weight = w }
        if let y = j["birthdate"].string.flatMap({ Int($0.prefix(4)) }) { b.birthYear = y }
        b.isMale = j["gender"].string?.uppercased() != "FEMALE"
        return b
    }

    // MARK: Signing in

    public struct Login { public var token: String, user: String }

    public static func login(client: String, secret: String, code: String, redirect: String) async throws -> Login {
        var r = URLRequest(url: URL(string: "https://polarremote.com/v2/oauth2/token")!)
        r.httpMethod = "POST"
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        r.setValue("application/json;charset=UTF-8", forHTTPHeaderField: "Accept")
        r.setValue("Basic " + Data("\(client):\(secret)".utf8).base64EncodedString(), forHTTPHeaderField: "Authorization")
        r.httpBody = Data("grant_type=authorization_code&code=\(encode(code))&redirect_uri=\(encode(redirect))".utf8)
        let answer: (Data, URLResponse)
        do { answer = try await URLSession.shared.data(for: r) } catch { throw Failure.offline }
        let status = (answer.1 as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200, let j = JSON(data: answer.0), let token = j["access_token"].string else { throw status == 200 ? Failure.server(0) : status == 400 || status == 401 ? Failure.signedOut : Failure.server(status) }
        let user = j["x_user_id"].int.map { String($0) } ?? ""
        try await register(token: token, user: user)
        return Login(token: token, user: user)
    }

    /// Polar gives data only after the user is registered with the client. 409: that was done before.
    private static func register(token: String, user: String) async throws {
        var r = URLRequest(url: URL(string: "https://www.polaraccesslink.com/v3/users")!)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        r.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        r.httpBody = Data("{\"member-id\":\"widget-\(user)\"}".utf8)
        guard let answer = try? await URLSession.shared.data(for: r) else { throw Failure.offline }
        let status = (answer.1 as? HTTPURLResponse)?.statusCode ?? 0
        if status == 403 { throw Failure.consent }
        if ![200, 201, 409].contains(status) { throw Failure.server(status) }
    }

    public static func encode(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._~"))) ?? text
    }
}
