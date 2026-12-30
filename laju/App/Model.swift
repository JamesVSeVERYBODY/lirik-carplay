import LajuKit
import SwiftUI
import WidgetKit

/// Holds what the app knows, and passes it on to the widgets.
@MainActor @Observable final class Model {
    enum Page: Hashable { case today, trends, settings }
    struct Start: Equatable { var sport: Sport, kind: RunKind }

    var page = Page.today
    var isChoosing = false
    var isConnecting = false
    var opened: Workout?
    private(set) var countdown: Start?

    private(set) var isConnected = false
    private(set) var isLoading = false
    private(set) var message: String?
    private(set) var snapshot: Snapshot? { didSet { Disk.write(snapshot, "snapshot") } }
    private(set) var workouts: [Workout] = [] { didSet { Disk.write(workouts, "workouts") } }
    var goals = Goals() { didSet { Disk.write(goals, "goals"); isChanged = true } }
    var profile = Profile() { didSet { Disk.write(profile, "profile"); engine.profile = profile; isChanged = true } }

    let engine = Engine()
    @ObservationIgnored private var token: String?
    @ObservationIgnored private let login = PolarLogin()
    @ObservationIgnored private let door = HandoffDoor()
    @ObservationIgnored private var isChanged = false

    init() {
        token = Keychain.read("token")
        isConnected = token != nil
        snapshot = Disk.read("snapshot")
        workouts = Disk.read("workouts") ?? []
        goals = Disk.read("goals") ?? Goals()
        profile = Disk.read("profile") ?? Profile()
        engine.profile = profile
        // The app was closed in the middle of a workout: keep what there was.
        if let lost: Workout = Disk.read("running") {
            if lost.seconds > 60 { workouts.append(lost) }
            Disk.write(Workout?.none, "running")
        }
        door.content = { [weak self] in self?.handoff }
        engine.changed = { [weak self] in self?.reloadWidgets() }
        reloadWidgets()
    }

    var board: Board {
        var b = Board()
        b.isConnected = isConnected
        b.snapshot = snapshot
        b.goals = goals
        b.workouts = workouts.suffix(30).map { .init(sport: $0.sport, start: $0.start) }
        b.active = engine.active
        return b
    }
    private var handoff: Handoff { Handoff(token: token ?? "", user: Keychain.read("user") ?? "", board: board, profile: profile) }

    func reloadWidgets() { door.open(); isChanged = false; WidgetCenter.shared.reloadAllTimelines() }

    // MARK: Coming and going

    func wake() {
        door.open()
        if !engine.isRunning { engine.clearCards() }
        Task { await refresh(force: false) }
    }
    func sleep() {
        if isChanged { reloadWidgets() }
        // The widgets get a moment to ask. During a workout the app goes on running, and so does the door.
        let task = UIApplication.shared.beginBackgroundTask(withName: "widgets")
        Task {
            try? await Task.sleep(for: .seconds(12))
            if UIApplication.shared.applicationState == .background && !engine.isRunning { door.close() }
            UIApplication.shared.endBackgroundTask(task)
        }
    }

    func open(_ url: URL) {
        guard url.scheme == Address.scheme else { return }
        switch url.host() {
        case "start":
            if let sport = Sport(rawValue: url.lastPathComponent) { begin(sport, .free) } else if !engine.isRunning { isChoosing = true }
        case "trends": page = .trends
        case "today": page = .today
        default: break
        }
    }

    // MARK: Polar

    func connect(client: String, secret: String) async -> String? {
        do {
            let got = try await login.run(client: client, secret: secret)
            Keychain.save(got.token, for: "token")
            Keychain.save(got.user, for: "user")
            token = got.token
            isConnected = true
            if !UserDefaults.standard.bool(forKey: "ownProfile"), let p = await PolarAPI(token: got.token).profile(user: got.user) { profile = p }
            await refresh(force: true)
            return nil
        } catch let e as PolarAPI.Failure {
            return e == .signedOut ? "Polar didn't accept the Client ID or the secret. Copy both again." : e.text
        } catch let e as PolarLogin.Problem { return e.text }
        catch { return error.localizedDescription }
    }
    func disconnect() {
        Keychain.delete("token"); Keychain.delete("user")
        token = nil
        isConnected = false
        snapshot = nil
        message = nil
        reloadWidgets()
    }

