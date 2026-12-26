import XCTest
@testable import LirikCore

final class LirikCoreTests: XCTestCase {
    // MARK: LRC

    func testParsesTimestampsOfEveryPrecision() {
        let lines = LRC.parse("[00:01]satu\n[00:02.5]dua\n[00:03.45]tiga\n[01:04.456]empat")
        XCTAssertEqual(lines.map(\.startMs), [1000, 2500, 3450, 64456])
        XCTAssertEqual(lines.map(\.text), ["satu", "dua", "tiga", "empat"])
    }

    func testRepeatedLineIsExpandedAndSorted() {
        let lines = LRC.parse("[00:10.00][00:30.00]ulang\n[00:20.00]tengah")
        XCTAssertEqual(lines, [
            LyricLine(startMs: 10_000, text: "ulang"),
            LyricLine(startMs: 20_000, text: "tengah"),
            LyricLine(startMs: 30_000, text: "ulang"),
        ])
    }

    func testIgnoresMetadataAndStripsWordTimings() {
        let lines = LRC.parse("[ar:Seseorang]\r\n[00:05.00]<00:05.00>kata <00:05.50>demi kata\r\ntanpa waktu")
        XCTAssertEqual(lines, [LyricLine(startMs: 5000, text: "kata demi kata")])
    }

    func testPositiveOffsetShowsLinesSooner() {
        XCTAssertEqual(LRC.parse("[offset:+500]\n[00:02.00]a").first?.startMs, 1500)
        XCTAssertEqual(LRC.parse("[offset:-500]\n[00:02.00]a").first?.startMs, 2500)
    }

    // MARK: Sync

    private let lines = [
        LyricLine(startMs: 1000, text: "satu"),
        LyricLine(startMs: 2000, text: ""),
        LyricLine(startMs: 3000, text: "tiga"),
    ]

    func testActiveLine() {
        XCTAssertNil(LyricSync.activeIndex(lines, at: 999))
        XCTAssertEqual(LyricSync.activeIndex(lines, at: 1000), 0)
        XCTAssertEqual(LyricSync.activeIndex(lines, at: 9999), 2)
    }

    func testNextChangeCountsGapsButNextSungLineSkipsThem() {
        XCTAssertEqual(LyricSync.nextChangeMs(lines, after: 1000), 2000)
        XCTAssertEqual(LyricSync.nextSungLine(lines, after: 1000), "tiga")
        XCTAssertNil(LyricSync.nextChangeMs(lines, after: 3000))
    }

    // MARK: Playback

    private func playback(_ id: String = "a", progress: Int, at date: Date, playing: Bool = true) -> Playback {
        Playback(trackID: id, title: "", artist: "", album: "", durationMs: 10_000,
                 progressMs: progress, sampledAt: date, isPlaying: playing)
    }

    func testPositionRunsOnlyWhilePlayingAndStopsAtTheEnd() {
        let start = Date(timeIntervalSince1970: 0)
        XCTAssertEqual(playback(progress: 1000, at: start).positionMs(at: start + 2), 3000)
        XCTAssertEqual(playback(progress: 1000, at: start, playing: false).positionMs(at: start + 2), 1000)
        XCTAssertEqual(playback(progress: 1000, at: start).positionMs(at: start + 60), 10_000)
    }

    func testJitterIsIgnoredButSeeksPausesAndNewSongsAreNot() {
        let start = Date(timeIntervalSince1970: 0)
        let old = playback(progress: 0, at: start)
        XCTAssertFalse(old.differs(from: playback(progress: 3200, at: start + 3), at: start + 3))
        XCTAssertTrue(old.differs(from: playback(progress: 8000, at: start + 3), at: start + 3))
        XCTAssertTrue(old.differs(from: playback(progress: 3000, at: start + 3, playing: false), at: start + 3))
        XCTAssertTrue(old.differs(from: playback("b", progress: 3000, at: start + 3), at: start + 3))
    }

    // MARK: Card updates

    func testOnlyUpdatesThatShowSomethingNewAreSent() {
        let expiry = Date(timeIntervalSince1970: 100)
        XCTAssertTrue(CardUpdate.isNeeded(contentChanged: true, oldExpiry: expiry, newExpiry: expiry))
        XCTAssertFalse(CardUpdate.isNeeded(contentChanged: false, oldExpiry: nil, newExpiry: nil))
        XCTAssertFalse(CardUpdate.isNeeded(contentChanged: false, oldExpiry: expiry, newExpiry: expiry + 1))
        XCTAssertFalse(CardUpdate.isNeeded(contentChanged: false, oldExpiry: expiry, newExpiry: expiry - 30))
        XCTAssertTrue(CardUpdate.isNeeded(contentChanged: false, oldExpiry: expiry, newExpiry: expiry + 30))
        XCTAssertTrue(CardUpdate.isNeeded(contentChanged: false, oldExpiry: nil, newExpiry: expiry))
    }

