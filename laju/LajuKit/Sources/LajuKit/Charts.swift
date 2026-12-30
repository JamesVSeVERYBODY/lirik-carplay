import SwiftUI

/// The night as steps between awake, REM, light and deep.
public struct NightChart: View {
    let parts: [Snapshot.Night.Part], bar: CGFloat
    public init(_ parts: [Snapshot.Night.Part], bar: CGFloat = 8) { self.parts = parts; self.bar = bar }
    static let colors: [Color] = [.white, .peach, .coral, Color(hex: 0xc9404a)]

    public var body: some View {
        Canvas { context, size in
            guard let all = parts.last?.to, all > 0 else { return }
            let step = (size.height - bar) / 3
            func x(_ m: Int) -> CGFloat { CGFloat(m) / CGFloat(all) * size.width }
            func y(_ s: Snapshot.Night.Stage) -> CGFloat { CGFloat(s.rawValue) * step }
            for i in parts.indices.dropFirst() {
                var line = Path()
                line.move(to: CGPoint(x: x(parts[i].from), y: y(parts[i - 1].stage) + bar / 2))
                line.addLine(to: CGPoint(x: x(parts[i].from), y: y(parts[i].stage) + bar / 2))
                context.stroke(line, with: .color(Color(hex: 0xa8646a)), lineWidth: 1.2)
            }
            for p in parts {
                let w = max(3, x(p.to) - x(p.from) - 1.2)
                context.fill(Path(roundedRect: CGRect(x: x(p.from) + 0.6, y: y(p.stage), width: w, height: bar), cornerRadius: min(bar / 2, w / 2)), with: .color(Self.colors[p.stage.rawValue]))
            }
        }
        .accessibilityLabel("Sleep stages through the night")
    }
}

/// Steps for each hour from 6 in the morning, or earlier when there were some.
public struct HourBars: View {
    let hours: [Int], now: Int, ink: Color, dim: Color
    public init(_ hours: [Int], now: Int, ink: Color, dim: Color) { self.hours = hours; self.now = now; self.ink = ink; self.dim = dim }

    public var body: some View {
        let first = min(6, hours.firstIndex { $0 > 0 } ?? 6), top = max(1, hours.max() ?? 1)
        GeometryReader { g in
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(first..<24, id: \.self) { h in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(h <= now ? ink : dim)
                        .frame(height: max(4, g.size.height * CGFloat(hours[h]) / CGFloat(top)))
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .accessibilityLabel("Steps for each hour")
    }
}

public struct Meter: View {
    let part: Double, ink: Color, dim: Color
    public init(_ part: Double, ink: Color, dim: Color) { self.part = part; self.ink = ink; self.dim = dim }
    public var body: some View {
        GeometryReader { g in
            Capsule().fill(dim)
            Capsule().fill(ink).frame(width: max(g.size.height, g.size.width * min(1, max(0, part))))
        }
    }
}

public struct LineChart: View {
    let values: [Double], color: Color, width: CGFloat, usual: Advice.Usual?, dot: Bool
    public init(_ values: [Double], color: Color, width: CGFloat = 2.5, usual: Advice.Usual? = nil, dot: Bool = false) {
        self.values = values; self.color = color; self.width = width; self.usual = usual; self.dot = dot
    }
    public var body: some View {
        Canvas { context, size in
            guard values.count > 1 else { return }
            var low = values.min()!, high = values.max()!
            if let u = usual { low = min(low, Double(u.low)); high = max(high, Double(u.high)) }
            let room = max(1, high - low) * 0.08
            low -= room; high += room
            func y(_ v: Double) -> CGFloat { CGFloat((high - v) / (high - low)) * size.height }
            let edge: CGFloat = dot ? 7 : width
            func x(_ i: Int) -> CGFloat { width + CGFloat(i) / CGFloat(values.count - 1) * (size.width - width - edge) }
            if let u = usual {
                context.fill(Path(roundedRect: CGRect(x: 0, y: y(Double(u.high)), width: size.width, height: y(Double(u.low)) - y(Double(u.high))), cornerRadius: 6), with: .color(.raised))
            }
            var line = Path()
            for (i, v) in values.enumerated() { let p = CGPoint(x: x(i), y: y(v)); if i == 0 { line.move(to: p) } else { line.addLine(to: p) } }
            context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            if dot { context.fill(Path(ellipseIn: CGRect(x: x(values.count - 1) - 5, y: y(values.last!) - 5, width: 10, height: 10)), with: .color(color)) }
        }
    }
}

/// Where the workout went, in the colors of the heart rate zones.
public struct RouteShape: View {
    let route: [Workout.Point], width: CGFloat
    public init(_ route: [Workout.Point], width: CGFloat = 7) { self.route = route; self.width = width }
    public var body: some View {
        Canvas { context, size in
            guard route.count > 1 else { return }
            let lat = route.map(\.latitude), lon = route.map(\.longitude), k = cos(lat[0] * .pi / 180)
            let w = max(1e-6, (lon.max()! - lon.min()!) * k), h = max(1e-6, lat.max()! - lat.min()!)
            let scale = min((size.width - 24) / w, (size.height - 24) / h)
            func at(_ p: Workout.Point) -> CGPoint {
                CGPoint(x: (size.width - w * scale) / 2 + (p.longitude - lon.min()!) * k * scale, y: (size.height + h * scale) / 2 - (p.latitude - lat.min()!) * scale)
            }
            var i = 0
            while i < route.count - 1 {
                var line = Path(), j = i
                line.move(to: at(route[i]))
                while j < route.count - 1, route[j].zone == route[i].zone { j += 1; line.addLine(to: at(route[j])) }
                context.stroke(line, with: .color(Zone.color(route[i].zone == 0 ? nil : route[i].zone)), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
                i = j
            }
            let s = at(route[0])
            context.fill(Path(ellipseIn: CGRect(x: s.x - 9, y: s.y - 9, width: 18, height: 18)), with: .color(.cream))
            context.fill(Path(ellipseIn: CGRect(x: s.x - 5, y: s.y - 5, width: 10, height: 10)), with: .color(.ground))
        }
        .accessibilityLabel("Route")
    }
}
