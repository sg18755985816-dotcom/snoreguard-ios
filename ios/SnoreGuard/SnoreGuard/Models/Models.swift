import Foundation

struct UserSettings: Codable, Equatable {
    var snoreDbThreshold: Double = 46.0
    var sensitivity: String = "medium"
    var minClipSeconds: Double = 2.5
    var antiSnoreEnabled: Bool = true
    var antiSnoreTriggerSeconds: Int = 10
    var antiSnoreMode: String = "both"
    var antiSnoreCooldownSeconds: Int = 60
    var bedtimeReminder: String = "23:00"
    var autoScheduleEnabled: Bool = true
    var autoStartTime: String = "01:00"
    var autoStopTime: String = "07:00"

    enum CodingKeys: String, CodingKey {
        case snoreDbThreshold = "snore_db_threshold"
        case sensitivity
        case minClipSeconds = "min_clip_seconds"
        case antiSnoreEnabled = "anti_snore_enabled"
        case antiSnoreTriggerSeconds = "anti_snore_trigger_seconds"
        case antiSnoreMode = "anti_snore_mode"
        case antiSnoreCooldownSeconds = "anti_snore_cooldown_seconds"
        case bedtimeReminder = "bedtime_reminder"
        case autoScheduleEnabled = "auto_schedule_enabled"
        case autoStartTime = "auto_start_time"
        case autoStopTime = "auto_stop_time"
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        snoreDbThreshold = try c.decodeIfPresent(Double.self, forKey: .snoreDbThreshold) ?? 46.0
        sensitivity = try c.decodeIfPresent(String.self, forKey: .sensitivity) ?? "medium"
        minClipSeconds = try c.decodeIfPresent(Double.self, forKey: .minClipSeconds) ?? 2.5
        antiSnoreEnabled = try c.decodeIfPresent(Bool.self, forKey: .antiSnoreEnabled) ?? true
        antiSnoreTriggerSeconds = try c.decodeIfPresent(Int.self, forKey: .antiSnoreTriggerSeconds) ?? 10
        antiSnoreMode = try c.decodeIfPresent(String.self, forKey: .antiSnoreMode) ?? "both"
        antiSnoreCooldownSeconds = try c.decodeIfPresent(Int.self, forKey: .antiSnoreCooldownSeconds) ?? 60
        bedtimeReminder = try c.decodeIfPresent(String.self, forKey: .bedtimeReminder) ?? "23:00"
        autoScheduleEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoScheduleEnabled) ?? true
        autoStartTime = try c.decodeIfPresent(String.self, forKey: .autoStartTime) ?? "01:00"
        autoStopTime = try c.decodeIfPresent(String.self, forKey: .autoStopTime) ?? "07:00"
    }
}

struct TimelinePoint: Codable, Identifiable {
    var id: Int { offsetSec }
    let offsetSec: Int
    let avgDb: Double
    let peakDb: Double
    let snoreRatio: Double
    let intensity: Int

    enum CodingKeys: String, CodingKey {
        case offsetSec = "offset_sec"
        case avgDb = "avg_db"
        case peakDb = "peak_db"
        case snoreRatio = "snore_ratio"
        case intensity
    }
}

struct SnoreClip: Codable, Identifiable {
    let id: String
    let sessionId: String
    let recordedAt: String
    let offsetSeconds: Int
    let durationSeconds: Double
    let peakDb: Double
    let avgDb: Double
    let confidence: Double
    let severity: String
    let eventType: String
    var starred: Bool
    let mimeType: String
    let fileSize: Int
    let audioUrl: String
    let waveform: [Double]

    enum CodingKeys: String, CodingKey {
        case id, confidence, severity, starred, waveform
        case sessionId = "session_id"
        case recordedAt = "recorded_at"
        case offsetSeconds = "offset_seconds"
        case durationSeconds = "duration_seconds"
        case peakDb = "peak_db"
        case avgDb = "avg_db"
        case eventType = "event_type"
        case mimeType = "mime_type"
        case fileSize = "file_size"
        case audioUrl = "audio_url"
    }

    var severityChinese: String {
        switch severity {
        case "heavy": return "雷鸣"
        case "light": return "轻度"
        default: return "响亮"
        }
    }

    var eventTypeChinese: String {
        switch eventType {
        case "sleep_talk": return "梦话"
        case "cough": return "咳嗽"
        default: return "鼾声"
        }
    }
}

struct SleepSessionSummary: Codable, Identifiable {
    let id: String
    let clientDevice: String
    let status: String
    let startedAt: String
    let endedAt: String?
    let durationSeconds: Int
    let snoreDurationSeconds: Int
    let snoreEventsCount: Int
    let snorePercentage: Double
    let quietSeconds: Int
    let lightSeconds: Int
    let loudSeconds: Int
    let epicSeconds: Int
    let avgDb: Double
    let peakDb: Double
    let snoreScore: Int
    let sleepQualityScore: Int
    let breathStabilityScore: Int
    let apneaPauseEvents: Int
    let antiSnoreTriggers: Int
    let remedies: [String]
    let factors: [String]
    let morningMood: String
    let notes: String
    let clipsCount: Int

