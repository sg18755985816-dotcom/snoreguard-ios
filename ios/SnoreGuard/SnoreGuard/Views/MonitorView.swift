import SwiftUI

struct MonitorView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var vm: MonitorViewModel

    private let availableFactors = ["侧睡", "仰睡", "规律作息", "加湿器", "饮酒", "熬夜", "鼻塞", "运动后疲劳"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Bedside Live Gauge Card
                    VStack(spacing: 18) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 4) {
                                TimelineView(.periodic(from: .now, by: 15)) { context in
                                    Text(context.date, format: .dateTime.hour().minute())
                                        .font(.system(size: 32, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundColor(SleepTheme.textPrimary)
                                }
                                Text(vm.isMonitoring ? "后台音频监测已激活 · 锁屏仍持续运行" : "置于床头 30-60cm · 支持息屏整夜守护")
                                    .font(.caption)
                                    .foregroundColor(SleepTheme.textSecondary)
                            }
                            Spacer()
                            Button {
                                vm.isDimMode = true
                            } label: {
                                Image(systemName: "moon.zzz.fill")
                                    .font(.system(size: 16))
                                    .foregroundColor(SleepTheme.lunarGold)
                                    .frame(width: 38, height: 38)
                                    .background(SleepTheme.panel)
                                    .clipShape(Circle())
                            }
                            .accessibilityLabel("切换护眼暗屏模式")
                        }

                        // Circular Acoustic Meter
                        ZStack {
                            Circle()
                                .trim(from: 0.14, to: 0.86)
                                .stroke(SleepTheme.border, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                                .rotationEffect(.degrees(90))
                                .frame(width: 196, height: 196)

                            let progress = min(max((vm.currentDb - 26.0) / 56.0, 0.03), 1.0)
                            Circle()
                                .trim(from: 0.14, to: 0.14 + 0.72 * progress)
                                .stroke(
                                    SleepTheme.color(for: vm.acousticState),
                                    style: StrokeStyle(lineWidth: 9, lineCap: .round)
                                )
                                .rotationEffect(.degrees(90))
                                .frame(width: 196, height: 196)
                                .animation(.easeOut(duration: 0.12), value: vm.currentDb)

                            VStack(spacing: 4) {
                                Text("\(Int(vm.currentDb.rounded()))")
                                    .font(.system(size: 48, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundColor(SleepTheme.textPrimary)
                                Text("dB SPL")
                                    .font(.caption2.weight(.semibold))
                                    .tracking(1.2)
                                    .foregroundColor(SleepTheme.textMuted)
                                Text(vm.acousticState.label)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(SleepTheme.color(for: vm.acousticState))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 4)
                                    .background(SleepTheme.color(for: vm.acousticState).opacity(0.16))
                                    .clipShape(Capsule())
                                    .padding(.top, 4)
                            }
                        }
                        .padding(.vertical, 4)

                        // Real-time 24-band Frequency Spectrum
                        HStack(alignment: .bottom, spacing: 4) {
                            ForEach(0..<vm.spectrumBands.count, id: \.self) { idx in
                                let amp = vm.spectrumBands[idx]
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(idx < 9 ? SleepTheme.color(for: vm.acousticState) : SleepTheme.textMuted.opacity(0.45))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: max(4, amp * 34))
                            }
                        }
                        .frame(height: 36)
                        .padding(.horizontal, 6)

                        // Live Metrics Strip
                        HStack {
                            liveMetric("监测时长", formatHMS(vm.elapsedSeconds))
                            liveMetric("打鼾片段", "\(vm.capturedClips.count) 段")
                            liveMetric("打鼾累计", DateFormatters.durationString(seconds: vm.totalSnoreSeconds))
                            liveMetric("止鼾提醒", "\(vm.antiSnoreTriggers) 次")
                        }
                        .padding(.vertical, 12)
                        .background(SleepTheme.background.opacity(0.65))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                        // Auto-Schedule 01:00 -> 07:00 Control with Native iOS Time Pickers
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("定时自动监测")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(SleepTheme.textPrimary)
                                    Text(
                                        appState.settings.autoScheduleEnabled
                                            ? "每天 \(appState.settings.autoStartTime) 开启 → \(appState.settings.autoStopTime) 结束"
                                            : "定时计划已关闭"
                                    )
                                    .font(.caption)
                                    .foregroundColor(SleepTheme.textSecondary)
                                }
                                Spacer()
                                Toggle("", isOn: Binding(
                                    get: { appState.settings.autoScheduleEnabled },
                                    set: { newVal in
                                        appState.settings.autoScheduleEnabled = newVal
                                        vm.resyncScheduleTimes(appState: appState)
                                        Task { await appState.saveSettings() }
                                    }
                                ))
                                .labelsHidden()
                                .tint(SleepTheme.quietTeal)
                            }

                            if appState.settings.autoScheduleEnabled {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("自动开启")
                                            .font(.caption2)
                                            .foregroundColor(SleepTheme.textSecondary)
                                        DatePicker(
                                            "自动开启",
                                            selection: Binding(
                                                get: { DateFormatters.date(fromHHMM: appState.settings.autoStartTime, fallbackHour: 1, fallbackMinute: 0) },
                                                set: { newDate in
                                                    appState.settings.autoStartTime = DateFormatters.hhmm(from: newDate)
                                                    vm.resyncScheduleTimes(appState: appState)
                                                    Task { await appState.saveSettings() }
                                                }
                                            ),
                                            displayedComponents: .hourAndMinute
                                        )
                                        .labelsHidden()
                                        .datePickerStyle(.compact)
                                        .tint(SleepTheme.lunarGold)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(10)
                                    .background(SleepTheme.background.opacity(0.45))
                                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

                                    Image(systemName: "arrow.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(SleepTheme.textMuted)

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("自动结束")
                                            .font(.caption2)
                                            .foregroundColor(SleepTheme.textSecondary)
                                        DatePicker(
                                            "自动结束",
                                            selection: Binding(
                                                get: { DateFormatters.date(fromHHMM: appState.settings.autoStopTime, fallbackHour: 7, fallbackMinute: 0) },
                                                set: { newDate in
                                                    appState.settings.autoStopTime = DateFormatters.hhmm(from: newDate)
                                                    vm.resyncScheduleTimes(appState: appState)
                                                    Task { await appState.saveSettings() }
                                                }
                                            ),
                                            displayedComponents: .hourAndMinute
                                        )
                                        .labelsHidden()
                                        .datePickerStyle(.compact)
                                        .tint(SleepTheme.lunarGold)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(10)
                                    .background(SleepTheme.background.opacity(0.45))
                                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                }

                                Button {
                                    Task { await vm.armScheduledStandby(appState: appState) }
                                } label: {
                                    Text(
                                        vm.isScheduleArmed
                                            ? "取消夜间值守（\(appState.settings.autoStartTime) 自动开启）"
                                            : "开启 \(appState.settings.autoStartTime) 夜间值守（到点自动启停）"
                                    )
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(vm.isScheduleArmed ? SleepTheme.quietTeal : SleepTheme.lunarGold)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background((vm.isScheduleArmed ? SleepTheme.quietTeal : SleepTheme.lunarGold).opacity(0.16))
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                            }
                        }
                        .padding(12)
                        .background(SleepTheme.panel)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                        // Delayed Start Picker (avoid bedtime music false positives)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("延迟启动（避开睡前听歌）")
                                    .font(.caption)
                                    .foregroundColor(SleepTheme.textSecondary)
                                Spacer()
                                Text(vm.delayMinutes > 0 ? "\(vm.delayMinutes) 分钟后自动开始" : "点击后立即开始")
                                    .font(.caption)
                                    .foregroundColor(SleepTheme.textMuted)
                            }
                            HStack(spacing: 6) {
                                ForEach(vm.delayOptions, id: \.self) { mins in
                                    let active = vm.delayMinutes == mins
                                    Button {
                                        if !vm.isMonitoring && !vm.isCountingDown && !vm.isScheduleArmed {
                                            vm.delayMinutes = mins
                                        }
                                    } label: {
                                        Text(mins == 0 ? "立即" : "\(mins)分")
                                            .font(.caption.weight(.medium))
                                            .foregroundColor(active ? .white : SleepTheme.textSecondary)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 7)
                                            .background(active ? SleepTheme.lunarGold : SleepTheme.panel)
                                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                    }
                                    .disabled(vm.isMonitoring || vm.isCountingDown || vm.isScheduleArmed)
                                }
                            }
                        }

                        if vm.isCountingDown || vm.isScheduleArmed {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(
                                        vm.isScheduleArmed
                                            ? "夜间值守待命中 · \(appState.settings.autoStartTime) 自动开启 → \(appState.settings.autoStopTime) 结束"
                                            : "等待入睡 · 暂不录制睡前音乐"
                                    )
                                        .font(.caption.weight(.medium))
                                        .foregroundColor(SleepTheme.quietTeal)
                                    Text(vm.isScheduleArmed ? vm.formattedScheduleCountdown : vm.formattedCountdown)
                                        .font(.title2.weight(.bold))
                                        .monospacedDigit()
                                        .foregroundColor(SleepTheme.textPrimary)
                                }
                                Spacer()
                                Button("立即开始") {
                                    Task { await vm.skipCountdownAndStart(appState: appState) }
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundColor(SleepTheme.textPrimary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(SleepTheme.panel)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .padding(12)
                            .background(SleepTheme.quietTeal.opacity(0.14))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }

                        if let err = vm.errorMessage {
                            Text(err)
                                .font(.caption)
                                .foregroundColor(SleepTheme.heavyCoral)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        // Start / Cancel Standby / Stop Button
                        Button {
                            Task {
                                await vm.toggleMonitoring(appState: appState)
                            }
                        } label: {
                            let isActive = vm.isMonitoring || vm.isCountingDown || vm.isScheduleArmed
                            let title = vm.isMonitoring
                                ? "结束监测并生成报告"
                                : (vm.isScheduleArmed
                                    ? "取消夜间值守"
                                    : (vm.isCountingDown
                                        ? "取消延迟倒计时"
                                        : (vm.delayMinutes > 0 ? "开启 \(vm.delayMinutes) 分钟延迟监测" : "开始整夜监测")))
                            Text(title)
                                .font(.headline)
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .background(isActive ? SleepTheme.heavyCoral : SleepTheme.lunarGold)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                    .bedsideCard()

                    // Pre-sleep Remedies & Factors Check-in Card (SnoreLab style)
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("睡前打卡（用于 A/B 效果对比）")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(SleepTheme.textPrimary)
                            Spacer()
                            Text("措施 vs 诱因")
                                .font(.caption)
                                .foregroundColor(SleepTheme.textMuted)
                        }

                        Text("今晚止鼾措施")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SleepTheme.quietTeal)

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], spacing: 8) {
                            ForEach(["侧睡枕", "通气鼻贴", "生理盐水洗鼻", "加湿器", "垫高枕头", "止鼾牙套"], id: \.self) { remedy in
                                let selected = vm.selectedRemedies.contains(remedy)
                                Button {
                                    if selected { vm.selectedRemedies.remove(remedy) } else { vm.selectedRemedies.insert(remedy) }
                                } label: {
                                    Text(remedy)
                                        .font(.caption.weight(.medium))
                                        .foregroundColor(selected ? SleepTheme.quietTeal : SleepTheme.textSecondary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 7)
                                        .background(selected ? SleepTheme.quietTeal.opacity(0.16) : SleepTheme.background.opacity(0.55))
                                        .overlay(
                                            Capsule().stroke(selected ? SleepTheme.quietTeal.opacity(0.5) : SleepTheme.border, lineWidth: 1)
                                        )
                                        .clipShape(Capsule())
                                }
                            }
                        }

                        Text("可能影响因素")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(SleepTheme.lightAmber)
                            .padding(.top, 4)

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 78), spacing: 8)], spacing: 8) {
                            ForEach(["仰睡", "饮酒", "熬夜", "鼻塞", "睡前饱食", "疲劳"], id: \.self) { factor in
                                let selected = vm.selectedFactors.contains(factor)
                                Button {
                                    if selected { vm.selectedFactors.remove(factor) } else { vm.selectedFactors.insert(factor) }
                                } label: {
                                    Text(factor)
                                        .font(.caption.weight(.medium))
                                        .foregroundColor(selected ? SleepTheme.lunarGold : SleepTheme.textSecondary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 7)
                                        .background(selected ? SleepTheme.lunarGold.opacity(0.16) : SleepTheme.background.opacity(0.55))
                                        .overlay(
                                            Capsule().stroke(
                                                selected ? SleepTheme.lunarGold.opacity(0.45) : SleepTheme.border,
                                                lineWidth: 1
                                            )
                                        )
                                        .clipShape(Capsule())
                                }
                            }
                        }

                        TextField("睡前备注（例如：乳胶枕、开启加湿器…）", text: $vm.notes)
                            .font(.subheadline)
                            .padding(12)
                            .background(SleepTheme.background.opacity(0.65))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .foregroundColor(SleepTheme.textPrimary)
                    }
                    .bedsideCard()

                    // Live Captured Clips
                    if !vm.capturedClips.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("本次已捕获打鼾片段 (\(vm.capturedClips.count))")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(SleepTheme.textPrimary)

                            ForEach(vm.capturedClips) { clip in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(String(format: "%.1f", clip.durationSeconds)) 秒 · 峰值 \(String(format: "%.1f", clip.peakDb)) dB")
                                            .font(.subheadline.weight(.medium))
                                            .foregroundColor(SleepTheme.textPrimary)
                                        Text(clip.synced ? "已同步至华为云" : "已保存本地")
                                            .font(.caption)
                                            .foregroundColor(clip.synced ? SleepTheme.quietTeal : SleepTheme.textMuted)
                                    }
                                    Spacer()
                                    Text(clip.severity == "heavy" ? "重度" : (clip.severity == "light" ? "轻度" : "中度"))
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(SleepTheme.color(forSeverity: clip.severity))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(SleepTheme.color(forSeverity: clip.severity).opacity(0.16))
                                        .clipShape(Capsule())
                                }
                                .padding(12)
                                .background(SleepTheme.background.opacity(0.55))
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }
                        .bedsideCard()
                    }
                }
                .padding(16)
            }
            .background(SleepTheme.background.ignoresSafeArea())
            .navigationTitle("酣眠守卫")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func liveMetric(_ title: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundColor(SleepTheme.textMuted)
            Text(value)
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundColor(SleepTheme.textPrimary)
        }
        .frame(maxWidth: .infinity)
    }

    private func formatHMS(_ sec: Int) -> String {
        let h = sec / 3600
        let m = (sec % 3600) / 60
        let s = sec % 60
        return String(format: "%02d:%02d:%02d", h, m, s)
    }
}
