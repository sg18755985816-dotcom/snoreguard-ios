import AVFoundation
import Charts
import SwiftUI

struct ReportsView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        NavigationStack {
            Group {
                if appState.sessions.isEmpty {
                    VStack(spacing: 16) {
                        Text("暂无历史睡眠报告")
                            .font(.headline)
                            .foregroundColor(SleepTheme.textPrimary)
                        Text("完成一次监测后将自动生成报告，也可以加载示范数据进行体验。")
                            .font(.caption)
                            .foregroundColor(SleepTheme.textSecondary)
                            .multilineTextAlignment(.center)
                        Button("加载近 7 天演示数据") {
                            Task { await appState.seedDemoData() }
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(SleepTheme.goldInk)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 12)
                        .background(SleepTheme.lunarGold)
                        .clipShape(Capsule())
                    }
                    .padding(32)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(appState.sessions) { item in
                                NavigationLink(destination: SessionDetailView(sessionId: item.id)) {
                                    SessionRowCard(session: item)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(16)
                    }
                    .refreshable {
                        await appState.refreshSessions()
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(SleepTheme.background.ignoresSafeArea())
            .navigationTitle("睡眠报告")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("演示数据") {
                        Task { await appState.seedDemoData() }
                    }
                    .font(.caption)
                    .foregroundColor(SleepTheme.lunarGold)
                }
            }
            .task {
                if appState.sessions.isEmpty {
                    await appState.refreshSessions()
                }
            }
        }
    }
}

private struct SessionRowCard: View {
    let session: SleepSessionSummary

    var body: some View {
        HStack(spacing: 14) {
            VStack(spacing: 2) {
                Text("\(session.sleepQualityScore)")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(session.sleepQualityScore >= 80 ? SleepTheme.quietTeal : (session.sleepQualityScore >= 60 ? SleepTheme.lightAmber : SleepTheme.heavyCoral))
                Text("睡眠分")
                    .font(.caption2)
                    .foregroundColor(SleepTheme.textMuted)
            }
            .frame(width: 58)

            VStack(alignment: .leading, spacing: 4) {
                Text(DateFormatters.shortDateTime(from: session.startedAt))
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(SleepTheme.textPrimary)
                Text("时长 \(DateFormatters.durationString(seconds: session.durationSeconds)) · 打鼾 \(String(format: "%.1f", session.snorePercentage))% · 峰值 \(String(format: "%.1f", session.peakDb)) dB")
                    .font(.caption)
                    .foregroundColor(SleepTheme.textSecondary)
                if !session.factors.isEmpty {
                    Text(session.factors.joined(separator: " · "))
                        .font(.caption2)
                        .foregroundColor(SleepTheme.lunarGold)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text("\(session.clipsCount) 段")
                    .font(.caption.weight(.medium))
                    .foregroundColor(SleepTheme.textSecondary)
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundColor(SleepTheme.textMuted)
            }
        }
        .bedsideCard()
    }
}

struct SessionDetailView: View {
    @EnvironmentObject var appState: AppState
    let sessionId: String

    @State private var detail: SleepSessionDetail?
    @State private var isLoading = true
    @State private var playingClipId: String?
    @State private var audioPlayer: AVAudioPlayer?
    @State private var shareURL: URL?

