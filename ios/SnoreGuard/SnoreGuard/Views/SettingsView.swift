import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var monitorVM: MonitorViewModel
    @State private var draftServerURL = AppConfig.serverBaseURL

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Detection Calibration
                    VStack(alignment: .leading, spacing: 14) {
                        Text("声学打鼾识别参数")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(SleepTheme.textPrimary)

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("触发分贝阈值")
                                Spacer()
                                Text("\(Int(appState.settings.snoreDbThreshold)) dB")
                                    .foregroundColor(SleepTheme.lunarGold)
                                    .monospacedDigit()
                            }
                            .font(.subheadline)
                            Slider(value: $appState.settings.snoreDbThreshold, in: 35...68, step: 1)
                        }

                        Picker("频谱灵敏度", selection: $appState.settings.sensitivity) {
                            Text("保守").tag("low")
                            Text("平衡").tag("medium")
                            Text("高灵敏").tag("high")
                        }
                        .pickerStyle(.segmented)

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("最短有效片段")
                                Spacer()
                                Text("\(String(format: "%.1f", appState.settings.minClipSeconds)) 秒")
                                    .foregroundColor(SleepTheme.lunarGold)
                                    .monospacedDigit()
                            }
                            .font(.subheadline)
                            Slider(value: $appState.settings.minClipSeconds, in: 1.5...6.0, step: 0.5)
                        }
                    }
                    .bedsideCard()

                    // Anti-Snore Reminder
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text("智能轻柔止鼾提醒")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(SleepTheme.textPrimary)
                            Spacer()
                            Button("试听 / 试震") {
                                AntiSnoreAlertService.shared.trigger(mode: appState.settings.antiSnoreMode)
                            }
                            .font(.caption.weight(.medium))
                            .foregroundColor(SleepTheme.lunarGold)
                        }

                        Toggle("开启连续高强度打鼾轻提醒", isOn: $appState.settings.antiSnoreEnabled)
                            .font(.subheadline)
                            .tint(SleepTheme.quietTeal)

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("连续触发时长")
                                Spacer()
                                Text("\(appState.settings.antiSnoreTriggerSeconds) 秒")
                                    .foregroundColor(SleepTheme.lunarGold)
                                    .monospacedDigit()
                            }
                            .font(.subheadline)
                            Slider(
                                value: Binding(
                                    get: { Double(appState.settings.antiSnoreTriggerSeconds) },
                                    set: { appState.settings.antiSnoreTriggerSeconds = Int($0) }
                                ),
                                in: 4...30,
                                step: 1
                            )
                        }

                        Picker("提醒方式", selection: $appState.settings.antiSnoreMode) {
                            Text("铃音+震动").tag("both")
                            Text("仅铃音").tag("gentle_chime")
                            Text("仅震动").tag("vibrate")
                        }
                        .pickerStyle(.segmented)

                        Button {
                            Task { await appState.saveSettings() }
                        } label: {
                            Text("保存监测设置")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(SleepTheme.goldInk)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(SleepTheme.lunarGold)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                    .bedsideCard()

                    // Auto-Schedule Card (Native iOS Time Pickers)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("定时自动监测计划")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(SleepTheme.textPrimary)

                        Toggle("开启每日定时自动监测", isOn: Binding(
                            get: { appState.settings.autoScheduleEnabled },
                            set: { newVal in
                                appState.settings.autoScheduleEnabled = newVal
                                monitorVM.resyncScheduleTimes(appState: appState)
                                Task { await appState.saveSettings() }
                            }
                        ))
                        .font(.subheadline)
                        .tint(SleepTheme.quietTeal)

                        DatePicker(
                            "自动开启时间",
                            selection: Binding(
                                get: { DateFormatters.date(fromHHMM: appState.settings.autoStartTime, fallbackHour: 1, fallbackMinute: 0) },
                                set: { newDate in
                                    appState.settings.autoStartTime = DateFormatters.hhmm(from: newDate)
                                    monitorVM.resyncScheduleTimes(appState: appState)
                                    Task { await appState.saveSettings() }
                                }
                            ),
                            displayedComponents: .hourAndMinute
                        )
                        .font(.subheadline)
                        .tint(SleepTheme.lunarGold)

                        DatePicker(
                            "自动结束时间",
                            selection: Binding(
                                get: { DateFormatters.date(fromHHMM: appState.settings.autoStopTime, fallbackHour: 7, fallbackMinute: 0) },
                                set: { newDate in
                                    appState.settings.autoStopTime = DateFormatters.hhmm(from: newDate)
                                    monitorVM.resyncScheduleTimes(appState: appState)
                                    Task { await appState.saveSettings() }
                                }
                            ),
                            displayedComponents: .hourAndMinute
                        )
                        .font(.subheadline)
                        .tint(SleepTheme.lunarGold)

                        Text("选择时间后会自动保存；配合 iPhone「快捷指令 → 自动化 → 连接充电器时打开 URL：snoreguard://autostart」可实现全自动值守。")
                            .font(.caption)
                            .foregroundColor(SleepTheme.textSecondary)
                    }
                    .bedsideCard()

                    // Huawei Cloud Server Endpoint
                    VStack(alignment: .leading, spacing: 10) {
                        Text("华为云服务地址")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(SleepTheme.textPrimary)
                        TextField("https://124.70.89.149", text: $draftServerURL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .font(.subheadline)
                            .padding(11)
                            .background(SleepTheme.background.opacity(0.65))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        Button("更新服务地址") {
                            appState.updateServerURL(draftServerURL)
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundColor(SleepTheme.lunarGold)
                    }
                    .bedsideCard()
                }
                .padding(16)
            }
            .background(SleepTheme.background.ignoresSafeArea())
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                draftServerURL = appState.serverURL
            }
        }
    }
}
