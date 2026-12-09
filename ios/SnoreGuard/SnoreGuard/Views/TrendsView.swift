import Charts
import SwiftUI

struct TrendsView: View {
    @EnvironmentObject var appState: AppState
    @State private var selectedDays = 7

    var body: some View {
        NavigationStack {
            ScrollView {
                if let trends = appState.trends {
                    VStack(spacing: 16) {
                        Picker("统计周期", selection: $selectedDays) {
                            Text("近 7 天").tag(7)
                            Text("近 30 天").tag(30)
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: selectedDays) { newVal in
                            Task { await appState.refreshTrends(days: newVal) }
                        }

                        HStack(spacing: 12) {
                            metricCard("均睡眠质量", String(format: "%.1f", trends.avgSleepQuality), "累计 \(trends.totalSessions) 晚", SleepTheme.quietTeal)
                            metricCard("均打鼾占比", String(format: "%.1f%%", trends.avgSnorePercentage), "最高 \(String(format: "%.1f", trends.peakDbMax)) dB", SleepTheme.lunarGold)
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            Text("近 \(selectedDays) 天睡眠质量与鼾声指数")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(SleepTheme.textPrimary)

                            Chart {
                                ForEach(trends.daily) { day in
                                    if day.sessionsCount > 0 {
                                        BarMark(
                                            x: .value("日期", String(day.date.suffix(5))),
                                            y: .value("鼾声指数", day.snoreScore)
                                        )
                                        .foregroundStyle(day.snoreScore >= 50 ? SleepTheme.heavyCoral.opacity(0.7) : SleepTheme.lightAmber.opacity(0.65))
                                        .cornerRadius(4)

                                        LineMark(
                                            x: .value("日期", String(day.date.suffix(5))),
                                            y: .value("睡眠质量", day.sleepQualityScore)
                                        )
                                        .foregroundStyle(SleepTheme.quietTeal)
                                        .lineStyle(StrokeStyle(lineWidth: 2.5))

                                        PointMark(
                                            x: .value("日期", String(day.date.suffix(5))),
                                            y: .value("睡眠质量", day.sleepQualityScore)
                                        )
                                        .foregroundStyle(SleepTheme.quietTeal)
                                    }
                                }
                            }
                            .chartYScale(domain: 0...100)
                            .frame(height: 190)
                        }
                        .bedsideCard()

                        if !trends.remedyImpacts.isEmpty {
                            impactCard(title: "止鼾措施 A/B 效果榜（负分越有效）", items: trends.remedyImpacts)
                        }

                        if !trends.factorImpacts.isEmpty {
                            impactCard(title: "生活诱因影响榜（正分越加重）", items: trends.factorImpacts)
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            Text("个性化睡眠洞察")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(SleepTheme.textPrimary)

                            ForEach(trends.insights, id: \.self) { text in
                                HStack(alignment: .top, spacing: 10) {
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(SleepTheme.quietTeal)
                                        .frame(width: 3)
                                    Text(text)
                                        .font(.subheadline)
                                        .foregroundColor(SleepTheme.textPrimary)
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(SleepTheme.background.opacity(0.55))
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }
                        .bedsideCard()
                    }
                    .padding(16)
                } else {
                    ProgressView("加载趋势分析中…")
                        .tint(SleepTheme.lunarGold)
                        .padding(.top, 60)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(SleepTheme.background.ignoresSafeArea())
            .navigationTitle("睡眠趋势")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                await appState.refreshTrends(days: selectedDays)
            }
        }
    }

    private func impactCard(title: String, items: [ImpactComparisonItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(SleepTheme.textPrimary)
            ForEach(items) { item in
                let improved = item.deltaVsBaseline <= 0
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("\(item.name)（\(item.nightsUsed)晚）")
                            .font(.caption.weight(.medium))
                            .foregroundColor(SleepTheme.textPrimary)
                        Spacer()
                        Text("\(item.deltaVsBaseline > 0 ? "+" : "")\(String(format: "%.1f", item.deltaVsBaseline)) 分")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundColor(improved ? SleepTheme.quietTeal : SleepTheme.heavyCoral)
                    }
                    GeometryReader { geo in
                        let frac = min(1.0, max(0.12, abs(item.deltaVsBaseline) / 26.0))
                        ZStack(alignment: .leading) {
                            Capsule().fill(SleepTheme.border)
                            Capsule()
                                .fill(improved ? SleepTheme.quietTeal : SleepTheme.heavyCoral)
                                .frame(width: geo.size.width * CGFloat(frac))
                        }
                    }
                    .frame(height: 6)
                }
            }
        }
        .bedsideCard()
    }

    private func metricCard(_ title: String, _ value: String, _ sub: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundColor(SleepTheme.textSecondary)
            Text(value).font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit().foregroundColor(color)
            Text(sub).font(.caption2).foregroundColor(SleepTheme.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .bedsideCard()
    }
}
