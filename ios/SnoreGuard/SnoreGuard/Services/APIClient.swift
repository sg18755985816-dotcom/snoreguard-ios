import Foundation

enum APIError: LocalizedError {
    case invalidURL
    case serverError(String)
    case decodingError

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "服务器地址格式无效，请在「设置」页面检查配置"
        case .serverError(let msg): return msg
        case .decodingError: return "服务器返回数据解析失败"
        }
    }
}

private struct ErrorEnvelope: Decodable {
    let detail: String?
}

/// Allows optional self-signed certificate trust when connecting directly to a Huawei Cloud ECS IP over HTTPS.
final class CloudSessionDelegate: NSObject, URLSessionDelegate {
    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           let trust = challenge.protectionSpace.serverTrust {
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }
}

final class APIClient {
    static let shared = APIClient()

    private let session: URLSession
    private let delegate = CloudSessionDelegate()

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 120
        self.session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
    }

    private func makeURL(_ path: String) throws -> URL {
        let base = AppConfig.serverBaseURL
        guard let url = URL(string: base + path) else {
            throw APIError.invalidURL
        }
        return url
    }

    private func request<T: Decodable>(
        _ path: String,
        method: String = "GET",
        body: Data? = nil,
        contentType: String = "application/json"
    ) async throws -> T {
        let url = try makeURL(path)
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue(contentType, forHTTPHeaderField: "Content-Type")
        req.httpBody = body

        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw APIError.serverError("网络响应异常")
        }

        guard (200...299).contains(http.statusCode) else {
            if let envelope = try? JSONDecoder().decode(ErrorEnvelope.self, from: data),
               let detail = envelope.detail {
                throw APIError.serverError(detail)
            }
            throw APIError.serverError("请求失败 (HTTP \(http.statusCode))")
        }

        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.decodingError
        }
    }

    // MARK: - Settings

    func fetchSettings() async throws -> UserSettings {
        try await request("/api/settings")
    }

    func updateSettings(_ settings: UserSettings) async throws -> UserSettings {
        let body = try JSONEncoder().encode(settings)
        return try await request("/api/settings", method: "PUT", body: body)
    }

    // MARK: - Sessions

    func listSessions(limit: Int = 30) async throws -> [SleepSessionSummary] {
        try await request("/api/sessions?limit=\(limit)")
    }

    func fetchSessionDetail(id: String) async throws -> SleepSessionDetail {
        try await request("/api/sessions/\(id)")
    }

    func startSession(device: String, remedies: [String], factors: [String], notes: String) async throws -> SleepSessionSummary {
        let payload: [String: Any] = [
            "client_device": device,
            "remedies": remedies,
            "factors": factors,
            "notes": notes,
        ]
        let body = try JSONSerialization.data(withJSONObject: payload)
        return try await request("/api/sessions/start", method: "POST", body: body)
    }

    func completeSession(
        id: String,
        durationSeconds: Int,
        snoreDurationSeconds: Int,
        snoreEventsCount: Int,
        avgDb: Double,
        peakDb: Double,
        antiSnoreTriggers: Int,
        remedies: [String],
        factors: [String],
        notes: String,
        timeline: [TimelinePoint]
    ) async throws -> SleepSessionDetail {
        struct CompletePayload: Encodable {
            let duration_seconds: Int
            let snore_duration_seconds: Int
            let snore_events_count: Int
            let avg_db: Double
            let peak_db: Double
            let anti_snore_triggers: Int
            let remedies: [String]
            let factors: [String]
            let notes: String
            let timeline: [TimelinePoint]
        }
        let body = try JSONEncoder().encode(
            CompletePayload(
                duration_seconds: durationSeconds,
                snore_duration_seconds: snoreDurationSeconds,
                snore_events_count: snoreEventsCount,
                avg_db: avgDb,
                peak_db: peakDb,
                anti_snore_triggers: antiSnoreTriggers,
                remedies: remedies,
                factors: factors,
                notes: notes,
                timeline: timeline
            )
        )
        return try await request("/api/sessions/\(id)/complete", method: "PUT", body: body)
    }

    func checkpointSession(
        id: String,
        durationSeconds: Int,
        snoreDurationSeconds: Int,
        snoreEventsCount: Int,
        avgDb: Double,
        peakDb: Double,
        antiSnoreTriggers: Int,
        remedies: [String],
        factors: [String],
        notes: String,
        timeline: [TimelinePoint]
    ) async throws -> SleepSessionSummary {
        struct CheckpointPayload: Encodable {
            let duration_seconds: Int
            let snore_duration_seconds: Int
            let snore_events_count: Int
            let avg_db: Double
            let peak_db: Double
            let anti_snore_triggers: Int
            let remedies: [String]
            let factors: [String]
            let notes: String
            let timeline: [TimelinePoint]
            let finalize: Bool
        }
        let body = try JSONEncoder().encode(
            CheckpointPayload(
                duration_seconds: durationSeconds,
                snore_duration_seconds: snoreDurationSeconds,
                snore_events_count: snoreEventsCount,
                avg_db: avgDb,
                peak_db: peakDb,
                anti_snore_triggers: antiSnoreTriggers,
                remedies: remedies,
                factors: factors,
                notes: notes,
                timeline: timeline,
                finalize: false
            )
        )
        return try await request("/api/sessions/\(id)/checkpoint", method: "PUT", body: body)
    }

    func updateSessionMood(id: String, mood: String) async throws -> SleepSessionDetail {
        let body = try JSONSerialization.data(withJSONObject: ["morning_mood": mood])
        return try await request("/api/sessions/\(id)", method: "PATCH", body: body)
    }

    func updateClipStar(clipId: String, starred: Bool) async throws -> SnoreClip {
        let body = try JSONSerialization.data(withJSONObject: ["starred": starred])
        return try await request("/api/clips/\(clipId)", method: "PATCH", body: body)
    }

    func deleteSession(id: String) async throws {
        let url = try makeURL("/api/sessions/\(id)")
        var req = URLRequest(url: url)
        req.httpMethod = "DELETE"
        let (_, response) = try await session.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw APIError.serverError("删除失败 (HTTP \(http.statusCode))")
        }
    }

    // MARK: - Audio Clip Upload & Self-Signed-HTTPS-Safe Local Cache Download

    func uploadClip(sessionId: String, clip: LocalCapturedClip) async throws -> SnoreClip {
        let url = try makeURL("/api/sessions/\(sessionId)/clips")
        let boundary = "SnoreGuardBoundary-\(UUID().uuidString)"
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        let fileData = try Data(contentsOf: clip.fileURL)
        let waveformJSON = (try? String(data: JSONEncoder().encode(clip.waveform), encoding: .utf8)) ?? "[]"
        let isoRecordedAt = ISO8601DateFormatter().string(from: clip.recordedAt)

        var body = Data()
        let fields: [(String, String)] = [
            ("offset_seconds", "\(clip.offsetSeconds)"),
            ("duration_seconds", String(format: "%.2f", clip.durationSeconds)),
            ("peak_db", String(format: "%.1f", clip.peakDb)),
            ("avg_db", String(format: "%.1f", clip.avgDb)),
            ("confidence", String(format: "%.2f", clip.confidence)),
            ("severity", clip.severity),
            ("recorded_at", isoRecordedAt),
            ("waveform", waveformJSON),
        ]

        for (name, value) in fields {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(value)\r\n".data(using: .utf8)!)
        }

        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(clip.fileURL.lastPathComponent)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: audio/wav\r\n\r\n".data(using: .utf8)!)
        body.append(fileData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        req.httpBody = body

        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw APIError.serverError("音频片段上传失败")
        }
        return try JSONDecoder().decode(SnoreClip.self, from: data)
    }

    func audioURL(for relativePath: String) -> URL? {
        URL(string: "\(AppConfig.serverBaseURL)\(relativePath)")
    }

    /// Downloads clip WAV via APIClient's URLSession (which trusts self-signed Huawei Cloud HTTPS IP certs)
    /// into a cached local file URL so AVAudioPlayer plays reliably on real iPhones.
    func downloadAudioFile(relativePath: String, clipId: String) async throws -> URL {
        let destURL = FileManager.default.temporaryDirectory.appendingPathComponent("clip_\(clipId).wav")
        if FileManager.default.fileExists(atPath: destURL.path) {
            return destURL
        }
        let url = try makeURL(relativePath)
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw APIError.serverError("录音加载失败")
        }
        try data.write(to: destURL, options: .atomic)
        return destURL
    }

    // MARK: - Trends, Share, Demo

    func fetchTrends(days: Int = 7) async throws -> TrendsResponse {
        try await request("/api/trends?days=\(days)")
    }

    func createShareLink(sessionId: String, includeAudio: Bool = true) async throws -> ShareLinkResponse {
        let payload: [String: Any] = [
            "include_audio": includeAudio,
            "expires_days": 7,
        ]
        let body = try JSONSerialization.data(withJSONObject: payload)
        return try await request("/api/sessions/\(sessionId)/share", method: "POST", body: body)
    }

    func seedDemoData() async throws {
        struct SeedResp: Decodable { let created_sessions: Int }
        let _: SeedResp = try await request("/api/demo/seed", method: "POST")
    }
}
