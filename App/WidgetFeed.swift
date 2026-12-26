import Foundation
import LirikCore
import Network
import Observation
import WidgetKit

/// Hands the song to the CarPlay widget, and tells iOS to fetch it when something changed.
/// iOS doesn't count these reloads against the widget's daily limit while the app plays audio.
@MainActor @Observable
final class WidgetFeed {
    static let kind = "LirikWidget"

    // Shown under Status.
    private(set) var fetches = 0
    private(set) var isListening = false

    @ObservationIgnored private var feed: LyricsFeed?
    @ObservationIgnored private var listener: NWListener?
    @ObservationIgnored private var portIndex = 0
    @ObservationIgnored private var reloadTask: Task<Void, Never>?

    func start() {
        fetches = 0
        listen()
    }

    func stop() {
        reloadTask?.cancel()
        listener?.cancel()
        listener = nil
        isListening = false
        feed = nil
        // The widget finds nobody home, and says that the app has to be opened.
        WidgetCenter.shared.reloadTimelines(ofKind: Self.kind)
    }

    /// Opens the door again if iOS closed it.
    func check() {
        if listener == nil { listen() }
    }

    /// `isTemporary` is for cards that are probably replaced within a second.
    func publish(_ new: LyricsFeed, isTemporary: Bool = false) {
        guard new != feed else { return }
        feed = new
        reloadTask?.cancel()
        reloadTask = Task {
            try? await Task.sleep(for: .milliseconds(isTemporary ? 2000 : 250))
            guard !Task.isCancelled else { return }
            WidgetCenter.shared.reloadTimelines(ofKind: Self.kind)
        }
    }

    private func listen() {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        parameters.requiredLocalEndpoint = FeedPort.endpoint(FeedPort.all[portIndex])
        guard let new = try? NWListener(using: parameters) else { return }
        listener = new
        new.newConnectionHandler = { [weak self] connection in
            Task { @MainActor [weak self] in self?.answer(connection) }
        }
        new.stateUpdateHandler = { [weak self, weak new] state in
            Task { @MainActor [weak self, weak new] in
                guard let self, let new, self.listener === new else { return }
                switch state {
                case .ready:
                    self.isListening = true
                case .failed, .waiting:
                    // The next check, a few seconds from now, tries the next port.
                    new.cancel()
                    self.listener = nil
                    self.isListening = false
                    self.portIndex = (self.portIndex + 1) % FeedPort.all.count
                default:
                    break
                }
            }
        }
        new.start(queue: .main)
    }

    private func answer(_ connection: NWConnection) {
        guard let feed, let data = try? JSONEncoder().encode(feed) else { return connection.cancel() }
        fetches += 1
        connection.start(queue: .main)
        connection.send(content: data, contentContext: .finalMessage, isComplete: true,
                        completion: .contentProcessed { _ in connection.cancel() })
    }
}
