//
//  ContentView.swift
//  Paperboy
//
//  Root view: ensures a single PlayerProfile exists, then shows the main menu.
//

import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Query private var profiles: [PlayerProfile]

    var body: some View {
        Group {
            if let profile = profiles.first {
                MainMenuView(profile: profile)
            } else {
                ProgressView()
                    .task { ensureProfile() }
            }
        }
    }

    private func ensureProfile() {
        guard profiles.isEmpty else { return }
        context.insert(PlayerProfile())
        try? context.save()
    }
}

// MARK: - Shared UI

/// Compact display of the player's money and reputation.
struct WalletBar: View {
    let profile: PlayerProfile

    var body: some View {
        HStack(spacing: 18) {
            Label("\(profile.money)", systemImage: "dollarsign.circle.fill")
                .foregroundStyle(.green)
            Label("\(profile.reputation)", systemImage: "star.circle.fill")
                .foregroundStyle(.yellow)
            Spacer()
            Label("\(profile.completedRouteCount)/\(RouteGenerator.routes.count)", systemImage: "flag.checkered")
                .foregroundStyle(.secondary)
        }
        .font(.headline)
        .padding(.horizontal)
    }
}
