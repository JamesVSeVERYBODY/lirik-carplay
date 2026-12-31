import ActivityKit
import LajuKit
import SwiftUI
import WidgetKit

struct WorkoutCard: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LajuAttributes.self) { c in
            Card(sport: c.attributes.sport, state: c.state)
                .activityBackgroundTint(ground(c.state))
                .activitySystemActionForegroundColor(Zone.ink(c.state.zone))
                .widgetURL(Address.live)
        } dynamicIsland: { c in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { VStack(alignment: .leading, spacing: 6) { Text(c.attributes.sport.measure == .calories ? "Burned" : c.attributes.sport.measure == .speed ? "km per hour" : "Pace").font(.sofia(14)); Figure(main(c), 44) }.padding(.leading, 6) }
                DynamicIslandExpandedRegion(.trailing) { VStack(alignment: .trailing, spacing: 6) { Text(c.state.bpm == nil ? "Time" : "Heart").font(.sofia(14)); if let b = c.state.bpm { Figure(String(b), 44) } else { Clock(state: c.state, size: 44) } }.padding(.trailing, 6) }
                DynamicIslandExpandedRegion(.bottom) { Row(sport: c.attributes.sport, state: c.state).padding(.horizontal, 6) }
            } compactLeading: {
                Text(main(c)).font(.sofia(16, .heavy)).foregroundStyle(ground(c.state))
            } compactTrailing: {
                if let b = c.state.bpm { HStack(spacing: 3) { Image(systemName: "heart.fill").font(.system(size: 11)); Text(String(b)).font(.sofia(16, .heavy)) }.foregroundStyle(ground(c.state)) }
                else { Image(systemName: c.attributes.sport.symbol).foregroundStyle(ground(c.state)) }
            } minimal: {
                Image(systemName: c.attributes.sport.symbol).foregroundStyle(ground(c.state))
            }
            .widgetURL(Address.live)
            .keylineTint(ground(c.state))
        }
    }
    private func ground(_ s: LajuAttributes.ContentState) -> Color { s.bpm == nil ? .amber : Zone.color(s.zone) }
    private func main(_ c: ActivityViewContext<LajuAttributes>) -> String { LajuKitText.main(c.attributes.sport, c.state) }
}

enum LajuKitText {
    static func main(_ sport: Sport, _ s: LajuAttributes.ContentState) -> String {
        switch sport.measure {
        case .calories: "\(s.calories)"
        case .speed: String(format: "%.1f", s.kmh)
        case .pace: Show.pace(s.pace)
        }
    }
}

private struct Clock: View {
    let state: LajuAttributes.ContentState, size: CGFloat
    var body: some View {
        Group { if let p = state.paused { Text(Show.clock(p)) } else { Text(state.since, style: .timer) } }
            .font(.big(size)).lineLimit(1).minimumScaleFactor(0.5).multilineTextAlignment(.trailing)
            .padding(.top, -size * 0.23).padding(.bottom, -size * 0.28)
    }
}

private struct Row: View {
    let sport: Sport, state: LajuAttributes.ContentState
    var body: some View {
        HStack {
            if sport.usesGPS { Text("\(Show.km(state.km)) km") } else if sport != .gym { Clock(state: state, size: 24) } else { Text(state.sets == 1 ? "1 set" : "\(state.sets) sets") }
            Spacer()
            if let r = state.restSince, state.paused == nil { HStack(spacing: 4) { Text("Resting"); Text(r, style: .timer).frame(width: 52, alignment: .leading) } }
            else if state.paused != nil { Text("Paused") } else if let cue = state.cue { Text(cue) }
            Spacer()
            if sport.usesGPS { Text("\(state.calories) kcal") } else { Text(sport.name) }
        }
        .font(.sofia(17, .bold)).lineLimit(1)
    }
}

private struct Card: View {
    let sport: Sport, state: LajuAttributes.ContentState
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(sport.measure == .calories ? "Burned, kcal" : sport.measure == .speed ? "Speed, km per hour" : "Pace, min per km")
                Spacer()
                if state.bpm != nil { Image(systemName: "heart.fill"); Text("Zone \(state.zone ?? 1)") } else { Text("Time") }
            }
            .font(.sofia(15, .bold)).lineLimit(1)
            HStack(alignment: .bottom) {
                Figure(LajuKitText.main(sport, state), 76)
                Spacer(minLength: 10)
                if let b = state.bpm { Figure(String(b), 76) } else { Clock(state: state, size: 76).frame(maxWidth: 170, alignment: .trailing) }
            }
            .padding(.top, 14)
            Row(sport: sport, state: state).padding(.top, 14)
        }
        .foregroundStyle(state.bpm == nil ? Color.night : Zone.ink(state.zone))
        .padding(.horizontal, 20).padding(.vertical, 15)
    }
}
