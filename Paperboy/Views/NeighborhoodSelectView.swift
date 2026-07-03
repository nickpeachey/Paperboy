//
//  NeighborhoodSelectView.swift
//  Paperboy
//
//  Browse neighborhoods, unlock new ones, and pick a route to play.
//

import SwiftUI
import SwiftData

struct NeighborhoodSelectView: View {
    @Bindable var profile: PlayerProfile
    @Environment(\.modelContext) private var context
    @State private var selectedRoute: RouteDefinition?

    var body: some View {
        List {
            ForEach(Neighborhood.allCases) { neighborhood in
                Section {
                    if profile.hasUnlocked(neighborhood) {
                        ForEach(RouteGenerator.routes(in: neighborhood)) { route in
                            Button { selectedRoute = route } label: {
                                RouteRow(route: route, record: profile.record(for: route.id))
                            }
                            .buttonStyle(.plain)
                        }
                    } else {
                        lockedRow(neighborhood)
                    }
                } header: {
                    header(neighborhood)
                }
            }
        }
        .navigationTitle("Select Route")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $selectedRoute) { route in
            GamePlayView(route: route, profile: profile)
        }
    }

    private func header(_ neighborhood: Neighborhood) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(neighborhood.displayName)
                Text(neighborhood.subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !profile.hasUnlocked(neighborhood) {
                Image(systemName: "lock.fill")
            }
        }
    }

    private func lockedRow(_ neighborhood: Neighborhood) -> some View {
        let canAfford = profile.money >= neighborhood.unlockCost
        let hasRep = profile.reputation >= neighborhood.requiredReputation
        return VStack(alignment: .leading, spacing: 8) {
            Text("Requires \(neighborhood.requiredReputation) reputation")
                .font(.caption)
                .foregroundStyle(hasRep ? Color.secondary : Color.red)
            Button {
                unlock(neighborhood)
            } label: {
                Label("Unlock for \(neighborhood.unlockCost)", systemImage: "lock.open.fill")
            }
            .buttonStyle(.borderedProminent)
            .disabled(!canAfford || !hasRep)
        }
        .padding(.vertical, 4)
    }

    private func unlock(_ neighborhood: Neighborhood) {
        guard profile.money >= neighborhood.unlockCost,
              profile.reputation >= neighborhood.requiredReputation,
              !profile.hasUnlocked(neighborhood) else { return }
        profile.money -= neighborhood.unlockCost
        profile.unlockedNeighborhoodIDs.append(neighborhood.rawValue)
        try? context.save()
    }
}

private struct RouteRow: View {
    let route: RouteDefinition
    let record: RouteRecord?

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Route \(routeNumber)")
                    .font(.headline)
                HStack(spacing: 10) {
                    Text(route.difficultyStars)
                        .foregroundStyle(.orange)
                    Image(systemName: route.weather.symbol)
                        .foregroundStyle(.blue)
                    Text("\(route.subscriberCount) subs")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if let record, record.completed {
                    Text(String(repeating: "⭐️", count: record.stars))
                    Text("Best \(record.bestScore)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else {
                    Image(systemName: "chevron.right")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }

    /// Human-friendly route number within its neighborhood (1-based).
    private var routeNumber: Int {
        (RouteGenerator.routes(in: route.neighborhood).firstIndex(of: route) ?? 0) + 1
    }
}