    // MARK: LRCLIB

    func testBestMatchNeedsSyncedLyricsOfTheRightLength() {
        let far = LrclibTrack(duration: 240, instrumental: false, syncedLyrics: "[00:01.00]x")
        let unsynced = LrclibTrack(duration: 200, instrumental: false, syncedLyrics: nil)
        let near = LrclibTrack(duration: 201, instrumental: false, syncedLyrics: "[00:01.00]y")
        XCTAssertEqual(Lrclib.bestMatch([far, unsynced, near], durationMs: 200_000), near)
        XCTAssertNil(Lrclib.bestMatch([far, unsynced], durationMs: 200_000))
    }

    func testCleanTitle() {
        XCTAssertEqual(Lrclib.cleanTitle("Lagu - Remastered 2011"), "Lagu")
        XCTAssertEqual(Lrclib.cleanTitle("Lagu - 2011 Remaster"), "Lagu")
        XCTAssertEqual(Lrclib.cleanTitle("Lagu (feat. Orang Lain)"), "Lagu")
        XCTAssertEqual(Lrclib.cleanTitle("Lagu (Bagian Dua)"), "Lagu (Bagian Dua)")
    }

    func testPlusSignIsEscaped() {
        XCTAssertTrue(Lrclib.searchURL(title: "1+1", artist: "A").absoluteString.contains("1%2B1"))
    }

    // MARK: Widget feed

    private func song(playing: Bool = true, progress: Int = 1500, at date: Date) -> Playback {
        Playback(trackID: "x", title: "T", artist: "A", album: "", durationMs: 5000, progressMs: progress,
                 sampledAt: date, isPlaying: playing)
    }

    func testFeedHasEveryLineAtItsMoment() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let feed = LyricsFeed(playback: song(at: now), header: "T – A", lines: lines, leadMs: 500)
        // The song shows 500 ms early, so at `now` it is at 2000.
        XCTAssertEqual(feed.cards.map { $0.date.timeIntervalSince(now) }, [-2, -1, 0, 1, 3.5])
        XCTAssertEqual(feed.cards.map(\.current), ["♪", "satu", "♪", "tiga", "♪"])
        XCTAssertEqual(feed.cards.map(\.next), ["satu", "tiga", "tiga", "", ""])
    }

    func testFeedStartsAtTheLineThatIsDue() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let feed = LyricsFeed(playback: song(at: now), header: "", lines: lines, leadMs: 0)
        let cards = feed.cards(from: now)
        XCTAssertEqual(cards.map(\.current), ["satu", "♪", "tiga", "♪"])
        XCTAssertEqual(cards.first?.date, now)
        // Long after the song only the last card is left.
        XCTAssertEqual(feed.cards(from: now.addingTimeInterval(60)).map(\.current), ["♪"])
    }

    func testPausedFeedStandsStill() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let feed = LyricsFeed(playback: song(playing: false, at: now), header: "", lines: lines, leadMs: 0)
        XCTAssertEqual(feed.cards.map(\.current), ["satu"])
        XCTAssertEqual(feed.cards(from: now.addingTimeInterval(600)).map(\.current), ["satu"])
    }

    func testFeedMakesOneCardOfLinesThatStartTogether() {
        let twins = [LyricLine(startMs: 0, text: "nol"), LyricLine(startMs: 1000, text: "a"), LyricLine(startMs: 1000, text: "b")]
        let feed = LyricsFeed(playback: song(at: .now), header: "", lines: twins, leadMs: 0)
        XCTAssertEqual(feed.cards.map(\.current), ["nol", "b", "♪"])
    }

    func testFeedSurvivesTheTripToTheWidget() throws {
        let feed = LyricsFeed(playback: song(at: .now), header: "T", lines: lines, leadMs: 300).tinted(red: 0.1, green: 0.2, blue: 0.3)
        XCTAssertEqual(try JSONDecoder().decode(LyricsFeed.self, from: JSONEncoder().encode(feed)), feed)
    }
}
