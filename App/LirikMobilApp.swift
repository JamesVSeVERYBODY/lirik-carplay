import SwiftUI

@main
struct LirikMobilApp: App {
    @State private var engine = LirikEngine()

    var body: some Scene {
        WindowGroup { HomeView(engine: engine) }
    }
}
