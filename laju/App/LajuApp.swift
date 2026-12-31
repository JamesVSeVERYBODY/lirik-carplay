import LajuKit
import SwiftUI

@main struct LajuApp: App {
    @State private var model = Model()
    @Environment(\.scenePhase) private var phase

    init() { Typeface.load() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(\.locale, Locale(identifier: "en_GB"))
                .preferredColorScheme(.dark)
                .tint(.peach)
                .onOpenURL { model.open($0) }
                .onChange(of: Wish.shared.sport, initial: true) { _, sport in
                    guard let sport else { return }
                    Wish.shared.sport = nil
                    model.begin(sport, .free)
                }
        }
        .onChange(of: phase, initial: true) { _, now in
            if now == .active { model.wake() } else if now == .background { model.sleep() }
        }
    }
}

struct RootView: View {
    @Environment(Model.self) private var model

    var body: some View {
        @Bindable var model = model
        ZStack {
            Color.ground.ignoresSafeArea()
            if model.engine.isRunning { LiveScreen() } else {
                TabView(selection: $model.page) {
                    Tab("Today", systemImage: "sun.max.fill", value: Model.Page.today) { TodayScreen() }
                    Tab("Diary", systemImage: "book.fill", value: Model.Page.diary) { DiaryScreen() }
                    Tab("Training", systemImage: "calendar", value: Model.Page.training) { TrainingScreen() }
                    Tab("Trends", systemImage: "chart.xyaxis.line", value: Model.Page.trends) { TrendsScreen() }
                    Tab("Settings", systemImage: "gearshape.fill", value: Model.Page.settings) { SettingsScreen() }
                }
            }
            if let start = model.countdown { CountdownScreen(start: start).transition(.opacity) }
        }
        .sheet(isPresented: $model.isChoosing) { ChooseSheet() }
        .sheet(item: $model.opened) { SummarySheet(workout: $0) }
        .sheet(isPresented: $model.isConnecting) { ConnectSheet() }
        .sheet(item: $model.detail) { DetailSheet(detail: $0) }
        .alert(model.interrupted.map { "\($0.sport.name) was cut off at \($0.end.formatted(.english.hour().minute()))" } ?? "", isPresented: Binding(get: { model.interrupted != nil && model.countdown == nil }, set: { _ in })) {
            Button("Keep going") { model.goOn() }
            Button("Save it") { model.keepInterrupted() }
        } message: { Text("Laju was closed in the middle of it. If you're still at it, the clock counts the time in between.") }
    }
}
