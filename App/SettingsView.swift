import ActivityKit
import SwiftUI

/// Phone settings that can hold lyrics back while the screen is off.
struct PhoneHealth {
    var allowsFrequentUpdates = ActivityAuthorizationInfo().frequentPushesEnabled
    var isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    var isGood: Bool { allowsFrequentUpdates && !isLowPower }
}

struct SettingsView: View {
    @Bindable var engine: LirikEngine
    @Bindable var spotify: Spotify
    let health: PhoneHealth
    @State private var loginError: String?
    @State private var isConnecting = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            Form {
                spotifySection
                widgetSection
                screenOffSection
                Section {
                    Stepper(value: $engine.leadMs, in: -3000...3000, step: 100) {
                        LabeledContent("Lirik dimajuin", value: "\(engine.leadMs) ms")
                    }
                } header: {
                    Text("Timing")
                } footer: {
                    Text("Lirik telat? Naikin angkanya. Kecepetan? Turunin.")
                }
                if engine.source != nil {
                    Section("Status") {
                        LabeledContent("Update dikirim", value: "\(engine.sentUpdates)")
                        LabeledContent("Update diterima iOS", value: "\(engine.appliedUpdates)")
                        LabeledContent("Dibekukan iOS", value: "\(engine.suspensions) kali")
                        LabeledContent("Lagu diambil widget", value: engine.widget.isListening ? "\(engine.widget.fetches) kali" : "Belum siap")
                    }
                }
            }
            .navigationTitle("Setelan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Selesai") { dismiss() }
                }
            }
        }
    }

    private var spotifySection: some View {
        Section {
            if spotify.isConnected {
                LabeledContent("Akun") {
                    Label("Terhubung", systemImage: "checkmark.circle.fill")
                        .labelStyle(.titleAndIcon)
                        .foregroundStyle(.green)
                }
                Button("Putuskan", role: .destructive) {
                    Task {
                        await engine.stop()
                        spotify.disconnect()
                    }
                }
            } else {
                TextField("Client ID", text: $spotify.clientID)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.body.monospaced())
                Button("Hubungkan Spotify", action: connect)
                    .disabled(isConnecting || spotify.clientID.isEmpty)
            }
        } header: {
            Text("Spotify")
        } footer: {
            if let loginError {
                Text(loginError).foregroundStyle(.red)
            } else if !spotify.isConnected {
                Text("Client ID dari developer.spotify.com/dashboard. Redirect URI di sana harus persis: \(Spotify.redirectURI)")
            }
        }
    }

    private var widgetSection: some View {
        Section {
            Text("Setelan iPhone > General > CarPlay > mobil lu > Widgets > Add Widget > Lirik Mobil")
                .font(.subheadline)
        } header: {
            Text("Widget CarPlay")
        } footer: {
            Text("Pas layar HP mati total, iOS bisa nahan update kartu lirik. Widget ini dapet jadwal satu lagu penuh, jadi barisnya ganti sendiri. Tetap tap Mulai lirik dulu di app.")
        }
    }

    private var screenOffSection: some View {
        Section {
            check("Lokasi", isGood: !engine.location.isDenied, fix: "Pilih While Using the App")
            check("More Frequent Updates", isGood: health.allowsFrequentUpdates, fix: "Nyalain di Live Activities")
            check("Low Power Mode", isGood: !health.isLowPower, good: "Mati", fix: "Matiin dulu")
            Button("Buka Pengaturan iPhone") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
        } header: {
            Text("Biar jalan pas layar mati")
        } footer: {
            Text("Lokasi dipakai supaya iOS ngizinin lirik ganti waktu HP dikunci. Nggak disimpan atau dikirim ke mana pun.")
        }
    }

    private func check(_ title: String, isGood: Bool, good: String = "Oke", fix: String) -> some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                Text(isGood ? good : fix)
                Image(systemName: isGood ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(isGood ? Color.green : Color.amber)
                    .accessibilityHidden(true)
            }
        }
    }

    private func connect() {
        isConnecting = true
        loginError = nil
        Task {
            do { try await spotify.connect() } catch { loginError = error.localizedDescription }
            isConnecting = false
        }
    }
}
