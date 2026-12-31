import LajuKit
import SwiftUI
import UserNotifications
import WidgetKit

/// Holds what the app knows, and passes it on to the widgets.
@MainActor @Observable final class Model {
    enum Page: Hashable { case today, diary, training, trends, settings }
    struct Start: Equatable { var sport: Sport, kind: RunKind, aim: Aim? }

    var page = Page.today
    var isChoosing = false
    var chosen = Sport.run
    var day = Date.now
    var month = Date.now
    var detail: Detail?
    /// A workout that was going when the app was closed.
    var interrupted: Workout?
    var isConnecting = false
    var opened: Workout?
    private(set) var countdown: Start?

    private(set) var isConnected = false
    private(set) var isLoading = false
    private(set) var message: String?
    private(set) var snapshot: Snapshot? { didSet { Disk.write(snapshot, "snapshot") } }
    private(set) var workouts: [Workout] = [] { didSet { Disk.write(workouts, "workouts"); gather() } }
    private(set) var diary = Diary() { didSet { Disk.write(diary, "diary"); gather() } }
    /// The phone's workouts and the band's together.
    private(set) var sessions: [Workout] = []
    @ObservationIgnored private var isReading = false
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
            if lost.seconds > 60, Date.now.timeIntervalSince(lost.end) < 4 * 3600 { interrupted = lost } else {
                if lost.seconds > 60 { workouts.append(lost) }
                Disk.write(Workout?.none, "running")
            }
        }
        diary = Disk.read("diary") ?? Diary()
        gather()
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

    private func gather() { sessions = Workout.all(phone: workouts, band: diary.exercises) }

    /// The long story behind the snapshot. It takes more questions, so it isn't asked as often.
    private func read(force: Bool) async {
        guard let token, !isReading, force || diary.fetchedAt.map({ Date.now.timeIntervalSince($0) > 900 || Day.key($0) != Day.key(.now) }) ?? true else { return }
        isReading = true
        defer { isReading = false }
        let new = await PolarAPI(token: token).diary(old: diary)
        guard isConnected else { return }
        diary = new
        Reminder.plan(new.bedtime(.now))
    }

    // MARK: Coming and going

    func wake() {
        door.open()
        if !engine.isRunning { engine.clearCards() }
        Task { await refresh(force: false); await read(force: false) }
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
            if let sport = Sport(rawValue: url.lastPathComponent) { begin(sport, .free) } else { choose(.walk) }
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
            // The diary stays through signing out, but it belongs to one person.
            if let last = UserDefaults.standard.string(forKey: "lastUser"), last != got.user { diary = Diary() }
            UserDefaults.standard.set(got.user, forKey: "lastUser")
            token = got.token
            isConnected = true
            if !UserDefaults.standard.bool(forKey: "ownProfile"), let p = await PolarAPI(token: got.token).profile(user: got.user) { profile = p }
            await refresh(force: true)
            Task { await read(force: true) }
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

    func refreshAll() async { await refresh(force: true); await read(force: true) }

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

    func choose(_ sport: Sport) { if !engine.isRunning, countdown == nil { chosen = sport; isChoosing = true } }

    /// Counts down first, so a tap by mistake can be taken back.
    func begin(_ sport: Sport, _ kind: RunKind, aim: Aim? = nil) {
        guard !engine.isRunning, countdown == nil else { return }
        if interrupted != nil { keepInterrupted() }
        detail = nil
        isChoosing = false
        opened = nil
        isConnecting = false
        engine.prepare(sport)
        withAnimation { countdown = Start(sport: sport, kind: kind, aim: aim) }
    }
    func cancel() {
        countdown = nil
        engine.standDown()
    }
    func go() {
        guard let s = countdown else { return }
        countdown = nil
        let last = workouts.last { $0.sport == s.sport }
        engine.start(s.sport, s.kind, aim: s.aim, lastSet: last?.sets.last)
    }
    func finish() {
        guard let done = engine.finish() else { return }
        if done.seconds >= 30 {
            workouts.append(done)
            opened = done
        }
        reloadWidgets()
    }
    func goOn() {
        guard let old = interrupted else { return }
        interrupted = nil
        engine.resume(old)
    }
    func keepInterrupted() {
        guard let old = interrupted else { return }
        interrupted = nil
        workouts.append(old)
        Disk.write(Workout?.none, "running")
        reloadWidgets()
    }
    /// What the person adds afterwards.
    func change(_ id: UUID, _ edit: (inout Workout) -> Void) { if let i = workouts.firstIndex(where: { $0.id == id }) { edit(&workouts[i]) } }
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
        guard let i = sessions.firstIndex(where: { $0.id == w.id }), let old = sessions[..<i].last(where: { $0.sport == w.sport && $0.seconds > 300 }), w.seconds > 300 else { return nil }
        switch w.sport {
        case .run:
            guard let a = w.pace, let b = old.pace, w.meters > 1000, old.meters > 1000 else { return nil }
            let d = Int((b - a).rounded())
            return d == 0 ? "The same pace as your last run." : "\(abs(d)) second\(abs(d) == 1 ? "" : "s") per km \(d > 0 ? "faster" : "slower") than your last run."
        case .ride:
            guard w.meters > 2000, old.meters > 2000 else { return nil }
            let d = w.kmh - old.kmh
            return abs(d) < 0.1 ? "The same speed as your last ride." : String(format: "%.1f km per hour ", abs(d)) + (d > 0 ? "faster" : "slower") + " than your last ride."
        default:
            let d = Int(w.calories - old.calories)
            return d == 0 ? nil : "\(abs(d)) kcal \(d > 0 ? "more" : "less") than last time."
        }
    }
}

/// Tells you every evening when it is time for bed.
enum Reminder {
    static var isOn: Bool { UserDefaults.standard.bool(forKey: "bedtime") }
    static func turn(_ on: Bool, _ bed: DiaryDay.Bed?) async -> Bool {
        var isAllowed = on
        if on { isAllowed = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false }
        UserDefaults.standard.set(isAllowed, forKey: "bedtime")
        plan(bed)
        return isAllowed
    }
    static func plan(_ bed: DiaryDay.Bed?) {
        let center = UNUserNotificationCenter.current()
        guard isOn, let bed else { if !isOn { center.removePendingNotificationRequests(withIdentifiers: ["bedtime"]) }; return }
        let c = UNMutableNotificationContent()
        c.title = "Time to wind down"
        c.body = "Your best time to sleep is \(bed.start.formatted(.english.hour().minute()))."
        c.sound = .default
        // It comes back every day, also when the app isn't opened.
        let at = Calendar.current.dateComponents([.hour, .minute], from: bed.start.addingTimeInterval(-1800))
        center.add(UNNotificationRequest(identifier: "bedtime", content: c, trigger: UNCalendarNotificationTrigger(dateMatching: at, repeats: true)))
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
