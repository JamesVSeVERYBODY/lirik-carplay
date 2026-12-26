import Foundation
import Network

/// The app and its widget are separate programs. They normally share data through an App Group, but
/// Sideloadly with a free Apple ID doesn't always provide one. So the app answers on the phone's own
/// loopback address, which only the phone itself can reach and which works however the app is signed.
enum FeedPort {
    /// More than one, in case another app has the first.
    static let all: [UInt16] = [47831, 47832, 47833]

    static func endpoint(_ port: UInt16) -> NWEndpoint {
        .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!)
    }
}
