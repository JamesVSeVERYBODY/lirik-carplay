import CryptoKit
import Foundation

/// What the app gives its widgets. The two are separate programs, and Sideloadly with a free Apple ID doesn't always
/// give them a shared folder. So while the app is open it answers on the phone's own loopback address, and the
/// widgets keep what they get in their own storage. It goes encrypted, so another app that happens to knock there
/// can't simply read it.
public struct Handoff: Codable {
    public var token: String
    public var user: String
    public var board: Board
    public var profile: Profile
    public init(token: String, user: String, board: Board, profile: Profile) { self.token = token; self.user = user; self.board = board; self.profile = profile }

    public static let ports: [UInt16] = [47841, 47842, 47843]
    private static let key = SymmetricKey(data: SHA256.hash(data: Data("laju app and widgets 7c1f0e6a94b2".utf8)))

    public static func seal(_ h: Handoff) -> Data? { (try? JSONEncoder().encode(h)).flatMap { try? AES.GCM.seal($0, using: key).combined } }
    public static func open(_ data: Data) -> Handoff? {
        guard let box = try? AES.GCM.SealedBox(combined: data), let plain = try? AES.GCM.open(box, using: key) else { return nil }
        return try? JSONDecoder().decode(Handoff.self, from: plain)
    }
}
