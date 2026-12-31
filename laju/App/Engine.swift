import ActivityKit
import CoreLocation
import LajuKit
import UIKit

/// Runs a workout: place, pace, heart rate, calories, the voice and the card on the Lock Screen.
@MainActor @Observable final class Engine: NSObject, @preconcurrency CLLocationManagerDelegate {
    private(set) var isRunning = false
    private(set) var live = Live()
    private(set) var route: [CLLocationCoordinate2D] = []
    var draft = Workout.GymSet(exercise: "", kg: 20, reps: 8, peak: 0)
    let strap = Strap()

    @ObservationIgnored var profile = Profile()
    @ObservationIgnored var changed: () -> Void = {}
    @ObservationIgnored private let places = CLLocationManager()
    @ObservationIgnored private let voice = Voice()
    @ObservationIgnored private var workout = Workout(sport: .run, start: .now)
    @ObservationIgnored private var track = Track()
    @ObservationIgnored private var wantsPlace = false
    /// Keeps the app running behind the Lock Screen, also with the location allowed only while the app is in use.
    @ObservationIgnored private var background: CLBackgroundActivitySession?
    @ObservationIgnored private var base = (meters: 0.0, climb: 0.0)  // From before the app was closed in the middle.
    @ObservationIgnored private var told = 0       // How much of the aim was announced: 1 is half, 2 is all.
    @ObservationIgnored private var hasRested = false
    @ObservationIgnored private var tracedAt = Date.distantPast
    @ObservationIgnored private var origin: CLLocation?
    @ObservationIgnored private var fixedAt = Date.distantPast
    @ObservationIgnored private var clock: Timer?
    @ObservationIgnored private var tickedAt = Date.now
    @ObservationIgnored private var beats = (sum: 0.0, count: 0.0)
    @ObservationIgnored private var split = (seconds: 0.0, sum: 0.0, count: 0.0)
    @ObservationIgnored private var lapFrom = (seconds: 0.0, meters: 0.0)
    @ObservationIgnored private var peak = 0
    @ObservationIgnored private var setAt: Date?
    @ObservationIgnored private var stillFor = 0.0
    @ObservationIgnored private var offFor = 0.0
    @ObservationIgnored private var toldAt = Date.distantPast
    @ObservationIgnored private var card: Activity<LajuAttributes>?
    @ObservationIgnored private var sent: LajuAttributes.ContentState?
    @ObservationIgnored private var sentAt = Date.distantPast
    @ObservationIgnored private var savedAt = Date.distantPast

    var usesStrap: Bool { get { access(keyPath: \.usesStrap); return UserDefaults.standard.bool(forKey: "usesStrap") } set { withMutation(keyPath: \.usesStrap) { UserDefaults.standard.set(newValue, forKey: "usesStrap") }; newValue ? strap.start() : strap.stop() } }
    var speaks: Bool { get { access(keyPath: \.speaks); return !UserDefaults.standard.bool(forKey: "silent") } set { withMutation(keyPath: \.speaks) { UserDefaults.standard.set(!newValue, forKey: "silent") } } }
    var autoPauses: Bool { get { access(keyPath: \.autoPauses); return !UserDefaults.standard.bool(forKey: "noAutoPause") } set { withMutation(keyPath: \.autoPauses) { UserDefaults.standard.set(!newValue, forKey: "noAutoPause") } } }

    /// Seconds of rest between sets. 0 counts up without an end.
    var rest: Int { get { access(keyPath: \.rest); return UserDefaults.standard.object(forKey: "rest") as? Int ?? 90 } set { withMutation(keyPath: \.rest) { UserDefaults.standard.set(newValue, forKey: "rest") } } }

    override init() {
        super.init()
        places.delegate = self
        places.pausesLocationUpdatesAutomatically = false
        if usesStrap { strap.start() }
    }

    var active: Board.Active? {
        isRunning ? .init(sport: live.sport, since: Date.now.addingTimeInterval(-live.seconds), paused: live.isPaused || live.isAutoPaused ? live.seconds : nil) : nil
    }

    // MARK: Start and finish

