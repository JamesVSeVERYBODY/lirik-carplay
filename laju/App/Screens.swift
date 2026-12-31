import LajuKit
import MapKit
import SwiftUI

struct TodayScreen: View {
    @Environment(Model.self) private var model
    var body: some View {
        TimelineView(.everyMinute) { t in
            GeometryReader { g in
                ScrollView {
                    VStack(spacing: 14) {
                        VStack(spacing: 14) {
                            TodayFace(model.board, now: t.date, message: message,
                                      start: { $0 == .run ? model.choose(.run) : $0 == .other ? model.choose(.walk) : model.begin($0, .free) }, plan: { model.begin(.run, $0) }, detail: { model.detail = $0 })
                            if !model.isConnected { Button("Connect Polar") { model.isConnecting = true }.buttonStyle(WideButton(.peach, .night, height: 58)) }
                        }
                        .frame(minHeight: max(0, g.size.height - 24))
                        if AheadFace.hasAny(model.diary, t.date) { AheadFace(model.diary, now: t.date) }
                    }
                    .padding(.horizontal, 24).padding(.vertical, 12)
                }
                .refreshable { await model.refreshAll() }
            }
        }
        .background(Color.ground)
    }
    private var message: String? { model.message ?? (model.isConnected ? nil : "Connect Polar to see your steps, sleep and recovery. Workouts already work without it.") }
}

struct DiaryScreen: View {
    @Environment(Model.self) private var model
    var body: some View {
        ScrollView {
            DiaryFace(day: model.day, now: .now, diary: model.diary, goals: model.goals, sessions: model.sessions,
                      go: { d in withAnimation(.snappy) { model.day = min(d, .now) } }, open: { model.opened = $0 }, detail: { model.detail = $0 })
                .padding(.horizontal, 24).padding(.vertical, 12)
        }
        .refreshable { await model.refreshAll() }
        .background(Color.ground)
        // A swipe sideways goes to the next day.
        .simultaneousGesture(DragGesture(minimumDistance: 40).onEnded { g in
            guard abs(g.translation.width) > 80, abs(g.translation.width) > abs(g.translation.height) * 2 else { return }
            withAnimation(.snappy) { model.day = min(Day.before(model.day, days: g.translation.width > 0 ? 1 : -1), .now) }
        })
    }
}

struct TrainingScreen: View {
    @Environment(Model.self) private var model
    var body: some View {
        ScrollView {
            TrainingFace(month: model.month, now: .now, diary: model.diary, sessions: model.sessions, go: { model.month = $0 }, open: { model.opened = $0 })
                .padding(.horizontal, 24).padding(.vertical, 12)
        }
        .refreshable { await model.refreshAll() }
        .background(Color.ground)
    }
}

struct TrendsScreen: View {
    @Environment(Model.self) private var model
    @State private var span = TrendsFace.Span.month
    var body: some View {
        ScrollView { TrendsFace(model.board, diary: model.diary, sessions: model.sessions, now: .now, span: span) { span = $0 }.padding(.horizontal, 24).padding(.vertical, 12) }
            .refreshable { await model.refreshAll() }
            .background(Color.ground)
    }
}

struct DetailSheet: View {
    @Environment(Model.self) private var model
    @Environment(\.dismiss) private var dismiss
    let detail: Detail
    var body: some View {
        ScrollView {
            VStack(spacing: 30) {
                switch detail {
                case .sleep(let key): SleepFace(day(key), past: past(key), bed: model.diary.days[key]?.bed ?? model.diary.bedtime(.now))
                case .recovery(let key): RecoveryFace(day(key), past: past(key))
                }
                Button("Done") { dismiss() }.buttonStyle(WideButton(.peach, .night, height: 58))
            }
            .padding(24).padding(.top, 8)
        }
        .presentationBackground(Color.ground)
    }
    private func day(_ key: String) -> DiaryDay { model.diary.days[key] ?? DiaryDay(day: key) }
    private func past(_ key: String) -> [DiaryDay] { model.diary.last(28, until: Day.date(key) ?? .now) }
}

