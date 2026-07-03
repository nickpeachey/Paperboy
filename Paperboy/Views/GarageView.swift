//
//  GarageView.swift
//  Paperboy
//
//  Buy and select bikes, and purchase stat upgrades with earned money.
//

import SwiftUI
import SwiftData

struct GarageView: View {
    @Bindable var profile: PlayerProfile
    @Environment(\.modelContext) private var context

    var body: some View {
        List {
            Section("Bicycles") {
                ForEach(BikeModel.all) { bike in
                    BikeRow(bike: bike, profile: profile) { buy(bike) } onSelect: { select(bike) }
                }
            }

            Section("Upgrades") {
                upgradeRow(title: "Speed", systemImage: "speedometer",
                           level: profile.speedLevel) { buyUpgrade(\.speedLevel) }
                upgradeRow(title: "Handling", systemImage: "steeringwheel",
                           level: profile.handlingLevel) { buyUpgrade(\.handlingLevel) }
                upgradeRow(title: "Paper Bag", systemImage: "bag.fill",
                           level: profile.capacityLevel) { buyUpgrade(\.capacityLevel) }
            }
        }
        .navigationTitle("Garage")
        .safeAreaInset(edge: .top) { WalletBar(profile: profile).padding(.vertical, 6).background(.bar) }
    }

    // MARK: Rows

    private func upgradeRow(title: String, systemImage: String, level: Int, buy: @escaping () -> Void) -> some View {
        let maxed = level >= PlayerProfile.maxUpgradeLevel
        let cost = profile.upgradeCost(current: level)
        return HStack {
            Label(title, systemImage: systemImage)
            Spacer()
            HStack(spacing: 3) {
                ForEach(0..<PlayerProfile.maxUpgradeLevel, id: \.self) { i in
                    Image(systemName: i < level ? "circle.fill" : "circle")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                }
            }
            if maxed {
                Text("MAX").font(.caption.bold()).foregroundStyle(.secondary)
            } else {
                Button("\(cost)") { buy() }
                    .buttonStyle(.borderedProminent)
                    .disabled(profile.money < cost)
            }
        }
    }

    // MARK: Actions

    private func buy(_ bike: BikeModel) {
        guard !profile.owns(bikeID: bike.id), profile.money >= bike.price else { return }
        profile.money -= bike.price
        profile.ownedBikeIDs.append(bike.id)
        profile.selectedBikeID = bike.id
        try? context.save()
    }

    private func select(_ bike: BikeModel) {
        guard profile.owns(bikeID: bike.id) else { return }
        profile.selectedBikeID = bike.id
        try? context.save()
    }

    private func buyUpgrade(_ keyPath: ReferenceWritableKeyPath<PlayerProfile, Int>) {
        let level = profile[keyPath: keyPath]
        guard level < PlayerProfile.maxUpgradeLevel else { return }
        let cost = profile.upgradeCost(current: level)
        guard profile.money >= cost else { return }
        profile.money -= cost
        profile[keyPath: keyPath] = level + 1
        try? context.save()
    }
}

private struct BikeRow: View {
    let bike: BikeModel
    let profile: PlayerProfile
    let onBuy: () -> Void
    let onSelect: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Text(bike.emoji).font(.system(size: 40))
            VStack(alignment: .leading, spacing: 4) {
                Text(bike.name).font(.headline)
                HStack(spacing: 12) {
                    stat("bolt.fill", bike.baseSpeed)
                    stat("steeringwheel", bike.baseHandling)
                    Label("\(bike.baseCapacity)", systemImage: "newspaper.fill")
                        .font(.caption)
                }
                .foregroundStyle(.secondary)
            }
            Spacer()
            trailing
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private var trailing: some View {
        if profile.selectedBikeID == bike.id {
            Label("Selected", systemImage: "checkmark.circle.fill")
                .labelStyle(.iconOnly)
                .font(.title2)
                .foregroundStyle(.green)
        } else if profile.owns(bikeID: bike.id) {
            Button("Select", action: onSelect).buttonStyle(.bordered)
        } else {
            Button("$\(bike.price)", action: onBuy)
                .buttonStyle(.borderedProminent)
                .disabled(profile.money < bike.price)
        }
    }

    private func stat(_ symbol: String, _ value: CGFloat) -> some View {
        Label(String(format: "%.1f", value), systemImage: symbol).font(.caption)
    }
}