    enum CodingKeys: String, CodingKey {
        case id, status, remedies, factors, notes
        case clientDevice = "client_device"
        case startedAt = "started_at"
        case endedAt = "ended_at"
        case durationSeconds = "duration_seconds"
        case snoreDurationSeconds = "snore_duration_seconds"
        case snoreEventsCount = "snore_events_count"
        case snorePercentage = "snore_percentage"
        case quietSeconds = "quiet_seconds"
        case lightSeconds = "light_seconds"
        case loudSeconds = "loud_seconds"
        case epicSeconds = "epic_seconds"
        case avgDb = "avg_db"
        case peakDb = "peak_db"
        case snoreScore = "snore_score"
        case sleepQualityScore = "sleep_quality_score"
        case breathStabilityScore = "breath_stability_score"
        case apneaPauseEvents = "apnea_pause_events"
        case antiSnoreTriggers = "anti_snore_triggers"
        case morningMood = "morning_mood"
        case clipsCount = "clips_count"
    }
}

struct SleepSessionDetail: Codable, Identifiable {
    let id: String
    let clientDevice: String
    let status: String
    let startedAt: String
    let endedAt: String?
    let durationSeconds: Int
    let snoreDurationSeconds: Int
    let snoreEventsCount: Int
    let snorePercentage: Double
    let quietSeconds: Int
    let lightSeconds: Int
    let loudSeconds: Int
    let epicSeconds: Int
    let avgDb: Double
    let peakDb: Double
    let snoreScore: Int
    let sleepQualityScore: Int
    let breathStabilityScore: Int
    let apneaPauseEvents: Int
    let antiSnoreTriggers: Int
    let remedies: [String]
    let factors: [String]
    var morningMood: String
    let notes: String
    let clipsCount: Int
    let timeline: [TimelinePoint]
    var clips: [SnoreClip]

    enum CodingKeys: String, CodingKey {
        case id, status, remedies, factors, notes, timeline, clips
        case clientDevice = "client_device"
        case startedAt = "started_at"
        case endedAt = "ended_at"
        case durationSeconds = "duration_seconds"
        case snoreDurationSeconds = "snore_duration_seconds"
        case snoreEventsCount = "snore_events_count"
        case snorePercentage = "snore_percentage"
        case quietSeconds = "quiet_seconds"
        case lightSeconds = "light_seconds"
        case loudSeconds = "loud_seconds"
        case epicSeconds = "epic_seconds"
        case avgDb = "avg_db"
        case peakDb = "peak_db"
        case snoreScore = "snore_score"
        case sleepQualityScore = "sleep_quality_score"
        case breathStabilityScore = "breath_stability_score"
        case apneaPauseEvents = "apnea_pause_events"
        case antiSnoreTriggers = "anti_snore_triggers"
        case morningMood = "morning_mood"
        case clipsCount = "clips_count"
    }
}

struct ShareLinkResponse: Codable {
    let token: String
    let shareUrl: String
    let includeAudio: Bool
    let expiresAt: String?
    let viewCount: Int
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case token
        case shareUrl = "share_url"
        case includeAudio = "include_audio"
        case expiresAt = "expires_at"
        case viewCount = "view_count"
        case createdAt = "created_at"
    }
}

struct ImpactComparisonItem: Codable, Identifiable {
    var id: String { "\(kind)-\(name)" }
    let name: String
    let kind: String
    let nightsUsed: Int
    let avgSnoreScore: Double
    let deltaVsBaseline: Double

    enum CodingKeys: String, CodingKey {
        case name, kind
        case nightsUsed = "nights_used"
        case avgSnoreScore = "avg_snore_score"
        case deltaVsBaseline = "delta_vs_baseline"
    }
}

struct TrendDayPoint: Codable, Identifiable {
    var id: String { date }
    let date: String
    let sessionsCount: Int
    let durationHours: Double
    let snoreMinutes: Double
    let snorePercentage: Double
    let snoreScore: Int
    let sleepQualityScore: Int
    let peakDb: Double

    enum CodingKeys: String, CodingKey {
        case date
        case sessionsCount = "sessions_count"
        case durationHours = "duration_hours"
        case snoreMinutes = "snore_minutes"
        case snorePercentage = "snore_percentage"
        case snoreScore = "snore_score"
        case sleepQualityScore = "sleep_quality_score"
        case peakDb = "peak_db"
    }
}

struct TrendsResponse: Codable {
    let days: Int
    let totalSessions: Int
    let avgSleepHours: Double
    let avgSnorePercentage: Double
    let avgSnoreScore: Double
    let avgSleepQuality: Double
    let peakDbMax: Double
    let totalAntiSnoreTriggers: Int
    let daily: [TrendDayPoint]
    let remedyImpacts: [ImpactComparisonItem]
    let factorImpacts: [ImpactComparisonItem]
    let insights: [String]

    enum CodingKeys: String, CodingKey {
        case days, daily, insights
        case totalSessions = "total_sessions"
        case avgSleepHours = "avg_sleep_hours"
        case avgSnorePercentage = "avg_snore_percentage"
        case avgSnoreScore = "avg_snore_score"
        case avgSleepQuality = "avg_sleep_quality"
        case peakDbMax = "peak_db_max"
        case totalAntiSnoreTriggers = "total_anti_snore_triggers"
        case remedyImpacts = "remedy_impacts"
        case factorImpacts = "factor_impacts"
    }
}

struct LocalCapturedClip: Identifiable {
    let id = UUID()
    let fileURL: URL
    let offsetSeconds: Int
    let durationSeconds: Double
    let peakDb: Double
    let avgDb: Double
    let confidence: Double
    let severity: String
    let waveform: [Double]
    let recordedAt: Date
    var synced: Bool = false
}

enum AcousticState {
    case quiet
    case lightSnore
    case heavySnore

    var label: String {
        switch self {
        case .quiet: return "环境安静"
        case .lightSnore: return "检测到轻度打鼾"
        case .heavySnore: return "响亮 / 雷鸣打鼾"
        }
    }
}