    func refresh(force: Bool) async {
        guard let token, !isLoading else { return }
        if !force, let s = snapshot, Date.now.timeIntervalSince(s.fetchedAt) < 300, Day.key(s.fetchedAt) == Day.key(.now) { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let new = try await PolarAPI(token: token).snapshot(old: snapshot)
            snapshot = new
            message = nil
            var all = workouts
            for i in all.indices.suffix(20) { all[i].merge(new.exercises) }
            if all != workouts { workouts = all }
            reloadWidgets()
        } catch let e as PolarAPI.Failure {
            if e == .signedOut { disconnect() }
            message = e.text
        } catch {}
    }

    // MARK: Workouts

    /// Counts down first, so a tap by mistake can be taken back.
    func begin(_ sport: Sport, _ kind: RunKind) {
        guard !engine.isRunning, countdown == nil else { return }
        isChoosing = false
        opened = nil
        isConnecting = false
        engine.prepare(sport)
        withAnimation { countdown = Start(sport: sport, kind: kind) }
    }
    func cancel() {
        countdown = nil
        engine.standDown()
    }
    func go() {
        guard let s = countdown else { return }
        countdown = nil
        let last = workouts.last { $0.sport == s.sport }
        engine.start(s.sport, s.kind, lastSet: last?.sets.last)
    }
    func finish() {
        guard let done = engine.finish() else { return }
        if done.seconds >= 30 {
            workouts.append(done)
            opened = done
        }
        reloadWidgets()
    }
    func delete(_ w: Workout) {
        workouts.removeAll { $0.id == w.id }
        opened = nil
        reloadWidgets()
    }
    /// The set before with the same exercise.
    func last(_ exercise: String) -> Workout.GymSet? {
        guard !exercise.isEmpty else { return nil }
        return workouts.reversed().lazy.compactMap { $0.sets.last { $0.exercise.lowercased() == exercise.lowercased() } }.first
    }
    func compare(_ w: Workout) -> String? {
        guard let i = workouts.firstIndex(where: { $0.id == w.id }), let old = workouts[..<i].last(where: { $0.sport == w.sport && $0.seconds > 300 }), w.seconds > 300 else { return nil }
        switch w.sport {
        case .run:
            guard let a = w.pace, let b = old.pace, w.meters > 1000, old.meters > 1000 else { return nil }
            let d = Int((b - a).rounded())
            return d == 0 ? "The same pace as your last run." : "\(abs(d)) second\(abs(d) == 1 ? "" : "s") per km \(d > 0 ? "faster" : "slower") than your last run."
        case .ride:
            guard w.meters > 2000, old.meters > 2000 else { return nil }
            let d = w.kmh - old.kmh
            return abs(d) < 0.1 ? "The same speed as your last ride." : String(format: "%.1f km per hour ", abs(d)) + (d > 0 ? "faster" : "slower") + " than your last ride."
        case .gym, .other:
            let d = Int(w.calories - old.calories)
            return d == 0 ? nil : "\(abs(d)) kcal \(d > 0 ? "more" : "less") than last time."
        }
    }
}

enum Disk {
    private static func url(_ name: String) -> URL { URL.applicationSupportDirectory.appending(path: name + ".json") }
    static func read<T: Decodable>(_ name: String) -> T? {
        guard let data = try? Data(contentsOf: url(name)) else { return nil }
        if let value = try? JSONDecoder().decode(T.self, from: data) { return value }
        // From another version of the app. It is about to be written over, so keep it.
        try? data.write(to: url(name + "-unread"), options: .atomic)
        return nil
    }
    static func write<T: Encodable>(_ value: T?, _ name: String) {
        guard let value else { try? FileManager.default.removeItem(at: url(name)); return }
        try? FileManager.default.createDirectory(at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
        // Also writable while the phone is locked, which it is during a run.
        try? JSONEncoder().encode(value).write(to: url(name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
