import ActivityKit
import AppIntents
import Foundation
import LajuKit
import SwiftUI

/// The card on the Lock Screen and in the Dynamic Island while a workout runs.
struct LajuAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var since: Date            // A clock from here shows the time without the pauses.
        var paused: Double?
        var pace: Double?
        var kmh: Double
        var km: Double
        var calories: Int
        var bpm: Int?
        var zone: Int?
        var cue: String?
        var sets: Int
        var restSince: Date?
    }
    var sport: Sport
}

/// What a tap outside the app asks for, until the app is ready to do it.
@MainActor @Observable final class Wish {
    static let shared = Wish()
    var sport: Sport?
}

struct StartRun: AppIntent {
    static let title: LocalizedStringResource = "Start a run"
    static let openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { Wish.shared.sport = .run; return .result() }
}
struct StartGym: AppIntent {
    static let title: LocalizedStringResource = "Start the gym"
    static let openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { Wish.shared.sport = .gym; return .result() }
}
struct StartRide: AppIntent {
    static let title: LocalizedStringResource = "Start a ride"
    static let openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { Wish.shared.sport = .ride; return .result() }
}