    /// During the countdown, so the first place is there when the clock starts.
    func prepare(_ sport: Sport) {
        live = Live()
        live.sport = sport
        live.maxBpm = profile.maxBpm()
        if places.authorizationStatus == .notDetermined { places.requestWhenInUseAuthorization() }
        // Indoors the place doesn't matter, but without it iOS stops the app, and the card, once the phone locks.
        // Since iOS 16.4 anything rougher than 100 meters doesn't count as a reason to go on.
        places.desiredAccuracy = sport.usesGPS ? kCLLocationAccuracyBest : kCLLocationAccuracyHundredMeters
        places.distanceFilter = kCLDistanceFilterNone
        places.activityType = sport == .ride ? .otherNavigation : .fitness
        wantsPlace = true
        listen()
        if usesStrap { strap.start() }
    }
    func standDown() { if !isRunning { wantsPlace = false; places.stopUpdatingLocation(); places.allowsBackgroundLocationUpdates = false; background?.invalidate(); background = nil } }

    func start(_ sport: Sport, _ kind: RunKind, aim: Aim?, lastSet: Workout.GymSet?) {
        workout = Workout(sport: sport, start: .now)
        live.sport = sport
        live.kind = sport == .run ? kind : .free
        live.target = live.kind.zone(0)
        live.aim = aim
        workout.aim = aim
        workout.trace = []
        base = (0, 0); told = 0
        track = Track(); route = []; origin = nil
        beats = (0, 0); split = (0, 0, 0); lapFrom = (0, 0); peak = 0; setAt = nil; stillFor = 0; offFor = 0
        if let lastSet { draft = lastSet }
        tickedAt = .now
        run()
        if live.kind == .intervals { voice.say("Warm up, 8 minutes easy.") }
    }

    /// Goes on with a workout that was cut off when the app was closed. The clock counts the time in between.
    func resume(_ old: Workout) {
        prepare(old.sport)
        workout = old
        live.aim = old.aim
        live.seconds = old.seconds; live.meters = old.meters; live.climb = old.climb; live.calories = old.calories; live.sets = old.sets
        live.lap = old.laps.count + 1
        base = (old.meters, old.climb)
        told = live.aimed.map { $0 >= 1 ? 2 : $0 >= 0.5 ? 1 : 0 } ?? 0
        track = Track(); origin = nil
        route = old.route.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
        let known = old.zones.reduce(0, +)
        beats = (Double(old.average) * known, known)
        split = (max(0, old.seconds - old.splits.map(\.seconds).reduce(0, +)), 0, 0)
        lapFrom = (old.laps.map(\.seconds).reduce(0, +), old.laps.map(\.meters).reduce(0, +))
        peak = 0; setAt = nil; stillFor = 0; offFor = 0
        if let s = old.sets.last { draft = s }
        tickedAt = old.end
        run()
    }

    private func run() {
        voice.isOn = speaks
        isRunning = true
        clock?.invalidate()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        RunLoop.main.add(t, forMode: .common)
        clock = t
        tick()
        showCard()
        changed()
    }

    func finish() -> Workout? {
        guard isRunning else { return nil }
        tick()
        isRunning = false
        clock?.invalidate()
        clock = nil
        standDown()
        fill()
        if !workout.laps.isEmpty { workout.laps.append(.init(seconds: live.seconds - lapFrom.seconds, meters: live.meters - lapFrom.meters)) }
        Disk.write(Workout?.none, "running")
        let old = card
        card = nil
        Task { await old?.end(nil, dismissalPolicy: .immediate) }
        return workout
    }

    func pause() {
        tick()
        if live.isAutoPaused { live.isAutoPaused = false; live.isPaused = false } else { live.isPaused.toggle() }
        stillFor = 0
        track.lift()
        sendCard(now: true)
        changed()
    }
    func lap() {
        let seconds = live.seconds - lapFrom.seconds
        guard seconds > 1 else { return }
        workout.laps.append(.init(seconds: seconds, meters: live.meters - lapFrom.meters))
        lapFrom = (live.seconds, live.meters)
        live.lap += 1
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        voice.say("Lap \(live.lap - 1), \(Self.spoken(seconds)).")
    }
    func addSet() {
        var s = draft
        s.id = UUID()
        s.exercise = s.exercise.trimmingCharacters(in: .whitespaces)
        s.peak = peak
        live.sets.append(s)
        peak = 0
        setAt = .now
        hasRested = false
        live.restedFor = 0
        live.restFor = rest > 0 ? Double(rest) : nil
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        save()
        sendCard(now: true)
    }

    // MARK: Every second

