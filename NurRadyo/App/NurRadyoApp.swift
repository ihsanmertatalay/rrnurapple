import SwiftUI

@main
struct NurRadyoApp: App {
    @StateObject private var environment = AppEnvironment()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ListenerScreen()
                .environmentObject(environment)
                .environmentObject(environment.store)
                .environmentObject(environment.player)
                .environmentObject(environment.sleepTimer)
                .environmentObject(environment.ticker)
                .environmentObject(environment.contact)
                .environmentObject(environment.images)
                .preferredColorScheme(.dark)
                .tint(Palette.gold)
                .onAppear { environment.setForeground(scenePhase != .background) }
                .onChange(of: scenePhase) { phase in
                    // Bildirim merkezi vb. açıkken (.inactive) ekran hâlâ görünür
                    environment.setForeground(phase != .background)
                }
        }
    }
}
