import AVFoundation
import Foundation
import UIKit
import UserNotifications

@MainActor
final class MonitorViewModel: ObservableObject {
    @Published var isMonitoring = false
    @Published var isCountingDown = false
    @Published var isScheduleArmed = false
    @Published var delayMinutes = 0
    @Published var countdownRemainingSeconds = 0
    @Published var scheduleCountdownSeconds = 0
    @Published var isDimMode = false
    @Published var currentDb: Double = 30.0
    @Published var acousticState: AcousticState = .quiet
    @Published var spectrumBands: [Double] = Array(repeating: 0.06, count: 24)
    @Published var elapsedSeconds = 0
    @Published var totalSnoreSeconds = 0
    @Published var snoreEventsCount = 0
    @Published var antiSnoreTriggers = 0
    @Published var capturedClips: [LocalCapturedClip] = []
    @Published var selectedRemedies: Set<String> = ["侧睡枕"]
    @Published var selectedFactors: Set<String> = []
    @Published var notes = ""
    @Published var errorMessage: String?

    let delayOptions = [0, 15, 30, 45, 60]

    private let audioService = AudioMonitorService()
    private var activeSessionId: String?
    private var countdownTask: Task<Void, Never>?
    private var scheduleTask: Task<Void, Never>?
    private var checkpointTask: Task<Void, Never>?
    private var scheduledStartDate: Date?
    private var scheduledStopDate: Date?
    private var lastAutoStartKey = ""
    private var lastAutoStopKey = ""

    init() {
        audioService.onFrame = { [weak self] frame in
            guard let self else { return }
            self.currentDb = frame.db
            self.acousticState = frame.state
            self.spectrumBands = frame.bands
            self.elapsedSeconds = frame.elapsedSeconds
            self.totalSnoreSeconds = frame.totalSnoreSeconds
            self.snoreEventsCount = frame.snoreEventsCount
            self.antiSnoreTriggers = frame.antiSnoreTriggers
        }
    }

    var formattedCountdown: String {
        let s = max(0, countdownRemainingSeconds)
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    var formattedScheduleCountdown: String {
        let s = max(0, scheduleCountdownSeconds)
        return String(format: "%02d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }

    func startScheduleEngine(appState: AppState) {
        scheduleTask?.cancel()
        scheduleBedtimeReminderNotification(settings: appState.settings)

        scheduleTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                await self?.tickAutoSchedule(appState: appState)
            }
        }
    }

    func handleIncomingURL(_ url: URL, appState: AppState) async {
        guard url.scheme?.lowercased() == "snoreguard" else { return }
        if url.host?.lowercased() == "autostart" || url.path.lowercased().contains("autostart") {
            guard !isMonitoring else { return }
            let s = appState.settings
            if s.autoScheduleEnabled && !Self.isInsideWindow(now: Date(), startHHMM: s.autoStartTime, stopHHMM: s.autoStopTime) {
                if !isScheduleArmed {
                    await armScheduledStandby(appState: appState)
                }
            } else {
                await startMonitoring(appState: appState, triggeredBySchedule: true)
            }
        }
    }

    func scheduleBedtimeReminderNotification(settings: UserSettings) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["snoreguard.daily.autostart"])
        guard settings.autoScheduleEnabled else { return }

        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let comps = Self.parseHHMM(settings.autoStartTime)
            var totalMin = comps.hour * 60 + comps.minute - 10
            if totalMin < 0 { totalMin += 1440 }
            var triggerDate = DateComponents()
            triggerDate.hour = totalMin / 60
            triggerDate.minute = totalMin % 60

            let content = UNMutableNotificationContent()
            content.title = "酣眠守卫 · 即将自动开始监测"
            content.body = "已设定 \(settings.autoStartTime) 自动开启 → \(settings.autoStopTime) 自动结束，轻点即可开启夜间值守。"
            content.sound = .default