struct SummarySheet: View {
    @Environment(Model.self) private var model
    @Environment(\.dismiss) private var dismiss
    let workout: Workout
    @State private var isAsking = false
    @State private var note = ""
    @State private var picture: UIImage?
    // The band's figures may come in while this is open.
    private var now: Workout { model.sessions.first { $0.id == workout.id } ?? workout }
    var body: some View {
        let w = now
        ScrollView {
            VStack(spacing: 24) {
                SummaryFace(w, compare: model.compare(w), profile: model.profile)
                if w.isBandOnly != true { feeling(w) }
                HStack(spacing: 10) {
                    Button("Done") { dismiss() }.buttonStyle(WideButton(.peach, .night, height: 58))
                    if let picture {
                        ShareLink(item: Image(uiImage: picture), preview: SharePreview(w.name, image: Image(uiImage: picture))) { Text("Share") }
                            .buttonStyle(WideButton(.peach, .night, outline: true, height: 58)).frame(width: 120)
                    }
                }
                if w.isBandOnly != true { Button("Delete workout", role: .destructive) { isAsking = true }.font(.sofia(17, .bold)).foregroundStyle(Color.warning).frame(height: 44) }
            }
            .padding(24).padding(.top, 8)
        }
        .scrollDismissesKeyboard(.interactively)
        .presentationBackground(Color.ground)
        .task {
            note = w.note ?? ""
            let r = ImageRenderer(content: ShareFace(w))
            r.scale = 3
            picture = r.uiImage
        }
        .onDisappear { if note != (now.note ?? "") { model.change(workout.id) { $0.note = note.isEmpty ? nil : note } } }
        .confirmationDialog("Delete this workout from Laju?", isPresented: $isAsking, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { model.delete(workout) }
        }
    }
    private func feeling(_ w: Workout) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("How hard was it?").font(.sofia(19, .heavy))
                Spacer()
                if let e = w.effort { Text(["Very easy", "Easy", "Easy", "Moderate", "Moderate", "Hard", "Hard", "Very hard", "Very hard", "All out"][min(9, max(0, e - 1))]).font(.sofia(17)).foregroundStyle(Color.rose) }
            }
            HStack(spacing: 4) {
                ForEach(1..<11) { n in
                    let on = n <= (w.effort ?? 0)
                    Button { model.change(w.id) { $0.effort = $0.effort == n ? nil : n } } label: {
                        Text(String(n)).font(.sofia(16, .heavy)).foregroundStyle(on ? Color.night : Color.cream).frame(maxWidth: .infinity).frame(height: 44)
                            .background(on ? Color.coral : Color.raised, in: RoundedRectangle(cornerRadius: 9)).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel("\(n) of 10")
                }
            }
            TextField("", text: $note, prompt: Text("A note, if you like").foregroundStyle(Color.rose), axis: .vertical).lineLimit(1...4).font(.sofia(18))
                .padding(.horizontal, 16).padding(.vertical, 15).background(Color.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .foregroundStyle(Color.cream)
    }
}

/// What to do, and how far.
struct ChooseSheet: View {
    @Environment(Model.self) private var model
    @State private var kind = RunKind.free
    @State private var aim: Aim?
    private var kinds: [Aim.Kind] { model.chosen.usesGPS ? Aim.Kind.allCases : [.time, .calories] }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Headline(model.chosen.name, 64).foregroundStyle(Color.peach).padding(.horizontal, 24)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { ForEach(Sport.allCases) { sport($0) } }.padding(.horizontal, 24)
            }
            .padding(.top, 14)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if model.chosen == .run {
                        VStack(spacing: 8) { ForEach([RunKind.free, .easy, .steady, .intervals]) { row($0) } }
                        Text(model.engine.usesStrap ? "The screen takes the color of your zone, and the voice tells you when to change." : "Zones need a heart rate strap, turn it on in Settings. Intervals still work, by the clock.")
                            .font(.sofia(16)).foregroundStyle(Color.rose).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
                    }
                    Text("Aim").font(.sofia(20, .heavy)).padding(.top, model.chosen == .run ? 20 : 4)
                    HStack(spacing: 6) {
                        chip("None", isOn: aim == nil) { aim = nil }
                        ForEach(kinds) { k in chip(k.name, isOn: aim?.kind == k) { if aim?.kind != k { aim = Aim(k, k.usual) } } }
                    }
                    .padding(.top, 10)
                    if let a = aim {
                        HStack {
                            StepButton(symbol: "minus", name: "Less") { aim?.value = max(a.kind.step, a.value - a.kind.step) }
                            Spacer()
                            Figure(a.text, 60)
                            Spacer()
                            StepButton(symbol: "plus", name: "More") { aim?.value = min(a.kind.most, a.value + a.kind.step) }
                        }
                        .padding(.top, 20)
                    }
                }
                .padding(.horizontal, 24).padding(.top, 18).padding(.bottom, 12)
            }
            Button("Start") { model.begin(model.chosen, model.chosen == .run ? kind : .free, aim: aim) }.buttonStyle(WideButton(.coral, .night)).padding(.horizontal, 24)
        }
        .foregroundStyle(Color.cream)
        .padding(.top, 34).padding(.bottom, 16)
        .presentationDetents([.large])
        .presentationBackground(Color.ground)
        .onChange(of: model.chosen) { if aim?.kind == .distance, !model.chosen.usesGPS { aim = nil } }
    }
    private func sport(_ s: Sport) -> some View {
        let on = s == model.chosen
        return Button { model.chosen = s } label: {
            VStack(spacing: 7) { Image(systemName: s.symbol).font(.system(size: 23, weight: .bold)).frame(height: 28); Text(s.name).font(.sofia(14, .bold)) }
                .foregroundStyle(on ? Color.night : Color.cream).frame(width: 84, height: 76)
                .background(on ? Color.peach : Color.raised, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func row(_ k: RunKind) -> some View {
        Button { kind = k } label: {
            HStack {
                Text(k.name).font(.sofia(19, .heavy))
                Spacer()
                Text(k.about).font(.sofia(16))
                Image(systemName: kind == k ? "checkmark.circle.fill" : "circle").font(.system(size: 21))
            }
            .foregroundStyle(kind == k ? Color.night : Color.cream)
            .padding(.horizontal, 18).frame(height: 52)
            .background(kind == k ? Color.peach : Color.raised, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain).accessibilityAddTraits(kind == k ? .isSelected : [])
    }
    private func chip(_ name: String, isOn: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(name).font(.sofia(16, .bold)).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(isOn ? Color.night : Color.cream).frame(maxWidth: .infinity).frame(height: 46)
                .background(isOn ? Color.peach : Color.raised, in: Capsule())
        }
        .buttonStyle(.plain).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct StepButton: View {
    let symbol: String, name: String, action: () -> Void
    var body: some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 20, weight: .heavy)).frame(width: 54, height: 54).background(Color.raised, in: Circle()).contentShape(Circle()) }
            .buttonStyle(.plain).buttonRepeatBehavior(.enabled).accessibilityLabel(name)
    }
}

