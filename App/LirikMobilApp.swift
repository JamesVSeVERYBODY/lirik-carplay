import ActivityKit
import SwiftUI

@main
struct LirikMobilApp: App {
    @State private var engine = LirikEngine()

    var body: some Scene {
        WindowGroup {
            HomeView(engine: engine, spotify: engine.spotify)
        }
    }
}

struct HomeView: View {
    @Bindable var engine: LirikEngine
    @Bindable var spotify: Spotify
    @State private var loginError: String?
    @State private var isConnecting = false
    @State private var frequentUpdates = true
    @State private var lowPower = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let card = engine.card {
                        LirikCard(state: card)
                            .frame(height: 130)
                            .background(.black)
                            .listRowInsets(EdgeInsets())
                    }
                    if engine.source == nil {
                        Button("Mulai lirik") { Task { await engine.start(.spotify) } }
                            .bold()
                            .disabled(!spotify.isConnected)
                        Button("Tes kartu tanpa Spotify") { Task { await engine.start(.demo) } }
                    } else {
                        Button("Berhenti", role: .destructive) { Task { await engine.stop() } }
                    }
                } footer: {
                    if let message = engine.message {
                        Text(message).foregroundStyle(.orange)
                    } else {
                        Text("Mulai dari HP sebelum jalan. Habis itu HP boleh dikunci, liriknya tampil di Dashboard CarPlay.")
                    }
                }

                if engine.location.isDenied || !frequentUpdates || lowPower {
                    Section("Biar lirik jalan pas layar mati") {
                        if engine.location.isDenied {
                            warning("Izinin Lokasi: While Using the App. Tanpa ini iOS nolak update lirik waktu HP dikunci. Lokasi lu nggak disimpan atau dikirim.")
                        }
                        if !frequentUpdates {
                            warning("Nyalain Live Activities > More Frequent Updates.")
                        }
                        if lowPower {
                            warning("Matiin Low Power Mode. Mode ini bisa bikin update lirik ketahan.")
                        }
                        Button("Buka Pengaturan") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    }
                }

                Section {
                    Stepper(value: $engine.leadMs, in: -3000...3000, step: 100) {
                        LabeledContent("Lirik dimajuin", value: "\(engine.leadMs) ms")
                    }
                } footer: {
                    Text("Lirik telat? Naikin angkanya. Kecepetan? Turunin.")
                }

                if engine.source != nil {
                    Section("Status") {
                        LabeledContent("Lokasi", value: engine.location.isRunning ? "Jalan" : "Mati")
                        LabeledContent("Update dikirim", value: "\(engine.sentUpdates)")
                        LabeledContent("Update diterima iOS", value: "\(engine.appliedUpdates)")
                        LabeledContent("Dibekukan iOS", value: "\(engine.suspensions) kali")
                    }
                }

                Section {
                    if spotify.isConnected {
                        Label("Terhubung", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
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
            .navigationTitle("Lirik Mobil")
            .onChange(of: scenePhase, initial: true) {
                frequentUpdates = ActivityAuthorizationInfo().frequentPushesEnabled
                lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
        }
    }

    private func warning(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.subheadline)
            .foregroundStyle(.orange)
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
