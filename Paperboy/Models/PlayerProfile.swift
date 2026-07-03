//
//  PlayerProfile.swift
//  Paperboy
//
//  SwiftData persistence for the player's progression, economy and settings.
//

import SwiftData
import Foundation

/// The single persisted profile for the player. There is one instance in the store.
@Model
final class PlayerProfile {
    // Economy & progression
    var money: Int
    var reputation: Int

    // Equipment
    var selectedBikeID: String
    var ownedBikeIDs: [String]

    // Upgrade levels (0...5) applied on top of the selected bike's base stats.
    var speedLevel: Int
    var handlingLevel: Int
    var capacityLevel: Int

    // Unlocked neighborhoods (raw values). Sunnyside is always available.
    var unlockedNeighborhoodIDs: [String]

    // Accessibility & preferences
    var reduceMotion: Bool
    var largeText: Bool
    var hapticsEnabled: Bool
    var soundEnabled: Bool
    var musicEnabled: Bool = true
    var highContrast: Bool
    var leftHandedControls: Bool

    // Per-route best results.
    @Relationship(deleteRule: .cascade, inverse: \RouteRecord.profile)
    var routeRecords: [RouteRecord]

    init() {
        self.money = 0
        self.reputation = 0
        self.selectedBikeID = BikeModel.all[0].id
        self.ownedBikeIDs = [BikeModel.all[0].id]
        self.speedLevel = 0
        self.handlingLevel = 0
        self.capacityLevel = 0
        self.unlockedNeighborhoodIDs = [Neighborhood.sunnysideSuburb.rawValue]
        self.reduceMotion = false
        self.largeText = false
        self.hapticsEnabled = true
        self.soundEnabled = true
        self.musicEnabled = true
        self.highContrast = false
        self.leftHandedControls = false
        self.routeRecords = []
    }
}

// MARK: - Derived helpers (non-persisted)

extension PlayerProfile {

    var selectedBike: BikeModel { BikeModel.model(id: selectedBikeID) }

    /// Effective forward speed factor including upgrades.
    var effectiveSpeed: CGFloat {
        selectedBike.baseSpeed * (1 + CGFloat(speedLevel) * 0.08)
    }

    /// Effective steering responsiveness including upgrades.
    var effectiveHandling: CGFloat {
        selectedBike.baseHandling * (1 + CGFloat(handlingLevel) * 0.08)
    }

    /// Effective paper capacity including upgrades.
    var effectiveCapacity: Int {
        selectedBike.baseCapacity + capacityLevel * 3
    }

    func owns(bikeID: String) -> Bool { ownedBikeIDs.contains(bikeID) }

    func hasUnlocked(_ neighborhood: Neighborhood) -> Bool {
        unlockedNeighborhoodIDs.contains(neighborhood.rawValue)
    }

    func record(for routeID: Int) -> RouteRecord? {
        routeRecords.first(where: { $0.routeID == routeID })
    }

    var completedRouteCount: Int {
        routeRecords.filter(\.completed).count
    }

    var totalStars: Int {
        routeRecords.reduce(0) { $0 + $1.stars }
    }

    // MARK: Upgrade pricing

    static let maxUpgradeLevel = 5

    func upgradeCost(current level: Int) -> Int {
        250 * (level + 1)
    }
}

/// Best result recorded for one route.
@Model
final class RouteRecord {
    var routeID: Int
    var bestScore: Int
    var stars: Int
    var bestDeliveries: Int
    var completed: Bool
    var profile: PlayerProfile?

    init(routeID: Int, bestScore: Int = 0, stars: Int = 0, bestDeliveries: Int = 0, completed: Bool = false) {
        self.routeID = routeID
        self.bestScore = bestScore
        self.stars = stars
        self.bestDeliveries = bestDeliveries
        self.completed = completed
    }
}
