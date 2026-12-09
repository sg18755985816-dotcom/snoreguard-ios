import SwiftUI

enum SleepTheme {
    // Authentic Apple iOS 18 Dark Mode (Apple Health / Clock HIG)
    static let background = Color.black                                         // #000000 systemBackground
    static let surface = Color(red: 0.110, green: 0.110, blue: 0.118)           // #1C1C1E secondarySystemGroupedBackground
    static let panel = Color(red: 0.173, green: 0.173, blue: 0.180)             // #2C2C2E tertiarySystemGroupedBackground
    static let border = Color(red: 0.329, green: 0.329, blue: 0.345).opacity(0.55) // iOS separator

    static let textPrimary = Color.white
    static let textSecondary = Color(red: 0.922, green: 0.922, blue: 0.961).opacity(0.62)
    static let textMuted = Color(red: 0.922, green: 0.922, blue: 0.961).opacity(0.38)

    static let lunarGold = Color(red: 0.039, green: 0.518, blue: 1.000)         // #0A84FF iOS systemBlue
    static let goldInk = Color.white

    static let quietTeal = Color(red: 0.188, green: 0.820, blue: 0.345)         // #30D158 iOS systemGreen
    static let lightAmber = Color(red: 0.392, green: 0.824, blue: 1.000)        // #64D2FF iOS systemCyan
    static let heavyCoral = Color(red: 1.000, green: 0.271, blue: 0.227)        // #FF453A iOS systemRed

    static func color(for state: AcousticState) -> Color {
        switch state {
        case .quiet: return quietTeal
        case .lightSnore: return lightAmber
        case .heavySnore: return heavyCoral
        }
    }

    static func color(forSeverity severity: String) -> Color {
        switch severity {
        case "heavy": return heavyCoral
        case "light": return lightAmber
        default: return Color(red: 1.000, green: 0.624, blue: 0.039) // #FF9F0A iOS systemOrange
        }
    }
}

struct BedsideCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .background(SleepTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(0.06), lineWidth: 0.5)
            )
    }
}

extension View {
    func bedsideCard() -> some View {
        modifier(BedsideCardModifier())
    }
}

enum DateFormatters {
    static func shortDateTime(from iso: String) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var date = formatter.date(from: iso)
        if date == nil {
            formatter.formatOptions = [.withInternetDateTime]
            date = formatter.date(from: iso)
        }
        guard let d = date else { return iso }
        let out = DateFormatter()
        out.locale = Locale(identifier: "zh_CN")
        out.dateFormat = "MM-dd HH:mm"
        return out.string(from: d)
    }

    static func durationString(seconds: Int) -> String {
        let s = max(0, seconds)
        let h = s / 3600
        let m = (s % 3600) / 60
        let r = s % 60
        if h > 0 { return "\(h)h \(m)m" }
        if m > 0 { return "\(m)m \(r)s" }
        return "\(r)s"
    }

    /// Converts strict "HH:mm" (24-hour) to today's Date for SwiftUI DatePicker.
    static func date(fromHHMM hhmm: String, fallbackHour: Int = 1, fallbackMinute: Int = 0) -> Date {
        let parts = hhmm.split(separator: ":").compactMap { Int($0) }
        let h = parts.count == 2 ? min(max(parts[0], 0), 23) : fallbackHour
        let m = parts.count == 2 ? min(max(parts[1], 0), 59) : fallbackMinute
        return Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: Date()) ?? Date()
    }

    /// Formats a DatePicker Date back to strict 24-hour "HH:mm" regardless of 12h/24h iPhone settings.
    static func hhmm(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}
