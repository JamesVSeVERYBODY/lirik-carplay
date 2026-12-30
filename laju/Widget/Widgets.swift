import AppIntents
import LajuKit
import SwiftUI
import WidgetKit

@main struct LajuWidgets: WidgetBundle {
    var body: some Widget {
        StepsWidget()
        BurnWidget()
        SleepWidget()
        StartWidget()
        AllWidget()
        ReadyWidget()
        HeartWidget()
        WeekWidget()
        Controls().body
        WorkoutCard()
    }
}

/// A bundle holds ten widgets at most, so the controls come as one group.
struct Controls: WidgetBundle {
    var body: some Widget {
        RunControl()
        GymControl()
    }
}

private func widget<V: View, B: View>(_ kind: String, _ name: String, _ about: String, _ families: [WidgetFamily], _ url: URL?,
                                      ground: @escaping (Moment) -> B, @ViewBuilder _ view: @escaping (Moment) -> V) -> some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: Provider()) { m in
        view(m).environment(\.locale, Locale(identifier: "en_GB")).widgetURL(url).containerBackground(for: .widget) { ground(m) }
    }
    .configurationDisplayName(name)
    .description(about)
    .supportedFamilies(families)
    .contentMarginsDisabled()
}

struct StepsWidget: Widget {
    var body: some WidgetConfiguration {
        widget("Steps", "Steps", "Today's steps, hour by hour.", [.systemSmall, .accessoryCircular], Address.home, ground: { _ in StepsTile.background }) { m in
            Family { small in if small { StepsTile(m.board, now: m.date) } else { RingFace.steps(m.board, m.date) } }
        }
    }
}
struct BurnWidget: Widget {
    var body: some WidgetConfiguration {
        widget("Burned", "Burned", "Calories today. The tile fills up as you go.", [.systemSmall, .accessoryCircular], Address.home, ground: { BurnTile($0.board, now: $0.date).background }) { m in
            Family { small in if small { BurnTile(m.board, now: m.date) } else { RingFace.burned(m.board, m.date) } }
        }
    }
}
struct SleepWidget: Widget {
    var body: some WidgetConfiguration {
        widget("Sleep", "Sleep", "Last night, and how well you recovered.", [.systemMedium, .accessoryRectangular], Address.trends, ground: { _ in Color.ground }) { m in
            Family { home in if home { SleepTile(m.board, now: m.date) } else { SleepLine(m.board, now: m.date) } }
        }
    }
}
struct StartWidget: Widget {
    var body: some WidgetConfiguration {
        widget("Start", "Start", "Run, gym or ride with one tap.", [.systemMedium], nil, ground: { StartTile($0.board).background }) { StartTile($0.board) }
    }
}
struct AllWidget: Widget {
    var body: some WidgetConfiguration {
        widget("All", "Everything", "Steps, calories, sleep and the start buttons in one.", [.systemLarge], Address.home, ground: { _ in Color.ground }) { AllTile($0.board, now: $0.date) }
    }
}
struct ReadyWidget: Widget {
    var body: some WidgetConfiguration {
        widget("Ready", "Push or rest", "What your body is up for today.", [.systemSmall], Address.home, ground: { _ in Color.ground }) { ReadyTile($0.board, now: $0.date) }
    }
}
struct HeartWidget: Widget {
    var body: some WidgetConfiguration {
        widget("Heart", "Heart", "Today's heart rate, from the last sync.", [.systemSmall], Address.trends, ground: { _ in Color.ground }) { HeartTile($0.board, now: $0.date) }
    }
}
struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        widget("Week", "Last 7 days", "What you did, day by day.", [.systemSmall], Address.trends, ground: { _ in Color.ground }) { WeekTile($0.board, now: $0.date) }
    }
}

/// Tells the Home Screen from the Lock Screen.
private struct Family<V: View>: View {
    @Environment(\.widgetFamily) private var family
    @ViewBuilder var view: (Bool) -> V
    var body: some View { view(family == .systemSmall || family == .systemMedium || family == .systemLarge) }
}

struct RunControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "StartRun") { ControlWidgetButton(action: StartRun()) { Label("Run", systemImage: Sport.run.symbol) } }
            .displayName("Start a run")
    }
}
struct GymControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "StartGym") { ControlWidgetButton(action: StartGym()) { Label("Gym", systemImage: Sport.gym.symbol) } }
            .displayName("Start the gym")
    }
}
