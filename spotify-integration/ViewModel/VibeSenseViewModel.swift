import Foundation

@MainActor
final class VibeSenseViewModel: ObservableObject {
    @Published var bpm: Double = 82
    @Published var mood: String = ""
    @Published var userId: String = "default"
    @Published var suggestion: VibeSenseSuggestion?
    @Published var statusMessage: String = ""
    @Published var isSending: Bool = false

    private let client = VibeSenseClient()

    func sendHeart() async {
        isSending = true
        defer { isSending = false }

        do {
            let payload = VibeSenseIngestPayload(
                bpm: bpm,
                mood: mood.trimmingCharacters(in: .whitespaces).isEmpty ? nil : mood,
                user_id: userId.trimmingCharacters(in: .whitespaces).isEmpty ? nil : userId
            )
            let response = try await client.sendHeartSample(payload)
            suggestion = response.suggestion
            statusMessage = "Sent bpm \(Int(bpm))"
        } catch {
            statusMessage = "Ingest failed: \(error.localizedDescription)"
        }
    }
}
