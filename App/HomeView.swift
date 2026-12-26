import SwiftUI

extension Color {
    /// The amber line from the app icon.
    static let amber = Color(red: 1, green: 0.69, blue: 0.25)
}

struct HomeView: View {
    let engine: LirikEngine
    @State private var showsSettings = false
    @State private var health = PhoneHealth()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            Group {
                if engine.source == nil {
                    WelcomeView(engine: engine, showsSettings: $showsSettings)
                } else {
                    NowPlayingView(engine: engine)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .top) {
                if engine.location.isDenied || !health.isGood {
                    Button { showsSettings = true } label: {
                        Label("Ada setelan yang bikin lirik macet", systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.glass)
                    .tint(.amber)
                }
            }
            .background { Backdrop(engine: engine) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Setelan", systemImage: "gearshape") { showsSettings = true }
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(.amber)
        .sheet(isPresented: $showsSettings) {
            SettingsView(engine: engine, spotify: engine.spotify, health: health)
                .preferredColorScheme(.dark)
                .tint(.amber)
        }
        .onChange(of: scenePhase, initial: true) { health = PhoneHealth() }
        #if DEBUG
        .task {
            // For scripts/screenshots.sh.
            if UserDefaults.standard.bool(forKey: "demo") { await engine.start(.demo) }
            showsSettings = UserDefaults.standard.bool(forKey: "settings")
        }
        #endif
    }
}

/// The album cover, blurred until only its colors are left.
private struct Backdrop: View {
    let engine: LirikEngine

    var body: some View {
        ZStack {
            engine.tint.gradient
            if engine.source != nil, let artwork = engine.artwork {
                Color.clear
                    .overlay {
                        Image(uiImage: artwork)
                            .resizable()
                            .scaledToFill()
                    }
                    .clipped()
                    .blur(radius: 70, opaque: true)
                    .saturation(1.3)
                    .overlay(.black.opacity(0.5))
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.8), value: engine.artwork)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

// MARK: Before starting

private struct WelcomeView: View {
    let engine: LirikEngine
    @Binding var showsSettings: Bool

    var body: some View {
        VStack(spacing: 32) {
            Spacer()
            LirikCard(state: .init(header: "Judul lagu – Artis", current: "Liriknya muncul di sini",
                                   next: "Ganti sendiri ngikutin lagu", isPlaying: true, tint: .standard))
                .clipShape(.rect(cornerRadius: 26, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.15))
                }
                .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
                .accessibilityHidden(true)
            VStack(spacing: 8) {
                Text("Lirik Mobil")
                    .font(.largeTitle.bold())
                Text("Lirik Spotify di CarPlay dan layar kunci")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            Spacer()
            VStack(spacing: 14) {
                if let message = engine.message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(Color.amber)
                        .multilineTextAlignment(.center)
                }
                Button {
                    if engine.spotify.isConnected {
                        Task { await engine.start(.spotify) }
                    } else {
                        showsSettings = true
                    }
                } label: {
                    Text(engine.spotify.isConnected ? "Mulai lirik" : "Hubungkan Spotify")
                        .font(.headline)
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)

                Button("Tes tanpa Spotify") { Task { await engine.start(.demo) } }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(8)
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
    }
}

// MARK: While running

private struct NowPlayingView: View {
    let engine: LirikEngine

    var body: some View {
        VStack(spacing: 0) {
            SongHeader(engine: engine)
                .padding(.horizontal, 24)
                .padding(.bottom, 8)
            if engine.lines.isEmpty {
                NoLyrics(engine: engine)
            } else {
                LyricsList(engine: engine)
            }
        }
        .safeAreaInset(edge: .bottom) { ControlBar(engine: engine) }
    }
}

private struct SongHeader: View {
    let engine: LirikEngine

    var body: some View {
        HStack(spacing: 14) {
            Group {
                if let artwork = engine.artwork {
                    Image(uiImage: artwork).resizable().scaledToFill()
                } else {
                    Image(systemName: "music.note")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.white.opacity(0.1))
                }
            }
            .frame(width: 60, height: 60)
            .clipShape(.rect(cornerRadius: 10, style: .continuous))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(engine.playback?.title ?? "Belum ada lagu")
                    .font(.headline)
                Text(engine.message ?? engine.playback?.artist ?? "Setel lagu di Spotify")
                    .font(.subheadline)
                    .foregroundStyle(engine.message == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.amber))
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            if engine.playback?.isPlaying == false {
                Image(systemName: "pause.fill")
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Dijeda")
            }
        }
    }
}

/// Every line of the song, with the one being sung kept near the top.
private struct LyricsList: View {
    let engine: LirikEngine
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ForEach(Array(engine.lines.enumerated()), id: \.offset) { index, line in
                        let isActive = index == engine.activeLine
                        Group {
                            if line.text.isEmpty {
                                Image(systemName: "music.note").accessibilityLabel("Instrumental")
                            } else {
                                Text(line.text)
                            }
                        }
                        .font(.title.bold())
                        .foregroundStyle(.white.opacity(isActive ? 1 : 0.35))
                        .scaleEffect(isActive || reduceMotion ? 1 : 0.95, anchor: .leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .animation(.smooth(duration: 0.35), value: isActive)
                        .id(index)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 28)
                .padding(.bottom, 320)
            }
            .scrollIndicators(.hidden)
            .mask {
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.06),
                                       .init(color: .black, location: 0.8), .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .onChange(of: engine.activeLine, initial: true) { _, line in
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.6)) {
                    proxy.scrollTo(line ?? 0, anchor: UnitPoint(x: 0.5, y: 0.22))
                }
            }
        }
    }
}

private struct NoLyrics: View {
    let engine: LirikEngine

    var body: some View {
        Group {
            switch engine.lyrics {
            case _ where engine.playback == nil:
                ContentUnavailableView("Setel lagu di Spotify", systemImage: "play.circle",
                                       description: Text("Liriknya langsung nyusul."))
            case .searching:
                ProgressView("Nyari lirik…").controlSize(.large)
            case .offline:
                ContentUnavailableView("Nggak ada sinyal", systemImage: "wifi.slash",
                                       description: Text("Liriknya dicoba lagi begitu nyambung."))
            case .ready(.instrumental):
                ContentUnavailableView("Instrumental", systemImage: "pianokeys",
                                       description: Text("Lagu ini nggak ada liriknya."))
            case .ready:
                ContentUnavailableView("Lirik belum ada", systemImage: "text.magnifyingglass",
                                       description: Text("LRCLIB belum punya lirik synced buat lagu ini."))
            }
        }
        .frame(maxHeight: .infinity)
    }
}

/// Timing and stop, on glass at the bottom.
private struct ControlBar: View {
    @Bindable var engine: LirikEngine

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                HStack(spacing: 0) {
                    step("minus", by: -100, label: "Lirik lebih lambat")
                    VStack(spacing: 1) {
                        Text("Dimajuin")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text("\(engine.leadMs) ms")
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                    step("plus", by: 100, label: "Lirik lebih cepat")
                }
                .frame(height: 56)
                .glassEffect(.regular.interactive(), in: .capsule)

                Button {
                    Task { await engine.stop() }
                } label: {
                    Image(systemName: "stop.fill")
                        .font(.title3)
                        .frame(width: 56, height: 56)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("Berhenti")
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.bottom, 8)
    }

    private func step(_ symbol: String, by amount: Int, label: String) -> some View {
        Button {
            engine.leadMs = min(3000, max(-3000, engine.leadMs + amount))
        } label: {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .frame(width: 56, height: 56)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }
}