    var body: some View {
        ScrollView {
            if isLoading {
                ProgressView("加载报告中…")
                    .tint(SleepTheme.lunarGold)
                    .padding(.top, 60)
            } else if let s = detail {
                VStack(spacing: 16) {
                    VStack(spacing: 14) {
                        HStack(spacing: 12) {
                            scoreTile("睡眠质量评分", "\(s.sleepQualityScore)", "满分 100", s.sleepQualityScore >= 80 ? SleepTheme.quietTeal : SleepTheme.lightAmber)
                            scoreTile("鼾声指数", "\(s.snoreScore)", "打鼾占比 \(String(format: "%.1f", s.snorePercentage))%", s.snoreScore <= 30 ? SleepTheme.quietTeal : SleepTheme.heavyCoral)
                        }

                        HStack {
                            kpi("睡眠时长", DateFormatters.durationString(seconds: s.durationSeconds))
                            kpi("呼吸平稳度", "\(s.breathStabilityScore) 分")
                            kpi("峰值分贝", "\(String(format: "%.1f", s.peakDb)) dB")
                        }

                        // SnoreLab 4-tier intensity breakdown bar
                        let totalTier = max(Double(s.quietSeconds + s.lightSeconds + s.loudSeconds + s.epicSeconds), 1.0)
                        VStack(alignment: .leading, spacing: 8) {
                            GeometryReader { geo in
                                HStack(spacing: 2) {
                                    RoundedRectangle(cornerRadius: 3).fill(SleepTheme.quietTeal)
                                        .frame(width: max(0, geo.size.width * CGFloat(Double(s.quietSeconds) / totalTier) - 1))
                                    RoundedRectangle(cornerRadius: 3).fill(SleepTheme.lightAmber)
                                        .frame(width: max(0, geo.size.width * CGFloat(Double(s.lightSeconds) / totalTier) - 1))
                                    RoundedRectangle(cornerRadius: 3).fill(SleepTheme.lunarGold)
                                        .frame(width: max(0, geo.size.width * CGFloat(Double(s.loudSeconds) / totalTier) - 1))
                                    RoundedRectangle(cornerRadius: 3).fill(SleepTheme.heavyCoral)
                                        .frame(width: max(0, geo.size.width * CGFloat(Double(s.epicSeconds) / totalTier) - 1))
                                }
                            }
                            .frame(height: 9)

                            HStack {
                                Text("安静 \(DateFormatters.durationString(seconds: s.quietSeconds))").foregroundColor(SleepTheme.quietTeal)
                                Spacer()
                                Text("轻 \(DateFormatters.durationString(seconds: s.lightSeconds))").foregroundColor(SleepTheme.lightAmber)
                                Spacer()
                                Text("响 \(DateFormatters.durationString(seconds: s.loudSeconds))").foregroundColor(SleepTheme.lunarGold)
                                Spacer()
                                Text("雷 \(DateFormatters.durationString(seconds: s.epicSeconds))").foregroundColor(SleepTheme.heavyCoral)
                            }
                            .font(.caption2.monospacedDigit())
                        }
                        .padding(.top, 4)

                        if !s.notes.isEmpty {
                            Text("备注：\(s.notes)")
                                .font(.caption)
                                .foregroundColor(SleepTheme.textSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        HStack(spacing: 10) {
                            if let url = shareURL {
                                ShareLink(item: url) {
                                    Label("发送分享链接", systemImage: "square.and.arrow.up")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(SleepTheme.goldInk)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 11)
                                        .background(SleepTheme.lunarGold)
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                            } else {
                                Button {
                                    Task { await generateShare(sessionId: s.id) }
                                } label: {
                                    Label("生成报告分享链接", systemImage: "link")
                                        .font(.subheadline.weight(.medium))
                                        .foregroundColor(SleepTheme.textPrimary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 11)
                                        .background(SleepTheme.panel)
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                            }
                        }
                    }
                    .bedsideCard()

                    if !s.timeline.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("整夜鼾声强度时间轴")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(SleepTheme.textPrimary)

                            Chart(s.timeline) { pt in
                                BarMark(
                                    x: .value("时间(分)", pt.offsetSec / 60),
                                    y: .value("峰值分贝", max(pt.peakDb - 26, 2))
                                )
                                .foregroundStyle(
                                    pt.intensity == 3 ? SleepTheme.heavyCoral :
                                    (pt.intensity == 2 ? SleepTheme.lunarGold :
                                     (pt.intensity == 1 ? SleepTheme.lightAmber : SleepTheme.quietTeal.opacity(0.4)))
                                )
                                .cornerRadius(2)
                            }
                            .chartYAxis(.hidden)
                            .frame(height: 130)
                        }
                        .bedsideCard()
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("夜间声音片段 (\(s.clips.count))")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(SleepTheme.textPrimary)

                        if s.clips.isEmpty {
                            Text("本次监测未录得高分贝声音片段。")
                                .font(.caption)
                                .foregroundColor(SleepTheme.textMuted)
                        } else {
                            ForEach(s.clips) { clip in
                                HStack(spacing: 12) {
                                    Button {
                                        togglePlay(clip: clip)
                                    } label: {
                                        Image(systemName: playingClipId == clip.id ? "stop.fill" : "play.fill")
                                            .font(.system(size: 14))
                                            .foregroundColor(playingClipId == clip.id ? SleepTheme.goldInk : SleepTheme.lunarGold)
                                            .frame(width: 40, height: 40)
                                            .background(playingClipId == clip.id ? SleepTheme.lunarGold : SleepTheme.panel)
                                            .clipShape(Circle())
                                    }

                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack {
                                            Text("\(DateFormatters.shortDateTime(from: clip.recordedAt)) · \(String(format: "%.1f", clip.durationSeconds))s")
                                                .font(.caption.weight(.semibold))
                                                .foregroundColor(SleepTheme.textPrimary)
                                            Spacer()
                                            Text("\(clip.eventTypeChinese) · \(clip.severityChinese) · \(String(format: "%.1f", clip.peakDb)) dB")
                                                .font(.caption2.weight(.semibold))
                                                .foregroundColor(SleepTheme.color(forSeverity: clip.severity))
                                        }

                                        HStack(alignment: .center, spacing: 2) {
                                            ForEach(Array(clip.waveform.prefix(32).enumerated()), id: \.offset) { _, amp in
                                                RoundedRectangle(cornerRadius: 1)
                                                    .fill(playingClipId == clip.id ? SleepTheme.color(forSeverity: clip.severity) : SleepTheme.textMuted.opacity(0.45))
                                                    .frame(maxWidth: .infinity)
                                                    .frame(height: max(3, amp * 24))
                                            }
                                        }
                                        .frame(height: 24)
                                    }

                                    Button {
                                        Task {
                                            if let updated = try? await APIClient.shared.updateClipStar(clipId: clip.id, starred: !clip.starred),
                                               let idx = detail?.clips.firstIndex(where: { $0.id == clip.id }) {
                                                detail?.clips[idx].starred = updated.starred
                                            }
                                        }
                                    } label: {
                                        Image(systemName: clip.starred ? "star.fill" : "star")
                                            .foregroundColor(clip.starred ? SleepTheme.lunarGold : SleepTheme.textMuted)
                                    }
                                }
                                .padding(12)
                                .background(SleepTheme.background.opacity(0.55))
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                        }
                    }
                    .bedsideCard()
                }
                .padding(16)
            }
        }
        .background(SleepTheme.background.ignoresSafeArea())
        .navigationTitle("报告详情")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do {
                detail = try await APIClient.shared.fetchSessionDetail(id: sessionId)
            } catch {
                appState.showToast("加载详情失败：\(error.localizedDescription)")
            }
            isLoading = false
        }
        .onDisappear {
            audioPlayer?.stop()
            audioPlayer = nil
            playingClipId = nil
        }
    }

