import SwiftUI

/// What to do, and how far.
public struct ChooseFace: View {
    @Binding var chosen: Sport
    @Binding var kind: RunKind
    @Binding var aim: Aim?
    let usesStrap: Bool, start: () -> Void
    public init(chosen: Binding<Sport>, kind: Binding<RunKind>, aim: Binding<Aim?>, usesStrap: Bool, start: @escaping () -> Void) {
        _chosen = chosen; _kind = kind; _aim = aim; self.usesStrap = usesStrap; self.start = start
    }
    private var kinds: [Aim.Kind] { chosen.usesGPS ? Aim.Kind.allCases : [.time, .calories] }
    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Headline(chosen.name, 64).foregroundStyle(Color.peach).padding(.horizontal, 24)
            Group {
                if Previews.isDrawing { HStack(spacing: 8) { ForEach(Sport.allCases.prefix(5)) { sport($0) } }.padding(.leading, 24).fixedSize().frame(maxWidth: .infinity, alignment: .leading).clipped() }
                else { ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { ForEach(Sport.allCases) { sport($0) } }.padding(.horizontal, 24) } }
            }
            .padding(.top, 14)
            Group { if Previews.isDrawing { more.frame(maxHeight: .infinity, alignment: .top) } else { ScrollView { more } } }
            Button("Start", action: start).buttonStyle(WideButton(.coral, .night)).padding(.horizontal, 24)
        }
        .foregroundStyle(Color.cream)
        .padding(.top, 34).padding(.bottom, 16)
        .onChange(of: chosen) { if aim?.kind == .distance, !chosen.usesGPS { aim = nil } }
    }
    private var more: some View {
        VStack(alignment: .leading, spacing: 0) {
            if chosen == .run {
                VStack(spacing: 8) { ForEach([RunKind.free, .easy, .steady, .intervals]) { row($0) } }
                Text(usesStrap ? "The screen takes the color of your zone, and the voice tells you when to change." : "Zones need a heart rate strap, turn it on in Settings. Intervals still work, by the clock.")
                    .font(.sofia(16)).foregroundStyle(Color.rose).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            }
            Text("Aim").font(.sofia(20, .heavy)).padding(.top, chosen == .run ? 20 : 4)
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
    private func sport(_ s: Sport) -> some View {
        let on = s == chosen
        return Button { chosen = s } label: {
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
