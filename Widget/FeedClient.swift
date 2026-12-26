import Foundation
import LirikCore
import Network

/// Asks the app, which keeps running in the background, for the song.
enum FeedClient {
    /// Nil when the app isn't running.
    static func fetch() async -> LyricsFeed? {
        for port in FeedPort.all {
            if let data = await read(port), let feed = try? JSONDecoder().decode(LyricsFeed.self, from: data),
               !feed.cards.isEmpty { return feed }
        }
        return nil
    }

    private static func read(_ port: UInt16) async -> Data? {
        await withCheckedContinuation { continuation in
            Reader(port: port) { continuation.resume(returning: $0) }.start()
        }
    }

    /// Reads until the app hangs up. Everything happens on `queue`.
    private final class Reader: @unchecked Sendable {
        private let queue = DispatchQueue(label: "feed-client")
        private let connection: NWConnection
        private var finish: ((Data?) -> Void)?
        private var received = Data()

        init(port: UInt16, finish: @escaping (Data?) -> Void) {
            connection = NWConnection(to: FeedPort.endpoint(port), using: .tcp)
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
}