    private func togglePlay(clip: SnoreClip) {
        if playingClipId == clip.id {
            audioPlayer?.stop()
            audioPlayer = nil
            playingClipId = nil
            return
        }
        audioPlayer?.stop()
        playingClipId = clip.id
        Task {
            do {
                let localURL = try await APIClient.shared.downloadAudioFile(relativePath: clip.audioUrl, clipId: clip.id)
                try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
                try? AVAudioSession.sharedInstance().setActive(true)
                let newPlayer = try AVAudioPlayer(contentsOf: localURL)
                newPlayer.prepareToPlay()
                newPlayer.play()
                await MainActor.run {
                    self.audioPlayer = newPlayer
                    self.playingClipId = clip.id
                }
            } catch {
                await MainActor.run {
                    self.playingClipId = nil
                    appState.showToast("音频加载失败：\(error.localizedDescription)")
                }
            }
        }
    }

    private func generateShare(sessionId: String) async {
        do {
            let link = try await APIClient.shared.createShareLink(sessionId: sessionId, includeAudio: true)
            if let url = URL(string: link.shareUrl) {
                shareURL = url
                appState.showToast("分享链接已生成")
            }
        } catch {
            appState.showToast("生成分享链接失败：\(error.localizedDescription)")
        }
    }

    private func scoreTile(_ label: String, _ value: String, _ sub: String, _ accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption).foregroundColor(SleepTheme.textSecondary)
            Text(value).font(.system(size: 32, weight: .bold, design: .rounded)).monospacedDigit().foregroundColor(accent)
            Text(sub).font(.caption2).foregroundColor(SleepTheme.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(SleepTheme.background.opacity(0.55))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func kpi(_ title: String, _ val: String) -> some View {
        VStack(spacing: 3) {
            Text(title).font(.caption2).foregroundColor(SleepTheme.textMuted)
            Text(val).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundColor(SleepTheme.textPrimary)
        }
        .frame(maxWidth: .infinity)
    }
}
