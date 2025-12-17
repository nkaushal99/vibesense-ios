//
//  SpotifyView.swift
//  spotify-integration
//
//  Created by Robert Brennan on 2/25/24.
//

import SwiftUI

struct SpotifyView: View {
    @EnvironmentObject var spotifyController: SpotifyController
    @StateObject private var vibeSenseViewModel = VibeSenseViewModel()
    @State private var showingProfile = false
    @State private var backendURLText = AppConfig.backendBaseURL.absoluteString

    let trackURI = "spotify:track:38i0QcGQ9hu8PMk4QObUTj"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    spotifySection
                    vibeSenseSection
                    suggestionSection
                }
                .padding()
            }
            .navigationTitle("Spotify + Vibe Sense")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    if let _ = spotifyController.currentUserId {
                        Button {
                            showingProfile = true
                        } label: {
                            Text(userInitials)
                                .font(.headline.weight(.semibold))
                                .frame(width: 32, height: 32)
                                .background(Circle().fill(Color.accentColor.opacity(0.15)))
                        }
                        .accessibilityLabel("Spotify profile \(spotifyController.currentUserName)")
                    }
                }
            }
            .sheet(isPresented: $showingProfile) {
                profileSheet
            }
            .onAppear {
                vibeSenseViewModel.updateUserIdFromSpotify(spotifyController.currentUserId)
                vibeSenseViewModel.attachSpotifyController(spotifyController)
                backendURLText = AppConfig.backendBaseURL.absoluteString
            }
            .onReceive(spotifyController.$currentUserId) { id in
                vibeSenseViewModel.updateUserIdFromSpotify(id)
            }
        }
    }

    private var spotifySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Spotify Controls")
                .font(.headline)
            Button {
                spotifyController.connectAndPlayTrack(playURI: trackURI)
            } label: {
                Label("Connect to Spotify", systemImage: "bolt.horizontal.circle")
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground))
        .cornerRadius(12)
    }

    private var vibeSenseSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Vibe Sense Ingest")
                .font(.headline)

            HStack {
                Text("User ID")
                TextField("default", text: $vibeSenseViewModel.userId)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Backend URL")
                HStack {
                    TextField("https://example.com", text: $backendURLText)
                        .textFieldStyle(.roundedBorder)
                        .autocapitalization(.none)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                    Button("Save") {
                        let success = AppConfig.setBackendBaseURL(backendURLText)
                        vibeSenseViewModel.statusMessage = success ? "Backend URL saved" : "Invalid backend URL"
                        backendURLText = AppConfig.backendBaseURL.absoluteString
                    }
                }
                Text("Used for /ingest calls.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading) {
                HStack {
                    Text("BPM: \(Int(vibeSenseViewModel.bpm))")
                    Spacer()
                }
                Slider(value: $vibeSenseViewModel.bpm, in: 50...180, step: 1)
            }

            HStack {
                Text("Mood")
                TextField("optional", text: $vibeSenseViewModel.mood)
                    .textFieldStyle(.roundedBorder)
            }

            Button {
                Task { await vibeSenseViewModel.sendHeart() }
            } label: {
                if vibeSenseViewModel.isSending {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(.white)
                } else {
                    Label("Send to Vibe Sense", systemImage: "waveform.path.ecg")
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.roundedRectangle(radius: 10))

            Button {
                Task { await vibeSenseViewModel.startHealthKit() }
            } label: {
                Label(vibeSenseViewModel.isHealthKitStreaming ? "HealthKit Live" : "Start HealthKit", systemImage: "heart.circle")
            }
            .frame(maxWidth: .infinity)
            .buttonStyle(.bordered)
            .buttonBorderShape(.roundedRectangle(radius: 10))

            if vibeSenseViewModel.isHealthKitStreaming {
                Text("Streaming heart rate from HealthKit…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground))
        .cornerRadius(12)
    }

    private var suggestionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Vibe Sense Suggestion")
                .font(.headline)

            if let suggestion = vibeSenseViewModel.suggestion {
                Text("Mood: \(suggestion.mood ?? "–")")
                Text("Action: \(suggestion.suggested_action ?? "–")")
                Text("Query: \(suggestion.search_query ?? "–")")
                if let reason = suggestion.reason {
                    Text(reason)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            } else {
                Text("Send heart data to see Vibe Sense suggestions.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            if !vibeSenseViewModel.statusMessage.isEmpty {
                Divider()
                Text(vibeSenseViewModel.statusMessage)
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground))
        .cornerRadius(12)
    }
}

//#Preview {
//    SpotifyView()
//}

private extension SpotifyView {
    var userInitials: String {
        let name = spotifyController.currentUserName.trimmingCharacters(in: .whitespacesAndNewlines)
        if let first = name.split(separator: " ").first?.first {
            return String(first).uppercased()
        }
        if let id = spotifyController.currentUserId?.first {
            return String(id).uppercased()
        }
        return "?"
    }

    @ViewBuilder
    var profileSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("Spotify Profile")
                    .font(.title2.weight(.semibold))
                if let id = spotifyController.currentUserId {
                    Text("Name: \(spotifyController.currentUserName.isEmpty ? "Spotify user" : spotifyController.currentUserName)")
                    Text("User ID: \(id)")
                } else {
                    Text("Not signed in.")
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { showingProfile = false }
                }
            }
        }
    }
}
