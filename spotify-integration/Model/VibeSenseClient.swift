import Foundation

struct VibeSenseIngestPayload: Codable {
    let bpm: Double
    let mood: String?
    let user_id: String?
    let hrv_ms: Double?
    let workout_type: String?
    let resting_hr: Double?
    let time_of_day: String?
}

struct VibeSenseSuggestion: Decodable {
    let user_id: String?
    let mood: String?
    let intensity: Double?
    let suggested_action: String?
    let search_query: String?
    let reason: String?
    let generated_at: Double?
    let heart: VibeSenseState?
}

struct VibeSenseState: Decodable {
    let user_id: String?
    let bpm: Double?
    let zone: String?
    let mood: String?
    let timestamp: Double?
    let playlist_hint: String?
    let hrv_ms: Double?
    let workout_type: String?
    let resting_hr: Double?
    let time_of_day: String?
}

struct VibeSenseResponse: Decodable {
    let status: String?
    let state: VibeSenseState?
    let suggestion: VibeSenseSuggestion?
    let stateChanged: Bool?

    private enum CodingKeys: String, CodingKey {
        case status
        case state
        case suggestion
        case stateChanged = "state_changed"
    }
}

enum VibeSenseClientError: LocalizedError {
    case invalidStatus(Int)

    var errorDescription: String? {
        switch self {
        case .invalidStatus(let status):
            return "Backend responded with status \(status)"
        }
    }
}

final class VibeSenseClient {
    func sendHeartSample(_ payload: VibeSenseIngestPayload) async throws -> VibeSenseResponse {
        let url = AppConfig.backendBaseURL.appendingPathComponent("ingest")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let bodyData = try JSONEncoder().encode(payload)
        if let bodyString = String(data: bodyData, encoding: .utf8) {
            print("Sending /ingest payload: \(bodyString)")
        }
        request.httpBody = bodyData

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let status = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw VibeSenseClientError.invalidStatus(status)
        }

        return try JSONDecoder().decode(VibeSenseResponse.self, from: data)
    }
}
