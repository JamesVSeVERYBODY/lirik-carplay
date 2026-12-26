import ActivityKit
import Foundation
import LirikCore
import Observation
import UIKit

/// Follows the music and updates the Live Activity each time the lyric line changes.
@MainActor @Observable
final class LirikEngine {
    enum Source { case spotify, demo }

    enum Lyrics: Equatable {
        case searching, offline
        case ready(LyricsResult)
    }

    let spotify = Spotify()
    let location = LocationKeepAlive()
    let widget = WidgetFeed()
    private(set) var source: Source?
    private(set) var message: String?

    // What the app's own screen shows.
    private(set) var playback: Playback?
    private(set) var lyrics = Lyrics.searching
    private(set) var activeLine: Int?
    private(set) var artwork: UIImage?
    private(set) var tint = CardTint.standard

    // Shown under Status, to tell where a stuck card got stuck.
    private(set) var sentUpdates = 0
    private(set) var appliedUpdates = 0
    private(set) var suspensions = 0

    /// Shows lines this much earlier, to make up for the delay before the car screen redraws.
    var leadMs: Int = UserDefaults.standard.object(forKey: "leadMs") as? Int ?? 300 {
        didSet {
            UserDefaults.standard.set(leadMs, forKey: "leadMs")
            if source != nil { restartRendering() }
        }
    }

    @ObservationIgnored private let provider = LyricsProvider()
    @ObservationIgnored private let silentAudio = SilentAudio()
    @ObservationIgnored private var activity: Activity<LirikAttributes>?
    @ObservationIgnored private var artworkTask: Task<Void, Never>?
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var renderTask: Task<Void, Never>?
    @ObservationIgnored private var lyricsTask: Task<Void, Never>?
    @ObservationIgnored private var appliedTask: Task<Void, Never>?
    @ObservationIgnored private var lastSent: ActivityContent<LirikAttributes.ContentState>?
    @ObservationIgnored private var demoStart = Date.now
    @ObservationIgnored private var lastPlayed = Date.now

    // MARK: Start and stop

    func start(_ newSource: Source) async {
        await stop()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            message = "Live Activities mati. Nyalain di Pengaturan > Lirik Mobil."
            return
        }
        // Cards left behind if the app was killed.
        for old in Activity<LirikAttributes>.activities { await old.end(nil, dismissalPolicy: .immediate) }

