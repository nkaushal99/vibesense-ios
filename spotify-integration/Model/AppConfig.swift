import Foundation

enum AppConfig {
    private static let backendURLKey = "vibesense.backend.url"
    private static let defaultBackendURLString = "http://10.2.2.98:8765"

    // Backend API (Vibe Sense) base URL pulled from persisted settings, with a baked-in default.
    static var backendBaseURL: URL {
        if let stored = UserDefaults.standard.string(forKey: backendURLKey),
           let url = URL(string: stored) {
            return url
        }
        return URL(string: defaultBackendURLString)!
    }

    /// Persists a new backend base URL. Returns false if the string is invalid.
    @discardableResult
    static func setBackendBaseURL(_ string: String) -> Bool {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme,
              ["http", "https"].contains(scheme.lowercased()) else {
            return false
        }
        UserDefaults.standard.set(trimmed, forKey: backendURLKey)
        return true
    }
}