struct CountdownScreen: View {
    @Environment(Model.self) private var model
    let start: Model.Start
    @State private var left = 3
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { Text(start.kind == .free ? start.sport.name : "\(start.kind.name) run"); Spacer(); Image(systemName: start.sport.symbol) }.font(.sofia(20, .bold))
            Spacer()
            Figure(String(left), 420).contentTransition(.numericText(countsDown: true)).frame(maxWidth: .infinity)
            Spacer()
            Button("Cancel") { model.cancel() }.buttonStyle(WideButton(.night, .amber, outline: true))
        }
        .foregroundStyle(Color.night)
        .padding(24)
        .background(Color.amber.ignoresSafeArea())
        .task {
            while left > 1 { do { try await Task.sleep(for: .seconds(1)) } catch { return }; withAnimation { left -= 1 }; UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
            model.go()
        }
    }
}

struct LiveScreen: View {
    @Environment(Model.self) private var model
    @State private var isAsking = false
    var body: some View {
        @Bindable var engine = model.engine
        Group {
            if engine.live.sport.usesGPS {
                RoadFace(engine.live, pause: engine.pause, lap: engine.lap, finish: { isAsking = true }) { RouteMap(route: engine.route, isOff: engine.live.gps == .off) }
            } else {
                GymFace(engine.live, draft: $engine.draft, last: model.last(engine.draft.exercise), pause: engine.pause, done: engine.addSet, finish: { isAsking = true })
            }
        }
        .confirmationDialog(engine.live.seconds < 30 ? "Too short to save. End it?" : "Finish and save?", isPresented: $isAsking, titleVisibility: .visible) {
            Button(engine.live.seconds < 30 ? "End" : "Finish") { model.finish() }
            Button("Keep going", role: .cancel) {}
        }
    }
}

/// Where you are, and the way so far.
struct RouteMap: View {
    let route: [CLLocationCoordinate2D], isOff: Bool
    @State private var camera = MapCameraPosition.userLocation(fallback: .automatic)
    var body: some View {
        if isOff {
            VStack(spacing: 10) {
                Text("Laju can't see where you are, so there is no pace or distance.").multilineTextAlignment(.center)
                if let url = URL(string: UIApplication.openSettingsURLString) { Link("Allow location in Settings", destination: url).font(.sofia(17, .heavy)) }
            }
            .font(.sofia(17)).padding(20).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black.opacity(0.1))
        } else {
            Map(position: $camera) {
                if route.count > 1 {
                    MapPolyline(coordinates: route).stroke(Color.night, style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                    MapPolyline(coordinates: route).stroke(Color.coral, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                }
                UserAnnotation()
            }
            .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
            .mapControls { MapUserLocationButton() }
        }
    }
}
