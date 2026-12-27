import SwiftUI
import SwiftData

@main
struct AchatsMaisonApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: Achat.self)
    }
}
