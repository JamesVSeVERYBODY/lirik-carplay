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
                        TodayFace(model.board, now: t.date, message: message,
                                  start: { $0 == .run ? model.isChoosing = true : model.begin($0, .free) }, plan: { model.begin(.run, $0) })
                        if !model.isConnected { Button("Connect Polar") { model.isConnecting = true }.buttonStyle(WideButton(.peach, .night, height: 58)) }
                    }
                    .padding(.horizontal, 24).padding(.vertical, 12)
                    .frame(minHeight: g.size.height)
                }
                .refreshable { await model.refresh(force: true) }
            }
        }
        .background(Color.ground)
    }
    private var message: String? { model.message ?? (model.isConnected ? nil : "Connect Polar to see your steps, sleep and recovery. Workouts already work without it.") }
}

struct TrendsScreen: View {
    @Environment(Model.self) private var model
    var body: some View {
        ScrollView { TrendsFace(model.board, workouts: model.workouts) { model.opened = $0 }.padding(.horizontal, 24).padding(.vertical, 12) }
            .refreshable { await model.refresh(force: true) }
            .background(Color.ground)
    }
}

struct SummarySheet: View {
    @Environment(Model.self) private var model
    @Environment(\.dismiss) private var dismiss
    let workout: Workout
    @State private var isAsking = false
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // The band's figures may come in while this is open.
                SummaryFace(model.workouts.first { $0.id == workout.id } ?? workout, compare: model.compare(workout), profile: model.profile)
                Button("Done") { dismiss() }.buttonStyle(WideButton(.peach, .night, height: 58))
                Button("Delete workout", role: .destructive) { isAsking = true }.font(.sofia(17, .bold)).foregroundStyle(Color.warning).frame(height: 44)
            }
            .padding(24).padding(.top, 8)
        }
        .presentationBackground(Color.ground)
        .confirmationDialog("Delete this workout from Laju?", isPresented: $isAsking, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { model.delete(workout) }
        }
    }
}

struct ChooseSheet: View {
    @Environment(Model.self) private var model
    @State private var kind = RunKind.free
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Headline("Run", 72).foregroundStyle(Color.peach)
            VStack(spacing: 8) {
                ForEach([RunKind.free, .easy, .steady, .intervals]) { k in
                    Button { kind = k } label: {
                        HStack {
                            Text(k.name).font(.sofia(20, .heavy))
                            Spacer()
                            Text(k.about).font(.sofia(16))
                            Image(systemName: kind == k ? "checkmark.circle.fill" : "circle").font(.system(size: 22))
                        }
                        .foregroundStyle(kind == k ? Color.night : Color.cream)
                        .padding(.horizontal, 18).frame(height: 58)
                        .background(kind == k ? Color.peach : Color.raised, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(kind == k ? .isSelected : [])
                }
            }
            .padding(.top, 18)
            Text(model.engine.usesStrap ? "The screen takes the color of your zone, and the voice tells you when to change." : "Zones need a heart rate strap, turn it on in Settings. Intervals still work, by the clock.")
                .font(.sofia(16)).foregroundStyle(Color.rose).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
            Spacer(minLength: 18)
            Button("Start run") { model.begin(.run, kind) }.buttonStyle(WideButton(.coral, .night))
            HStack(spacing: 10) {
                ForEach([Sport.ride, .gym, .other]) { s in
                    Button { model.begin(s, .free) } label: {
                        HStack(spacing: 8) { Image(systemName: s.symbol); Text(s.name) }.font(.sofia(17, .bold)).foregroundStyle(Color.cream)
                            .frame(maxWidth: .infinity).frame(height: 54).background(Color.raised, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 12)
        }
        .padding(24).padding(.top, 10)
        .presentationDetents([.height(620)])
        .presentationBackground(Color.ground)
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
