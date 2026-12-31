import LajuKit
import SwiftUI

struct SettingsScreen: View {
    @Environment(Model.self) private var model
    @State private var reminds = Reminder.isOn
    var body: some View {
        @Bindable var model = model
        @Bindable var engine = model.engine
        let own = Binding(get: { model.profile }, set: { model.profile = $0; UserDefaults.standard.set(true, forKey: "ownProfile") })
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Headline("Settings", 72).foregroundStyle(Color.peach)
                title("Polar")
                if model.isConnected {
                    row("Connected") { Text(model.snapshot.map { "Updated " + $0.fetchedAt.formatted(.english.hour().minute()) } ?? "").foregroundStyle(Color.rose) }
                    ForEach(model.diary.parts) { p in HStack { Text(p.name); Spacer(); Text(p.text).foregroundStyle(p.text.hasPrefix("Error") || p.text.hasPrefix("No ") ? Color.warning : Color.rose) }.font(.sofia(16)).frame(height: 32) }
                    note("Polar Flow still has to be on this phone. It takes the figures off the band, and Laju gets them from there. You don't need to open it.").padding(.top, 8)
                    Button("Disconnect") { model.disconnect() }.font(.sofia(18, .bold)).foregroundStyle(Color.warning).frame(height: 50)
                } else {
                    Button("Connect Polar") { model.isConnecting = true }.buttonStyle(WideButton(.peach, .night, height: 58)).padding(.top, 12)
                }
                title("Heart rate strap")
                Toggle("Use a strap", isOn: $engine.usesStrap).frame(height: 54)
                note(strap)
                title("Daily goals")
                stepper("Steps", Show.number(model.goals.steps), $model.goals.steps, 1000...40_000, 500)
                stepper("Calories", Show.number(model.goals.calories), $model.goals.calories, 1200...6000, 50)
                title("Bedtime")
                Toggle("Remind me before bedtime", isOn: Binding(get: { reminds }, set: { on in reminds = on; Task { reminds = await Reminder.turn(on, model.diary.bedtime(.now)) } })).frame(height: 54)
                note(model.diary.bedtime(.now).map { "Every evening, half an hour before \($0.start.formatted(.english.hour().minute()))." } ?? "It starts when Polar knows your best time to sleep, after about two weeks with the band.")
                title("You")
                stepper("Weight", "\(Int(model.profile.weight)) kg", own.weight, 30...200, 1)
                stepper("Born in", String(model.profile.birthYear), own.birthYear, 1930...2016, 1)
                row("Sex") {
                    Picker("Sex", selection: own.isMale) { Text("Male").tag(true); Text("Female").tag(false) }.pickerStyle(.segmented).frame(width: 170)
                }
                stepper("Highest heart rate", String(model.profile.maxBpm()), Binding(get: { model.profile.maxBpm() }, set: { own.wrappedValue.maxOverride = $0 }), 140...220, 1)
                note("The calories and the zones are worked out from these.")
                title("During a workout")
                Toggle("Voice", isOn: $engine.speaks).frame(height: 54)
                Toggle("Pause when I stand still", isOn: $engine.autoPauses).frame(height: 54)
                stepper("Rest between sets", engine.rest == 0 ? "No timer" : Show.clock(Double(engine.rest)), $engine.rest, 0...300, 15)
            }
            .font(.sofia(18)).foregroundStyle(Color.cream).tint(.coral)
            .padding(.horizontal, 24).padding(.vertical, 12)
        }
        .background(Color.ground)
    }
    private var strap: String {
        switch model.engine.strap.state {
        case .off: "Any Bluetooth strap works, such as the Polar H10 or H9. The Loop itself can't send its heart rate here."
        case .searching: "Looking for it. Wear the strap, slightly damp, or it stays asleep."
        case .connected: "\(model.engine.strap.name ?? "Strap") connected" + (model.engine.strap.bpm.map { ", \($0) bpm" } ?? "")
        case .forbidden: "Bluetooth isn't allowed. Turn it on under Settings, Laju."
        case .bluetoothOff: "Bluetooth is off."
        }
    }
    private func title(_ t: String) -> some View { Text(t).font(.sofia(22, .heavy)).padding(.top, 30).padding(.bottom, 4).accessibilityAddTraits(.isHeader) }
    private func note(_ t: String) -> some View { Text(t).font(.sofia(15)).foregroundStyle(Color.rose).fixedSize(horizontal: false, vertical: true) }
    private func row<V: View>(_ name: String, @ViewBuilder _ v: () -> V) -> some View { HStack { Text(name); Spacer(); v() }.frame(height: 54) }
    private func stepper<N: Strideable>(_ name: String, _ text: String, _ value: Binding<N>, _ range: ClosedRange<N>, _ step: N.Stride) -> some View {
        Stepper(value: value, in: range, step: step) { HStack { Text(name); Spacer(); Text(text).font(.sofia(18, .heavy)) }.padding(.trailing, 8) }.frame(height: 54)
    }
}

struct ConnectSheet: View {
    @Environment(Model.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var client = UserDefaults.standard.string(forKey: "client") ?? ""
    @State private var secret = ""
    @State private var problem: String?
    @State private var isBusy = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Headline("Connect Polar", 64).foregroundStyle(Color.peach)
                Text("Copy both from admin.polaraccesslink.com. The secret is used once and not saved.").font(.sofia(18)).padding(.top, 16)
                field("Client ID") { TextField("", text: $client) }
                field("Client secret") { SecureField("", text: $secret) }
                Text("The client needs this redirect address:").font(.sofia(16)).foregroundStyle(Color.rose).padding(.top, 18)
                Text(PolarLogin.redirect).font(.sofia(16, .bold)).textSelection(.enabled).padding(.top, 2)
                if let problem { Text(problem).font(.sofia(17, .bold)).foregroundStyle(Color.warning).padding(.top, 18) }
                Button(isBusy ? "Connecting" : "Connect") { connect() }.buttonStyle(WideButton(.peach, .night, height: 60))
                    .disabled(isBusy || client.isEmpty || secret.isEmpty).opacity(client.isEmpty || secret.isEmpty ? 0.5 : 1).padding(.top, 24)
            }
            .foregroundStyle(Color.cream)
            .padding(24).padding(.top, 10)
        }
        .scrollDismissesKeyboard(.interactively)
        .presentationBackground(Color.ground)
    }
    private func field<V: View>(_ name: String, @ViewBuilder _ v: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(name).font(.sofia(16, .bold))
            v().font(.sofia(18)).textInputAutocapitalization(.never).autocorrectionDisabled()
                .accessibilityLabel(name)
                .padding(.horizontal, 16).frame(height: 54).background(Color.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .padding(.top, 20)
    }
    private func connect() {
        isBusy = true
        problem = nil
        let id = client.trimmingCharacters(in: .whitespacesAndNewlines), key = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        UserDefaults.standard.set(id, forKey: "client")
        Task {
            problem = await model.connect(client: id, secret: key)
            isBusy = false
            if problem == nil { secret = ""; dismiss() }
        }
    }
}
