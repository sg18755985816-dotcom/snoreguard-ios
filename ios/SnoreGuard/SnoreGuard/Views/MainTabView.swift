import SwiftUI

struct MainTabView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var monitorVM: MonitorViewModel
    @State private var selectedTab = 0

    var body: some View {
        ZStack(alignment: .top) {
            TabView(selection: $selectedTab) {
                MonitorView()
                    .tabItem {
                        Label("监测", systemImage: "waveform.path.ecg")
                    }
                    .tag(0)

                ReportsView()
                    .tabItem {
                        Label("报告", systemImage: "doc.text.magnifyingglass")
                    }
                    .tag(1)

                TrendsView()
                    .tabItem {
                        Label("趋势", systemImage: "chart.xyaxis.line")
                    }
                    .tag(2)

                SettingsView()
                    .tabItem {
                        Label("设置", systemImage: "slider.horizontal.3")
                    }
                    .tag(3)
            }

            if let toast = appState.toastMessage {
                Text(toast)
                    .font(.footnote.weight(.medium))
                    .foregroundColor(SleepTheme.textPrimary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(SleepTheme.panel)
                    .overlay(
                        Capsule().stroke(SleepTheme.lunarGold.opacity(0.4), lineWidth: 1)
                    )
                    .clipShape(Capsule())
                    .shadow(color: .black.opacity(0.4), radius: 12, y: 6)
                    .padding(.top, 10)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            if monitorVM.isDimMode {
                BedsideDimOverlay(monitorVM: monitorVM)
                    .transition(.opacity)
                    .zIndex(50)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: appState.toastMessage)
        .animation(.easeInOut(duration: 0.25), value: monitorVM.isDimMode)
    }
}

private struct BedsideDimOverlay: View {
    @ObservedObject var monitorVM: MonitorViewModel

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 12) {
                TimelineView(.periodic(from: .now, by: 15)) { context in
                    Text(context.date, format: .dateTime.hour().minute())
                        .font(.system(size: 64, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(SleepTheme.lunarGold.opacity(0.36))
                }
                Text(
                    monitorVM.isScheduleArmed
                        ? "夜间值守待命 · \(monitorVM.formattedScheduleCountdown) 后自动开启监测"
                        : (monitorVM.isCountingDown
                            ? "等待入睡倒计时 · \(monitorVM.formattedCountdown) 后自动监测"
                            : "\(monitorVM.acousticState.label) · \(Int(monitorVM.currentDb)) dB")
                )
                    .font(.subheadline)
                    .foregroundColor(SleepTheme.textSecondary.opacity(0.45))
                Spacer().frame(height: 60)
                Text("轻触屏幕任意处恢复显示")
                    .font(.caption)
                    .foregroundColor(SleepTheme.textMuted.opacity(0.35))
            }
        }
        .onTapGesture {
            monitorVM.isDimMode = false
        }
    }
}
