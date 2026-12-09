import Foundation
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    @Published var settings: UserSettings = UserSettings()
    @Published var sessions: [SleepSessionSummary] = []
    @Published var trends: TrendsResponse?
    @Published var serverURL: String = AppConfig.serverBaseURL
    @Published var toastMessage: String?

    init() {
        Task {
            await loadInitialData()
        }
    }

    func showToast(_ message: String) {
        toastMessage = message
        Task {
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if toastMessage == message {
                toastMessage = nil
            }
        }
    }

    func loadInitialData() async {
        if let fetched = try? await APIClient.shared.fetchSettings() {
            self.settings = fetched
        }
        await refreshSessions()
    }

    func updateServerURL(_ newURL: String) {
        AppConfig.serverBaseURL = newURL
        serverURL = AppConfig.serverBaseURL
        showToast("服务地址已更新")
        Task { await loadInitialData() }
    }

    func saveSettings() async {
        do {
            let updated = try await APIClient.shared.updateSettings(settings)
            self.settings = updated
            showToast("监测设置已保存")
        } catch {
            showToast("保存失败：\(error.localizedDescription)")
        }
    }

    func refreshSessions() async {
        do {
            self.sessions = try await APIClient.shared.listSessions(limit: 40)
        } catch {
            showToast("获取睡眠记录失败：\(error.localizedDescription)")
        }
    }

    func refreshTrends(days: Int = 7) async {
        do {
            self.trends = try await APIClient.shared.fetchTrends(days: days)
        } catch {
            showToast("加载趋势失败：\(error.localizedDescription)")
        }
    }

    func seedDemoData() async {
        do {
            try await APIClient.shared.seedDemoData()
            showToast("已加载近 7 天演示睡眠数据")
            await refreshSessions()
            await refreshTrends(days: 7)
        } catch {
            showToast("加载演示数据失败：\(error.localizedDescription)")
        }
    }
}
