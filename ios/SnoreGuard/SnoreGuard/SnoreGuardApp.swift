import SwiftUI

@main
struct SnoreGuardApp: App {
    @StateObject private var appState = AppState()
    @StateObject private var monitorVM = MonitorViewModel()

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environmentObject(appState)
                .environmentObject(monitorVM)
                .preferredColorScheme(.dark)
                .tint(SleepTheme.lunarGold)
                .onAppear {
                    LocalStore.cleanupOldLocalClips(keepingDays: 7)
                    monitorVM.startScheduleEngine(appState: appState)
                }
                .onOpenURL { url in
                    Task {
                        await monitorVM.handleIncomingURL(url, appState: appState)
                    }
                }
        }
    }
}
