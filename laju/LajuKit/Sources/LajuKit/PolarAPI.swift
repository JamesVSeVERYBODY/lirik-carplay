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