            let trigger = UNCalendarNotificationTrigger(dateMatching: triggerDate, repeats: true)
            let req = UNNotificationRequest(identifier: "snoreguard.daily.autostart", content: content, trigger: trigger)
            center.add(req)
        }
    }

    func toggleMonitoring(appState: AppState) async {
        if isScheduleArmed {
            cancelScheduledStandby(appState: appState)
            return
        }
        if isCountingDown {
            cancelCountdown(appState: appState)
            return
        }
        if !isMonitoring {
            if delayMinutes > 0 {
                await startDelayedCountdown(appState: appState)
            } else {
                await startMonitoring(appState: appState)
            }
        } else {
            await stopMonitoring(appState: appState)
        }
    }

    func armScheduledStandby(appState: AppState) async {
        if isMonitoring {
            appState.showToast("监测已在进行中，将于 \(appState.settings.autoStopTime) 自动结束")
            return
        }
        if isScheduleArmed {
            cancelScheduledStandby(appState: appState)
            return
        }
        if isCountingDown {
            cancelCountdown(appState: appState)
        }

        let settings = appState.settings
        let now = Date()
        if Self.isInsideWindow(now: now, startHHMM: settings.autoStartTime, stopHHMM: settings.autoStopTime) {
            appState.showToast("当前已在 \(settings.autoStartTime)–\(settings.autoStopTime) 时段内，立即开始监测")
            await startMonitoring(appState: appState, triggeredBySchedule: true)
            return
        }

        let granted = await requestMicrophonePermission()
        guard granted else {
            errorMessage = "请在系统「设置 → 隐私 → 麦克风」中允许酣眠守卫访问麦克风。"
            return
        }
        errorMessage = nil

        do {
            // Keep silent background audio session alive across lock screen until 01:00
            try audioService.armStandby(with: settings)
        } catch {
            errorMessage = "夜间值守准备失败：\(error.localizedDescription)"
            return
        }

        let targetStart = Self.nextOccurrence(from: now, hhmm: settings.autoStartTime)
        scheduledStartDate = targetStart
        scheduleCountdownSeconds = max(0, Int(targetStart.timeIntervalSince(now).rounded(.up)))
        isScheduleArmed = true
        appState.showToast("夜间值守已开启：\(settings.autoStartTime) 自动开始，\(settings.autoStopTime) 自动结束（可安心锁屏）")
    }

    func cancelScheduledStandby(appState: AppState) {
        isScheduleArmed = false
        scheduledStartDate = nil
        scheduleCountdownSeconds = 0
        audioService.cancelStandby()
        UIApplication.shared.isIdleTimerDisabled = false
        appState.showToast("已取消夜间自动值守")
    }

    func resyncScheduleTimes(appState: AppState) {
        let now = Date()
        let settings = appState.settings
        if isScheduleArmed {
            if settings.autoScheduleEnabled {
                let nextStart = Self.nextOccurrence(from: now, hhmm: settings.autoStartTime)
                scheduledStartDate = nextStart
                scheduleCountdownSeconds = max(0, Int(nextStart.timeIntervalSince(now).rounded(.up)))
            } else {
                cancelScheduledStandby(appState: appState)
            }
        }
        if isMonitoring {
            scheduledStopDate = settings.autoScheduleEnabled
                ? Self.nextOccurrence(from: now, hhmm: settings.autoStopTime)
                : nil
        }
        scheduleBedtimeReminderNotification(settings: settings)
    }

    func skipCountdownAndStart(appState: AppState) async {
        guard isCountingDown || isScheduleArmed else { return }
        countdownTask?.cancel()
        countdownTask = nil
        isCountingDown = false
        isScheduleArmed = false
        scheduledStartDate = nil
        countdownRemainingSeconds = 0
        scheduleCountdownSeconds = 0
        await startMonitoring(appState: appState)
    }

    func cancelCountdown(appState: AppState) {
        countdownTask?.cancel()
        countdownTask = nil
        isCountingDown = false
        countdownRemainingSeconds = 0
        audioService.cancelStandby()
        UIApplication.shared.isIdleTimerDisabled = false
        appState.showToast("已取消延迟监测倒计时")
    }

    private func tickAutoSchedule(appState: AppState) async {
        let now = Date()
        let settings = appState.settings
        let hhmm = Self.currentHHMM(now)
        let dateKey = Self.dateKey(now)

        // 1. Armed background night standby waiting for scheduled start (e.g., 01:00)
        if isScheduleArmed, let targetStart = scheduledStartDate {
            let rem = Int(targetStart.timeIntervalSince(now).rounded(.up))
            scheduleCountdownSeconds = max(0, rem)
            if rem <= 0 {
                isScheduleArmed = false
                scheduledStartDate = nil
                lastAutoStartKey = "\(dateKey)@\(settings.autoStartTime)"
                await startMonitoring(appState: appState, triggeredBySchedule: true)
                return
            }
        }

        // 2. Foreground auto-start right at scheduled start minute
        if settings.autoScheduleEnabled,
           !isMonitoring,
           !isCountingDown,
           !isScheduleArmed,
           hhmm == settings.autoStartTime {
            let startKey = "\(dateKey)@\(settings.autoStartTime)"
            if lastAutoStartKey != startKey {
                lastAutoStartKey = startKey
                await startMonitoring(appState: appState, triggeredBySchedule: true)
                return
            }
        }

        // 3. Automatic stop & cloud sync right at scheduled stop time (e.g., 07:00)
        if isMonitoring, settings.autoScheduleEnabled, let stopDate = scheduledStopDate {
            if now >= stopDate {
                let stopKey = "\(dateKey)@\(settings.autoStopTime)"
                if lastAutoStopKey != stopKey {
                    lastAutoStopKey = stopKey
                    scheduledStopDate = nil
                    await stopMonitoring(appState: appState, triggeredBySchedule: true)
                }
            }
        }
    }

    private func requestMicrophonePermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    private func startDelayedCountdown(appState: AppState) async {
        let granted = await requestMicrophonePermission()
        guard granted else {
            errorMessage = "请在系统「设置 → 隐私 → 麦克风」中允许酣眠守卫访问麦克风。"
            return
        }
        errorMessage = nil

        do {
            // Arm background standby so countdown continues even after locking iPhone screen
            try audioService.armStandby(with: appState.settings)
        } catch {
            errorMessage = "后台待机准备失败：\(error.localizedDescription)"
            return
        }

        isCountingDown = true
        countdownRemainingSeconds = delayMinutes * 60
        appState.showToast("已开启 \(delayMinutes) 分钟延迟监测，锁屏听助眠音乐也不会干扰")

        countdownTask?.cancel()
        countdownTask = Task { [weak self] in
            while let self, self.isCountingDown, self.countdownRemainingSeconds > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                self.countdownRemainingSeconds -= 1
            }
            if !Task.isCancelled, let self, self.isCountingDown {
                self.isCountingDown = false
                await self.startMonitoring(appState: appState)
            }
        }
    }

    private func startMonitoring(appState: AppState, triggeredBySchedule: Bool = false) async {
        let granted = await requestMicrophonePermission()
        guard granted else {
            errorMessage = "请在系统「设置 → 隐私 → 麦克风」中允许酣眠守卫访问麦克风。"
            return
        }

        errorMessage = nil
        isScheduleArmed = false
        scheduledStartDate = nil
        capturedClips = []
        elapsedSeconds = 0
        totalSnoreSeconds = 0
        snoreEventsCount = 0
        antiSnoreTriggers = 0

        do {
            let deviceName = "\(UIDevice.current.name) (iOS \(UIDevice.current.systemVersion))"
            let started = try await APIClient.shared.startSession(
                device: deviceName,
                remedies: Array(selectedRemedies),
                factors: Array(selectedFactors),
                notes: notes
            )
            activeSessionId = started.id
        } catch {
            activeSessionId = nil
        }

        audioService.onClipCaptured = { [weak self] clip in
            guard let self else { return }
            self.capturedClips.insert(clip, at: 0)
            if let sessionId = self.activeSessionId {
                Task {
                    do {
                        _ = try await APIClient.shared.uploadClip(sessionId: sessionId, clip: clip)
                        if let idx = self.capturedClips.firstIndex(where: { $0.id == clip.id }) {
                            self.capturedClips[idx].synced = true
                        }
                    } catch {
                        // Clip remains safely stored in Documents/SnoreClips
                    }
                }
            }
        }

        audioService.onAntiSnoreTrigger = { count in
            appState.showToast("已触发第 \(count) 次轻柔止鼾提醒")
        }

        audioService.onSessionRecovered = {
            appState.showToast("音频中断结束，已自动恢复鼾声监测")
        }

        do {
            try audioService.start(with: appState.settings)
            isMonitoring = true
            startPeriodicCheckpoint()
            if appState.settings.autoScheduleEnabled {
                scheduledStopDate = Self.nextOccurrence(from: Date(), hhmm: appState.settings.autoStopTime)
            } else {
                scheduledStopDate = nil
            }
            UIApplication.shared.isIdleTimerDisabled = true
            if triggeredBySchedule {
                appState.showToast("已按计划自动开始监测，将于 \(appState.settings.autoStopTime) 自动结束")
            } else if appState.settings.autoScheduleEnabled {
                appState.showToast("整夜监测已开启，将于 \(appState.settings.autoStopTime) 自动结束并出报告")
            } else {
                appState.showToast("整夜监测已开启，锁屏后仍将在后台持续守护")
            }
        } catch {
            errorMessage = "音频引擎启动失败：\(error.localizedDescription)"
        }
    }

    private func startPeriodicCheckpoint() {
        checkpointTask?.cancel()
        checkpointTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                if Task.isCancelled { return }
                guard let self, self.isMonitoring, let sessionId = self.activeSessionId else { continue }
                let snap = self.audioService.snapshotSummary()
                _ = try? await APIClient.shared.checkpointSession(
                    id: sessionId,
                    durationSeconds: snap.durationSeconds,
                    snoreDurationSeconds: snap.snoreDurationSeconds,
                    snoreEventsCount: snap.snoreEventsCount,
                    avgDb: snap.avgDb,
                    peakDb: snap.peakDb,
                    antiSnoreTriggers: snap.antiSnoreTriggers,
                    remedies: Array(self.selectedRemedies),
                    factors: Array(self.selectedFactors),
                    notes: self.notes,
                    timeline: snap.timeline
                )
            }
        }
    }

    private func stopMonitoring(appState: AppState, triggeredBySchedule: Bool = false) async {
        checkpointTask?.cancel()
        checkpointTask = nil
        let summary = audioService.stop()
        isMonitoring = false
        isDimMode = false
        scheduledStopDate = nil
        UIApplication.shared.isIdleTimerDisabled = false
        currentDb = 30.0
        acousticState = .quiet
        spectrumBands = Array(repeating: 0.06, count: 24)

        if let sessionId = activeSessionId {
            do {
                _ = try await APIClient.shared.completeSession(
                    id: sessionId,
                    durationSeconds: summary.durationSeconds,
                    snoreDurationSeconds: summary.snoreDurationSeconds,
                    snoreEventsCount: summary.snoreEventsCount,
                    avgDb: summary.avgDb,
                    peakDb: summary.peakDb,
                    antiSnoreTriggers: summary.antiSnoreTriggers,
                    remedies: Array(selectedRemedies),
                    factors: Array(selectedFactors),
                    notes: notes,
                    timeline: summary.timeline
                )
                activeSessionId = nil
                appState.showToast(
                    triggeredBySchedule
                        ? "已到 \(appState.settings.autoStopTime) 定时结束，睡眠报告已自动保存"
                        : "整夜睡眠报告已生成并保存"
                )
                await appState.refreshSessions()
            } catch {
                appState.showToast("保存报告失败：\(error.localizedDescription)")
            }
        } else {
            appState.showToast("监测完成，共捕获 \(capturedClips.count) 段打鼾音频")
        }
    }

    // MARK: - Schedule Time Utilities
    static func parseHHMM(_ str: String) -> (hour: Int, minute: Int) {
        let parts = str.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return (1, 0) }
        return (min(max(parts[0], 0), 23), min(max(parts[1], 0), 59))
    }

    static func nextOccurrence(from now: Date, hhmm: String) -> Date {
        let (h, m) = parseHHMM(hhmm)
        let cal = Calendar.current
        var target = cal.date(bySettingHour: h, minute: m, second: 0, of: now) ?? now
        if target <= now {
            target = cal.date(byAdding: .day, value: 1, to: target) ?? target.addingTimeInterval(86400)
        }
        return target
    }

    static func isInsideWindow(now: Date, startHHMM: String, stopHHMM: String) -> Bool {
        let cal = Calendar.current
        let nowMin = cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)
        let s = parseHHMM(startHHMM)
        let e = parseHHMM(stopHHMM)
        let sMin = s.hour * 60 + s.minute
        let eMin = e.hour * 60 + e.minute
        if sMin == eMin { return false }
        if sMin < eMin { return nowMin >= sMin && nowMin < eMin }
        return nowMin >= sMin || nowMin < eMin
    }

    static func currentHHMM(_ date: Date) -> String {
        let cal = Calendar.current
        return String(format: "%02d:%02d", cal.component(.hour, from: date), cal.component(.minute, from: date))
    }

    static func dateKey(_ date: Date) -> String {
        let cal = Calendar.current
        return String(
            format: "%04d-%02d-%02d",
            cal.component(.year, from: date),
            cal.component(.month, from: date),
            cal.component(.day, from: date)
        )
    }
}
