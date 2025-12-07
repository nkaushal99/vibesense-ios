import Foundation
import HealthKit

@MainActor
final class VibeSenseViewModel: ObservableObject {
    @Published var bpm: Double = 82
    @Published var mood: String = ""
    @Published var userId: String = "default"
    @Published var suggestion: VibeSenseSuggestion?
    @Published var statusMessage: String = ""
    @Published var isSending: Bool = false
    @Published var isHealthKitStreaming: Bool = false

    private let client = VibeSenseClient()
    private let healthManager = HealthKitManager()
    private var lastAutoSend: Date?
    private weak var spotifyController: SpotifyController?

    init() {
        healthManager.onHeartRate = { [weak self] bpm, _ in
            guard let self else { return }
            Task { await self.handleHeartRateSample(bpm) }
        }
        healthManager.onError = { [weak self] error in
            guard let self else { return }
            Task { @MainActor in self.statusMessage = "HealthKit error: \(error.localizedDescription)" }
        }
    }

    func attachSpotifyController(_ controller: SpotifyController?) {
        spotifyController = controller
    }

    func updateUserIdFromSpotify(_ id: String?) {
        if let id, !id.isEmpty {
            userId = id
        }
    }

    func startHealthKit() async {
        do {
            try await healthManager.startHeartRateStreaming()
            isHealthKitStreaming = true
            statusMessage = "HealthKit streaming started"
        } catch {
            isHealthKitStreaming = false
            statusMessage = "HealthKit auth failed: \(error.localizedDescription)"
        }
    }

    func sendHeart(bpmOverride: Double? = nil, showSpinner: Bool = true) async {
        if showSpinner { isSending = true }
        defer { if showSpinner { isSending = false } }

        do {
            let effectiveBpm = bpmOverride ?? bpm
            let payload = VibeSenseIngestPayload(
                bpm: effectiveBpm,
                mood: mood.trimmingCharacters(in: .whitespaces).isEmpty ? nil : mood,
                user_id: userId.trimmingCharacters(in: .whitespaces).isEmpty ? nil : userId
            )
            let response = try await client.sendHeartSample(payload)
            suggestion = response.suggestion
            statusMessage = "Sent bpm \(Int(effectiveBpm))"
            if let query = response.suggestion?.search_query, !query.isEmpty {
                await spotifyController?.searchAndPlaySuggestedPlaylist(query: query)
            }
        } catch {
            statusMessage = "Ingest failed: \(error.localizedDescription)"
        }
    }

    private func handleHeartRateSample(_ bpm: Double) async {
        self.bpm = bpm

        let now = Date()
        if let last = lastAutoSend, now.timeIntervalSince(last) < 5 {
            return
        }
        lastAutoSend = now
        await sendHeart(bpmOverride: bpm, showSpinner: false)
    }
}