        let opening = LirikAttributes.ContentState(header: "Lirik Mobil", current: "Sebentar…", next: "", isPlaying: false)
        do {
            let new = try Activity.request(attributes: LirikAttributes(), content: .init(state: opening, staleDate: nil))
            activity = new
            appliedTask = Task {
                for await _ in new.contentUpdates { appliedUpdates += 1 }
            }
        } catch {
            message = "Kartu lirik gagal dibuka: \(error.localizedDescription)"
            return
        }
        source = newSource
        sentUpdates = 0
        appliedUpdates = 0
        suspensions = 0
        demoStart = .now
        lastPlayed = .now
        silentAudio.start()
        location.start()
        widget.start()
        // The first update has to go out while the app is on screen. A card whose first update
        // comes from the background can stay stuck for good.
        await show(Self.waitingCard)
        publishToWidget()
        pollTask = Task { await pollLoop(newSource) }
    }

    func stop() async {
        [pollTask, renderTask, lyricsTask, artworkTask, appliedTask].forEach { $0?.cancel() }
        silentAudio.stop()
        location.stop()
        if source != nil { widget.stop() }
        let ending = activity
        activity = nil
        source = nil
        playback = nil
        lastSent = nil
        message = nil
        lyrics = .searching
        activeLine = nil
        artwork = nil
        tint = .standard
        await ending?.end(nil, dismissalPolicy: .immediate)
    }

    // MARK: Following the music

    private func pollLoop(_ source: Source) async {
        while !Task.isCancelled {
            let wait = await poll(source)
            guard !Task.isCancelled else { return }
            silentAudio.check()
            widget.check()
            if Date.now.timeIntervalSince(lastPlayed) > 20 * 60 {
                // Not from this task: stop() cancels it.
                Task {
                    await stop()
                    message = "Nggak ada musik selama 20 menit, jadi liriknya dimatiin biar hemat baterai."
                }
                return
            }
            let slept = Date.now
            try? await Task.sleep(for: .milliseconds(wait))
            // Waking up far too late means iOS had suspended the app.
            if !Task.isCancelled, Date.now.timeIntervalSince(slept) > Double(wait) / 1000 + 5 { suspensions += 1 }
        }
    }

    /// Checks once and returns how many milliseconds to wait before the next check.
    private func poll(_ source: Source) async -> Int {
        do {
            let fresh: Playback?
            switch source {
            case .demo: fresh = demoPlayback()
            case .spotify: fresh = try await spotify.nowPlaying()
            }
            guard !Task.isCancelled else { return 0 }
            message = nil
            apply(fresh)
            guard let fresh, fresh.isPlaying else { return 4000 }
            lastPlayed = .now
            // Also check right after the song should end, to catch the next one quickly.
            let remaining = fresh.durationMs - fresh.positionMs(at: .now)
            return min(3000, max(500, remaining + 400))
        } catch {
            guard !Task.isCancelled else { return 0 }
            message = error.localizedDescription
            // No signal, most likely. The song goes on, and so do its lyrics, on the phone's clock.
            if playback?.isPlaying == true { lastPlayed = .now }
            if case SpotifyError.rateLimited(let seconds) = error { return max(1, seconds) * 1000 }
            return 5000
        }
    }

    private func apply(_ fresh: Playback?) {
        let old = playback
        if old == nil, fresh == nil { return }
        let trackChanged = old?.trackID != fresh?.trackID
        if let old, let fresh, !old.differs(from: fresh, at: .now) {
            if lyrics == .offline { loadLyrics(for: old) }
            return
        }
        playback = fresh
        if old?.artworkURL != fresh?.artworkURL || old == nil { loadArtwork() }
        if let fresh, trackChanged || lyrics == .offline { loadLyrics(for: fresh) }
        restartRendering()
    }

    private func loadArtwork() {
        artworkTask?.cancel()
        if source == .demo {
            artwork = Artwork.demo
            tint = Artwork.tint(of: Artwork.demo)
            return
        }
        guard let url = playback?.artworkURL else {
            artwork = nil
            return
        }
        artworkTask = Task {
            let cover = await Artwork.load(url)
            guard !Task.isCancelled else { return }
            artwork = cover
            tint = cover.map(Artwork.tint) ?? .standard
            restartRendering()
        }
    }

    private func loadLyrics(for track: Playback) {
        lyricsTask?.cancel()
        lyrics = .searching
        if source == .demo {
            lyrics = .ready(.synced(LRC.parse(Self.demoLRC)))
            return
        }
        lyricsTask = Task {
            let result = try? await provider.lyrics(for: track)
            guard !Task.isCancelled, playback?.trackID == track.trackID else { return }
            lyrics = result.map(Lyrics.ready) ?? Lyrics.offline
            restartRendering()
        }
    }

    // MARK: Drawing the card

    private func restartRendering() {
        renderTask?.cancel()
        renderTask = Task { await renderLoop() }
        publishToWidget()
    }

    /// The widget needs the whole song at once, so only when something else than the line changes.
    private func publishToWidget() {
        let feed: LyricsFeed
        if let playback, case .ready(.synced(let lines)) = lyrics {
            feed = LyricsFeed(playback: playback, header: Self.header(playback), lines: lines, leadMs: leadMs)
        } else {
            let card = currentCard()
            feed = LyricsFeed(header: card.header, current: card.current, next: card.next,
                              isPlaying: card.isPlaying, at: playback?.sampledAt ?? .distantPast)
        }
        widget.publish(feed.tinted(red: tint.red, green: tint.green, blue: tint.blue),
                       isTemporary: playback != nil && lyrics == .searching)
    }

    private static func header(_ playback: Playback) -> String {
        playback.artist.isEmpty ? playback.title : "\(playback.title) – \(playback.artist)"
    }

    /// Shows the current line, then sleeps until the next one is due.
    private func renderLoop() async {
        while !Task.isCancelled {
            await show(currentCard())
            guard !Task.isCancelled, let playback, playback.isPlaying,
                  let change = LyricSync.nextChangeMs(lines, after: position(playback)) else { return }
            let wait = max(1, change - position(playback))
            try? await Task.sleep(for: .milliseconds(wait), tolerance: .zero)
        }
    }

    private func show(_ plain: LirikAttributes.ContentState) async {
        var new = plain
        new.tint = tint
        activeLine = playback.flatMap { LyricSync.activeIndex(lines, at: position($0)) }
        let content = ActivityContent(state: new, staleDate: staleDate())
        guard CardUpdate.isNeeded(contentChanged: lastSent?.state != new,
                                  oldExpiry: lastSent?.staleDate, newExpiry: content.staleDate) else { return }
        lastSent = content
        sentUpdates += 1
        await activity?.update(content)
    }

    var lines: [LyricLine] {
        if case .ready(.synced(let lines)) = lyrics { return lines }
        return []
    }

    private func position(_ playback: Playback) -> Int {
        playback.positionMs(at: .now) + leadMs
    }

    /// If no update arrives by then, iOS has suspended the app, and the card says so
    /// instead of leaving an old line up.
    private func staleDate() -> Date? {
        guard let playback, playback.isPlaying else { return nil }
        let now = position(playback)
        let due = LyricSync.nextChangeMs(lines, after: now) ?? playback.durationMs
        return Date.now.addingTimeInterval(Double(max(0, due - now)) / 1000 + 20)
    }

    private func currentCard() -> LirikAttributes.ContentState {
        guard let playback else { return Self.waitingCard }

        func songOnly(_ note: String) -> LirikAttributes.ContentState {
            .init(header: note, current: playback.title, next: playback.artist, isPlaying: playback.isPlaying)
        }
        switch lyrics {
        case .searching: return songOnly("Nyari lirik…")
        case .offline: return songOnly("Nggak ada sinyal buat ambil lirik")
        case .ready(.instrumental): return songOnly("Instrumental")
        case .ready(.notFound): return songOnly("Lirik nggak ada di LRCLIB")
        case .ready(.synced(let lines)):
            let now = position(playback)
            let line = LyricSync.activeIndex(lines, at: now).map { lines[$0].text } ?? ""
            return .init(header: Self.header(playback),
                         current: line.isEmpty ? LirikAttributes.ContentState.instrumental : line,
                         next: LyricSync.nextSungLine(lines, after: now) ?? "",
                         isPlaying: playback.isPlaying)
        }
    }

    private static let waitingCard = LirikAttributes.ContentState(
        header: "Lirik Mobil", current: "Setel lagu di Spotify", next: "", isPlaying: false)

    // MARK: Demo

    /// Tests the card without Spotify: a made-up 32-second song on repeat.
    private func demoPlayback() -> Playback {
        let duration = 32_000
        let progress = Int(Date.now.timeIntervalSince(demoStart) * 1000) % duration
        return Playback(trackID: "demo", title: "Tes Kartu", artist: "Lirik Mobil", album: "",
                        durationMs: duration, progressMs: progress, sampledAt: .now, isPlaying: true)
    }

    private static let demoLRC = """
    [00:02.00]Ini baris pertama
    [00:06.00]Baris kedua, detik keenam
    [00:10.00]Kalau ini ganti sendiri, berarti jalan
    [00:14.00]Coba kunci layar HP sekarang
    [00:18.00]
    [00:22.00]Tadi itu jeda instrumental
    [00:26.00]Baris terakhir sebelum ngulang
    """
}
