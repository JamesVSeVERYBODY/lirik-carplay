import AuthenticationServices
import CryptoKit
import Foundation
import LirikCore
import Observation
import UIKit

enum SpotifyError: LocalizedError {
    case missingClientID, loginFailed(String), loggedOut, refused, rateLimited(Int), http(Int)

    var errorDescription: String? {
        switch self {
        case .missingClientID: "Isi Client ID Spotify dulu."
        case .loginFailed(let reason): "Login Spotify gagal: \(reason)"
        case .loggedOut: "Sesi Spotify habis. Hubungkan lagi."
        case .refused: "Spotify nolak akses. Cek akun Premium dan daftar user di Dashboard Spotify."
        case .rateLimited(let seconds): "Spotify minta nunggu \(seconds) detik."
        case .http(let code): "Spotify error \(code)."
        }
    }
}

/// Spotify login (PKCE, so no client secret) and the "what's playing" request.
@MainActor @Observable
final class Spotify: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let redirectURI = LoginRedirect.uri
    private static let refreshKey = "spotify-refresh-token"

    private(set) var isConnected: Bool = Keychain.read(Spotify.refreshKey) != nil
    var clientID: String = UserDefaults.standard.string(forKey: "clientID") ?? "" {
        didSet { UserDefaults.standard.set(clientID, forKey: "clientID") }
    }

    @ObservationIgnored private var accessToken: String?
    @ObservationIgnored private var expiresAt = Date.distantPast
    @ObservationIgnored private var session: ASWebAuthenticationSession?

    // MARK: Login

    func connect() async throws {
        let id = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else { throw SpotifyError.missingClientID }
        clientID = id

        let verifier = Self.randomString()
        let state = Self.randomString()
        let challenge = Self.base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))

        var components = URLComponents(string: "https://accounts.spotify.com/authorize")!
        components.queryItems = [
            .init(name: "client_id", value: id),
            .init(name: "response_type", value: "code"),
            .init(name: "redirect_uri", value: Self.redirectURI),
            .init(name: "scope", value: "user-read-currently-playing"),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "code_challenge", value: challenge),
            .init(name: "state", value: state),
        ]

        let redirect = LoginRedirect()
        defer { redirect.stop() }
        do { try await redirect.start() } catch {
            throw SpotifyError.loginFailed("port 8000 di HP nggak bisa dibuka. Tutup app-nya, buka lagi, coba ulang.")
        }
        let callback = try await openLogin(components.url!)
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard value("state") == state else { throw SpotifyError.loginFailed("jawaban nggak cocok") }
        guard let code = value("code") else { throw SpotifyError.loginFailed(value("error") ?? "nggak ada kode") }

        try await requestToken([
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": Self.redirectURI,
            "client_id": id,
            "code_verifier": verifier,
        ])
    }

    func disconnect() {
        Keychain.delete(Self.refreshKey)
        accessToken = nil
        expiresAt = .distantPast
        isConnected = false
    }

    private func openLogin(_ url: URL) async throws -> URL {
        defer { session = nil }
        return try await withCheckedThrowingContinuation { continuation in
            let login = ASWebAuthenticationSession(url: url, callbackURLScheme: "lirikmobil") { callback, error in
                if let callback {
                    continuation.resume(returning: callback)
                } else {
                    continuation.resume(throwing: SpotifyError.loginFailed(error?.localizedDescription ?? "dibatalkan"))
                }
            }
            login.presentationContextProvider = self
            session = login
            login.start()
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.compactMap(\.keyWindow).first ?? ASPresentationAnchor()
    }

    // MARK: Tokens

    private struct TokenResponse: Decodable {
        let access_token: String
        let expires_in: Int
        let refresh_token: String?
    }

    private func requestToken(_ form: [String: String]) async throws {
        var request = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        request.httpBody = Data(form.map { key, value in
            "\(key)=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value)"
        }.joined(separator: "&").utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 400 || status == 401 {  // The grant is no longer valid.
            disconnect()
            throw SpotifyError.loggedOut
        }
        guard status == 200 else { throw SpotifyError.http(status) }

        let token = try JSONDecoder().decode(TokenResponse.self, from: data)
        accessToken = token.access_token
        expiresAt = Date.now.addingTimeInterval(Double(token.expires_in) - 60)
        if let refresh = token.refresh_token { Keychain.save(refresh, for: Self.refreshKey) }
        isConnected = true
    }

    private func validToken() async throws -> String {
        if let accessToken, expiresAt > .now { return accessToken }
        guard let refresh = Keychain.read(Self.refreshKey) else { throw SpotifyError.loggedOut }
        try await requestToken(["grant_type": "refresh_token", "refresh_token": refresh, "client_id": clientID])
        guard let accessToken else { throw SpotifyError.loggedOut }
        return accessToken
    }

    // MARK: What's playing

    private struct NowPlaying: Decodable {
        struct Item: Decodable {
            struct Named: Decodable { let name: String }
            struct Album: Decodable {
                struct Cover: Decodable { let url: URL; let width: Int? }
                let name: String
                let images: [Cover]?
                /// Around 300 pixels wide is plenty. Spotify lists the largest first.
                var cover: URL? { (images?.first { ($0.width ?? 0) <= 320 } ?? images?.last)?.url }
            }
            let id: String?
            let name: String
            let duration_ms: Int
            let artists: [Named]?
            let album: Album?
        }
        let progress_ms: Int?
        let is_playing: Bool
        let item: Item?
    }

    /// Nil when nothing is playing, or during an ad.
    func nowPlaying() async throws -> Playback? {
        var request = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/player/currently-playing")!,
                                 cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue("Bearer \(try await validToken())", forHTTPHeaderField: "Authorization")

        let sent = Date.now
        let (data, response) = try await URLSession.shared.data(for: request)
        let received = Date.now
        let http = response as? HTTPURLResponse

        switch http?.statusCode ?? 0 {
        case 200: break
        case 204: return nil
        case 401:
            accessToken = nil  // The next check asks for a fresh token.
            throw SpotifyError.http(401)
        case 403: throw SpotifyError.refused
        case 429: throw SpotifyError.rateLimited(Int(http?.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 10)
        case let code: throw SpotifyError.http(code)
        }

        let now = try JSONDecoder().decode(NowPlaying.self, from: data)
        guard let item = now.item else { return nil }
        return Playback(
            trackID: item.id ?? "\(item.name)-\(item.duration_ms)",
            title: item.name,
            artist: item.artists?.first?.name ?? "",
            album: item.album?.name ?? "",
            durationMs: item.duration_ms,
            progressMs: now.progress_ms ?? 0,
            // Spotify measured the position about halfway through the round trip.
            sampledAt: sent.addingTimeInterval(received.timeIntervalSince(sent) / 2),
            isPlaying: now.is_playing,
            artworkURL: item.album?.cover)
    }

    // MARK: Helpers

    private static func randomString() -> String {
        base64URL(SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) })
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
