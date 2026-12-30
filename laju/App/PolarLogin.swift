import AuthenticationServices
import Foundation
import LajuKit
import Network

/// Signs in on Polar's own page. Polar sends the answer to http://localhost:8722/callback, which for a moment is
/// this app: it passes the answer on to `laju://`, and that closes the page.
@MainActor final class PolarLogin: NSObject, ASWebAuthenticationPresentationContextProviding {
    nonisolated static let redirect = "http://localhost:8722/callback"
    enum Problem: Error {
        case closed, denied, busy
        var text: String {
            switch self {
            case .closed: "The sign-in page was closed."
            case .denied: "Polar didn't give access. Check that the redirect address of your client is \(PolarLogin.redirect)."
            case .busy: "Couldn't start the sign-in. Close Laju and open it again."
            }
        }
    }
    private var session: ASWebAuthenticationSession?
    private var listener: NWListener?

    func run(client: String, secret: String) async throws -> PolarAPI.Login {
        let state = UUID().uuidString
        try await listen()
        defer { listener?.cancel(); listener = nil }
        var c = URLComponents(string: PolarAPI.authorize)!
        c.queryItems = [.init(name: "response_type", value: "code"), .init(name: "scope", value: "accesslink.read_all"), .init(name: "client_id", value: client),
                        .init(name: "redirect_uri", value: Self.redirect), .init(name: "state", value: state)]
        let answer = try await page(c.url!)
        let items = URLComponents(url: answer, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard items.first(where: { $0.name == "state" })?.value == state, let code = items.first(where: { $0.name == "code" })?.value else { throw Problem.denied }
        return try await PolarAPI.login(client: client, secret: secret, code: code, redirect: Self.redirect)
    }

    private func page(_ url: URL) async throws -> URL {
        defer { session = nil }
        return try await withCheckedThrowingContinuation { continuation in
            let s = ASWebAuthenticationSession(url: url, callbackURLScheme: Address.scheme) { answer, _ in
                if let answer { continuation.resume(returning: answer) } else { continuation.resume(throwing: Problem.closed) }
            }
            s.presentationContextProvider = self
            session = s
            s.start()
        }
    }
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
    }

    private func listen() async throws {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        parameters.requiredInterfaceType = .loopback  // Only this phone can knock.
        guard let new = try? NWListener(using: parameters, on: 8722) else { throw Problem.busy }
        listener = new
        let queue = DispatchQueue(label: "polar-login")
        new.newConnectionHandler = { Self.forward($0, queue) }
        let isReady = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            new.stateUpdateHandler = { [weak new] state in
                switch state {
                case .ready: new?.stateUpdateHandler = nil; continuation.resume(returning: true)
                case .failed, .waiting: new?.stateUpdateHandler = nil; continuation.resume(returning: false)
                default: break
                }
            }
            new.start(queue: queue)
        }
        if !isReady { throw Problem.busy }
    }
    nonisolated private static func forward(_ c: NWConnection, _ queue: DispatchQueue) {
        c.start(queue: queue)
        c.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { data, _, _, _ in
            // "GET /callback?code=...&state=... HTTP/1.1"
            let words = String(decoding: data ?? Data(), as: UTF8.self).split(whereSeparator: \.isWhitespace), prefix = "/callback?"
            let head = words.count > 1 && words[1].hasPrefix(prefix) ? "302 Found\r\nLocation: laju://callback?\(words[1].dropFirst(prefix.count))" : "404 Not Found"
            c.send(content: Data("HTTP/1.1 \(head)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".utf8), completion: .contentProcessed { _ in c.cancel() })
        }
    }
}
