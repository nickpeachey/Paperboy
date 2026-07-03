//
//  SettingsView.swift
//  Paperboy
//
//  Accessibility and gameplay preferences, persisted on the profile.
//

import SwiftUI
import SwiftData

struct SettingsView: View {
    @Bindable var profile: PlayerProfile
    @Environment(\.modelContext) private var context

    var body: some View {
        Form {
            Section("Accessibility") {
                Toggle("Reduce Motion", isOn: $profile.reduceMotion)
                Toggle("Larger Text", isOn: $profile.largeText)
                Toggle("High Contrast", isOn: $profile.highContrast)
                Toggle("Left-handed Controls", isOn: $profile.leftHandedControls)
            }

            Section("Feedback") {
                Toggle("Haptics", isOn: $profile.hapticsEnabled)
                Toggle("Sound Effects", isOn: $profile.soundEnabled)
                Toggle("Music", isOn: $profile.musicEnabled)
            }

            Section("How to Play") {
                Label("Drag to steer along the street", systemImage: "hand.draw")
                Label("Tap a side to throw a paper", systemImage: "hand.tap")
                Label("Hold to brake and time deliveries", systemImage: "hand.raised")
                Label("Aim for the blue mailbox rings", systemImage: "target")
            }

            Section {
                Label("Progress saves automatically and works offline.",
                      systemImage: "icloud.and.arrow.up")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Settings")
        .onChange(of: settingsSnapshot) {
            // Apply audio preferences immediately (toggling music stops/starts it live).
            AudioManager.shared.isSoundEnabled = profile.soundEnabled
            AudioManager.shared.isMusicEnabled = profile.musicEnabled
            try? context.save()
        }
    }

    /// Any change to a persisted toggle triggers a save.
    private var settingsSnapshot: [Bool] {
        [profile.reduceMotion, profile.largeText, profile.highContrast,
         profile.leftHandedControls, profile.hapticsEnabled, profile.soundEnabled,
         profile.musicEnabled]
    }
}