    private func tick() {
        guard isRunning else { return }
        let now = Date.now, dt = max(0, now.timeIntervalSince(tickedAt))
        tickedAt = now
        if dt > 30 { workout.asleep = (workout.asleep ?? 0) + dt }
        live.bpm = usesStrap ? strap.bpm : nil
        live.zone = live.bpm.map { profile.zone($0) }
        if live.sport.usesGPS {
            live.kmh = now.timeIntervalSince(fixedAt) < 6 ? track.kmh : 0
            live.gps = isForbidden ? .off : now.timeIntervalSince(fixedAt) < 12 ? .good : .searching
            // Standing at a light. Without GPS nobody knows, so the clock goes on.
            if autoPauses, !live.isPaused || live.isAutoPaused, live.gps == .good {
                stillFor = track.kmh < 1.2 ? stillFor + dt : 0
                let isStill = stillFor > 6
                if isStill != live.isAutoPaused { live.isAutoPaused = isStill; live.isPaused = isStill; sendCard(now: true); changed() }
            } else if live.isAutoPaused { live.isAutoPaused = false; live.isPaused = false }
        } else { live.gps = isForbidden ? .off : .good }
        if let setAt {
            let rested = now.timeIntervalSince(setAt)
            live.restedFor = rested
            if let all = live.restFor, rested >= all, !hasRested {
                hasRested = true
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                // Back from a long sleep there is nothing left to say.
                if rested < all + 20, !live.isPaused { voice.say("Rest is over.") }
            }
        }
        if !live.isPaused {
            live.seconds += dt
            split.seconds += dt
            live.calories += dt / 60 * (live.bpm.map { Energy.perMinute(bpm: $0, profile: profile) } ?? Energy.perMinute(sport: live.sport, kmh: dt > 30 ? live.meters / max(1, live.seconds) * 3.6 : live.kmh, profile: profile))
            if let b = live.bpm, let z = live.zone {
                beats.sum += Double(b) * dt; beats.count += dt
                split.sum += Double(b) * dt; split.count += dt
                workout.zones[z - 1] += dt
                workout.maximum = max(workout.maximum, b)
                peak = max(peak, b)
            }
            if let b = live.bpm, now.timeIntervalSince(tracedAt) >= 10 { tracedAt = now; workout.trace = (workout.trace ?? []) + [b] }
            coach(dt)
            cheer()
        }
        if now.timeIntervalSince(savedAt) > 10 { save() }
        sendCard(now: false)
    }

