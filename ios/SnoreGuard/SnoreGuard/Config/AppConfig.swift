import Foundation

enum AppConfig {
    /// Default Huawei Cloud backend URL (live ECS deployment). Editable anytime inside Settings.
    static let defaultServerURL = "https://124.70.89.149"
    private static let serverURLKey = "snoreguard_server_url"

    static var serverBaseURL: String {
        get {
            let stored = UserDefaults.standard.string(forKey: serverURLKey)?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let stored, !stored.isEmpty {
                return stored.hasSuffix("/") ? String(stored.dropLast()) : stored
            }
            return defaultServerURL
        }
        set {
            let clean = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            let normalized = clean.hasSuffix("/") ? String(clean.dropLast()) : clean
            UserDefaults.standard.set(normalized, forKey: serverURLKey)
        }
    }
}
