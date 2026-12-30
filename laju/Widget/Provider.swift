import Foundation
import LajuKit
import Network
import Security
import WidgetKit

struct Moment: TimelineEntry { var date: Date; var board: Board }

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Moment { Moment(date: .now, board: Previews.board(.now)) }

    func getSnapshot(in context: Context, completion: @escaping (Moment) -> Void) {
        if context.isPreview { return completion(placeholder(in: context)) }
        Task { completion(Moment(date: .now, board: await Store.shared.board())) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Moment>) -> Void) {
        Task {
            let board = await Store.shared.board(), now = Date.now
            // At midnight the day starts anew, also when iOS comes late.
            let midnight = Calendar.current.startOfDay(for: Day.before(now, days: -1)).addingTimeInterval(1)
            completion(Timeline(entries: [Moment(date: now, board: board), Moment(date: midnight, board: board)], policy: .after(now.addingTimeInterval(board.isConnected ? 25 * 60 : 6 * 3600))))
        }
    }
}

/// The widgets' own memory. They get the login from the app once, and ask Polar themselves from then on.
actor Store {
    static let shared = Store()
    private var running: Task<Board, Never>?

    /// All widgets ask at the same moment, so they share one answer.
    func board() async -> Board {
        if let running { return await running.value }
        let task = Task { await Self.load() }
        running = task
        let board = await task.value
        running = nil
        return board
    }

    private static func load() async -> Board {
        var board = read() ?? Board(), isFresh = false
        if let h = await Handoff.fetch() {
            Secret.token = h.token.isEmpty ? nil : h.token
            // The app may know less than the widgets do, right after it was installed again.
            let newer = [h.board.snapshot, h.token.isEmpty ? nil : board.snapshot].compactMap { $0 }.max { $0.fetchedAt < $1.fetchedAt }
            board = h.board
            board.snapshot = newer
            isFresh = true
        } else { board.active = nil }  // The app stays reachable while a workout runs.
        board.isConnected = Secret.token != nil
        let age = board.snapshot.map { Date.now.timeIntervalSince($0.fetchedAt) } ?? .infinity
        if let token = Secret.token, age > (isFresh ? 300 : 600) {
            do { board.snapshot = try await PolarAPI(token: token).snapshot(old: board.snapshot) }
            catch PolarAPI.Failure.signedOut { Secret.token = nil; board.isConnected = false }
            catch {}
        }
        write(board)
        return board
    }

    private static var file: URL { URL.applicationSupportDirectory.appending(path: "board.json") }
    private static func read() -> Board? { (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Board.self, from: $0) } }
    private static func write(_ b: Board) {
        try? FileManager.default.createDirectory(at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(b).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

/// The Polar login, in the widgets' own keychain.
enum Secret {
    private static let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "Laju widgets", kSecAttrAccount as String: "polar"]
    static var token: String? {
        get {
            var ask = query, found: CFTypeRef?
            ask[kSecReturnData as String] = true
            return SecItemCopyMatching(ask as CFDictionary, &found) == errSecSuccess ? (found as? Data).flatMap { String(data: $0, encoding: .utf8) } : nil
        }
        set {
            SecItemDelete(query as CFDictionary)
            guard let newValue else { return }
            var item = query
            item[kSecValueData as String] = Data(newValue.utf8)
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(item as CFDictionary, nil)
        }
    }
}

extension Handoff {
    /// Nil when the app isn't open.
    static func fetch() async -> Handoff? {
        for port in ports {
            if let data = await withCheckedContinuation({ c in Reader(port: port) { c.resume(returning: $0) }.start() }), let h = Handoff.open(data) { return h }
        }
        return nil
    }
}

/// Reads until the app hangs up. Everything happens on `queue`.
private final class Reader: @unchecked Sendable {
    private let queue = DispatchQueue(label: "handoff")
    private let connection: NWConnection
    private var finish: ((Data?) -> Void)?
    private var received = Data()

    init(port: UInt16, finish: @escaping (Data?) -> Void) {
        connection = NWConnection(to: .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!), using: .tcp)
        self.finish = finish
    }
    func start() {
        connection.stateUpdateHandler = { [self] state in
            switch state {
            case .ready: receive()
            case .failed, .waiting, .cancelled: end(nil)  // Waiting means that nobody listens there.
            default: break
            }
        }
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 3) { [self] in end(nil) }
    }
    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [self] data, _, isComplete, error in
            if let data { received.append(data) }
            if isComplete { end(received) } else if error != nil { end(nil) } else { receive() }
        }
    }
    private func end(_ data: Data?) {
        guard let finish else { return }
        self.finish = nil
        connection.stateUpdateHandler = nil
        connection.cancel()
        finish(data)
    }
}