    private func cheer() {
        guard let aim = live.aim, let part = live.aimed else { return }
        let step = part >= 1 ? 2 : part >= 0.5 ? 1 : 0
        guard step > told else { return }
        told = step
        if step == 2 { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        voice.say(step == 1 ? "Halfway." : "\(aim.kind == .distance ? "\(aim.value.formatted()) kilometers" : aim.kind == .time ? "\(Int(aim.value)) minutes" : "\(Int(aim.value)) calories") done. Well done.")
    }

    private func coach(_ dt: Double) {
        let target = live.kind.zone(live.seconds)
        if target != live.target {
            live.target = target
            offFor = 0
            if live.kind == .intervals { voice.say(target == 4 ? "Hard, 3 minutes." : live.seconds > 1900 ? "Done. Cool down." : "Easy, 2 minutes.") }
        }
        guard let z = live.zone, let t = target, live.seconds > 180 || live.kind == .intervals else { return }
        offFor = z == t ? 0 : offFor + dt
        // The heart needs a while to follow, and nobody wants to hear it all the time.
        if offFor > 40, Date.now.timeIntervalSince(toldAt) > 90 { toldAt = .now; offFor = 0; voice.say(z > t ? "Ease off." : "Pick it up.") }
    }

    private func fill() {
        workout.end = .now
        workout.seconds = live.seconds
        workout.meters = live.meters
        workout.climb = live.climb
        workout.calories = live.calories
        workout.average = beats.count > 0 ? Int((beats.sum / beats.count).rounded()) : 0
        workout.sets = live.sets
    }
    private func save() { savedAt = .now; fill(); Disk.write(workout, "running") }

    // MARK: Place

    private var isForbidden: Bool { [.denied, .restricted].contains(places.authorizationStatus) }
    private func listen() {
        guard [.authorizedWhenInUse, .authorizedAlways].contains(places.authorizationStatus) else { return }
        places.allowsBackgroundLocationUpdates = true
        places.showsBackgroundLocationIndicator = true
        places.startUpdatingLocation()
        if background == nil { background = CLBackgroundActivitySession() }
    }
    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) { if wantsPlace { listen() } }
    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {}
    func locationManager(_ m: CLLocationManager, didUpdateLocations all: [CLLocation]) {
        // iOS wakes the app for this, so use it: the timer may have been held back.
        if isRunning, Date.now.timeIntervalSince(tickedAt) > 1.5 { tick() }
        guard live.sport.usesGPS else { return }
        for p in all where p.horizontalAccuracy >= 0 && p.horizontalAccuracy <= 30 && abs(p.timestamp.timeIntervalSinceNow) < 15 {
            fixedAt = .now
            live.gps = .good
            guard isRunning, p.timestamp >= workout.start, !live.isPaused || live.isAutoPaused else { continue }
            if origin == nil { origin = p }
            let o = origin!.coordinate, c = p.coordinate
            let counts = track.add(x: (c.longitude - o.longitude) * 111_320 * cos(o.latitude * .pi / 180), y: (c.latitude - o.latitude) * 110_574,
                                   time: p.timestamp.timeIntervalSince1970, accuracy: p.horizontalAccuracy, altitude: p.verticalAccuracy > 0 && p.verticalAccuracy < 12 ? p.altitude : nil,
                                   speed: p.speed >= 0 && p.speedAccuracy >= 0 && p.speedAccuracy < 2 ? p.speed : nil)
            live.meters = base.meters + track.meters
            live.climb = base.climb + track.climb
            guard counts else { continue }
            if route.last.map({ CLLocation(latitude: $0.latitude, longitude: $0.longitude).distance(from: p) > 8 }) ?? true {
                route.append(c)
                workout.route.append(.init(latitude: c.latitude, longitude: c.longitude, zone: live.zone ?? 0))
            }
            if Int(live.meters / 1000) > workout.splits.count { closeSplit() }
        }
    }
    private func closeSplit() {
        let bpm = split.count > 0 ? Int((split.sum / split.count).rounded()) : 0
        workout.splits.append(.init(seconds: split.seconds, bpm: bpm))
        let n = workout.splits.count
        // On the bike every kilometer would be too much.
        if live.sport != .ride || n % 5 == 0 {
            voice.say("\(n) kilometer\(n == 1 ? "" : "s"). " + (live.sport != .ride ? "\(Self.spoken(split.seconds)). " : "\(Int(live.meters / max(1, live.seconds) * 3.6)) per hour. ") + (bpm > 0 ? "Heart rate \(bpm)." : ""))
        }
        split = (0, 0, 0)
    }
    private static func spoken(_ seconds: Double) -> String {
        let s = Int(seconds.rounded()), m = s / 60
        return (m > 0 ? "\(m) minute\(m == 1 ? "" : "s") " : "") + (s % 60 > 0 || m == 0 ? "\(s % 60)" + (m == 0 ? " seconds" : "") : "")
    }

    // MARK: The card on the Lock Screen

    private var state: LajuAttributes.ContentState {
        let l = live
        return .init(since: Date.now.addingTimeInterval(-l.seconds), paused: l.isPaused ? l.seconds : nil, pace: l.pace, kmh: l.kmh, km: l.meters / 1000, calories: Int(l.calories),
                     bpm: l.bpm, zone: l.zone, cue: l.cue, sets: l.sets.count, restSince: setAt)
    }
    private func showCard() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let s = state
        sent = s; sentAt = .now
        card = try? Activity.request(attributes: LajuAttributes(sport: live.sport), content: .init(state: s, staleDate: nil))
    }
    private func sendCard(now: Bool) {
        guard let card, now || Date.now.timeIntervalSince(sentAt) >= 3 else { return }
        var s = state
        // The clock runs by itself. Only what else changed is worth an update.
        if let sent, abs(sent.since.timeIntervalSince(s.since)) < 1.5 { s.since = sent.since }
        guard s != sent else { return }
        sent = s; sentAt = .now
        Task { await card.update(.init(state: s, staleDate: nil)) }
    }
    /// Cards that stayed behind when the app was closed in the middle.
    func clearCards() { Task { for a in Activity<LajuAttributes>.activities where a.id != card?.id { await a.end(nil, dismissalPolicy: .immediate) } } }
}
