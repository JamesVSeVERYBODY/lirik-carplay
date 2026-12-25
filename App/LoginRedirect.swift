import Foundation
import Network

/// Spotify's dashboard can refuse custom URL schemes, but accepts a loopback address. During login this
/// answers http://127.0.0.1:8000/callback on the phone itself and forwards it to `lirikmobil://`,
/// which closes the login sheet and hands the reply to the app.
final class LoginRedirect {
    static let uri = "http://127.0.0.1:8000/callback"

    private let queue = DispatchQueue(label: "login-redirect")
    private var listener: NWListener?

    func start() async throws {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: 8000)
        let listener = try NWListener(using: parameters)
        self.listener = listener

        let queue = self.queue
        listener.newConnectionHandler = { Self.forward($0, on: queue) }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            listener.stateUpdateHandler = { [weak listener] state in
                switch state {
                case .ready:
                    listener?.stateUpdateHandler = nil  // Only the first answer counts.
                    continuation.resume()
                case .failed(let error), .waiting(let error):
                    listener?.stateUpdateHandler = nil
                    continuation.resume(throwing: error)
                default:
                    break
                }
            }
            listener.start(queue: queue)
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private static func forward(_ connection: NWConnection, on queue: DispatchQueue) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { data, _, _, _ in
            // First line: "GET /callback?code=...&state=... HTTP/1.1"
            let words = String(decoding: data ?? Data(), as: UTF8.self).split(whereSeparator: \.isWhitespace)
            let prefix = "/callback?"
            let reply: String
            if words.count > 1, words[1].hasPrefix(prefix) {
                let query = words[1].dropFirst(prefix.count)
                reply = "HTTP/1.1 302 Found\r\nLocation: lirikmobil://callback?\(query)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
            } else {
                reply = "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
            }
            connection.send(content: Data(reply.utf8), completion: .contentProcessed { _ in connection.cancel() })
        }
    }
}
