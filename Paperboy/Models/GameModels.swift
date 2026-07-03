//
//  GameModels.swift
//  Paperboy
//
//  Value types describing bikes, neighborhoods, weather, obstacles and routes.
//  These are plain (non-persisted) types; the persisted state lives in PlayerProfile.
//

import SwiftUI

// MARK: - Weather

/// Dynamic weather that affects visibility, scroll speed and steering drift.
enum Weather: String, CaseIterable, Codable, Identifiable {
    case clear, rain, fog, wind, snow

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .clear: return "Clear"
        case .rain:  return "Rain"
        case .fog:   return "Fog"
        case .wind:  return "Windy"
        case .snow:  return "Snow"
        }
    }

    var symbol: String {
        switch self {
        case .clear: return "sun.max.fill"
        case .rain:  return "cloud.rain.fill"
        case .fog:   return "cloud.fog.fill"
        case .wind:  return "wind"
        case .snow:  return "snowflake"
        }
    }

    /// Horizontal drift applied to the player each second (points/sec), simulating wind.
    var windDrift: CGFloat {
        switch self {
        case .wind: return 55
        case .snow: return 25
        case .rain: return 15
        default:    return 0
        }
    }

    /// Multiplier applied to forward scroll speed.
    var speedFactor: CGFloat {
        switch self {
        case .rain: return 0.92
        case .snow: return 0.82
        case .fog:  return 0.9
        default:    return 1.0
        }
    }

    /// 0 = clear, 1 = heavy visual obscuration (fog/snow overlay opacity).
    var obscuration: CGFloat {
        switch self {
        case .fog:  return 0.45
        case .rain: return 0.2
        case .snow: return 0.3
        default:    return 0
        }
    }
}

// MARK: - Neighborhoods

enum Neighborhood: String, CaseIterable, Codable, Identifiable {
    case sunnysideSuburb
    case downtownCore
    case coastalBoardwalk
    case hillsideHeights
    case industrialDistrict

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .sunnysideSuburb:   return "Sunnyside Suburb"
        case .downtownCore:      return "Downtown Core"
        case .coastalBoardwalk:  return "Coastal Boardwalk"
        case .hillsideHeights:   return "Hillside Heights"
        case .industrialDistrict:return "Industrial District"
        }
    }

    var subtitle: String {
        switch self {
        case .sunnysideSuburb:   return "Quiet streets, gentle turns"
        case .downtownCore:      return "Heavy traffic, tight timing"
        case .coastalBoardwalk:  return "Sea breeze and sudden gusts"
        case .hillsideHeights:   return "Steep, winding, fast"
        case .industrialDistrict:return "Construction and hazards"
        }
    }

    /// Reputation required before this neighborhood can be purchased/unlocked.
    var requiredReputation: Int {
        switch self {
        case .sunnysideSuburb:    return 0
        case .downtownCore:       return 250
        case .coastalBoardwalk:   return 600
        case .hillsideHeights:    return 1100
        case .industrialDistrict: return 1800
        }
    }

    /// Money cost to unlock (0 = free/starter).
    var unlockCost: Int {
        switch self {
        case .sunnysideSuburb:    return 0
        case .downtownCore:       return 300
        case .coastalBoardwalk:   return 700
        case .hillsideHeights:    return 1200
        case .industrialDistrict: return 2000
        }
    }

    var roadColor: Color {
        switch self {
        case .sunnysideSuburb:    return Color(red: 0.32, green: 0.33, blue: 0.36)
        case .downtownCore:       return Color(red: 0.22, green: 0.22, blue: 0.24)
        case .coastalBoardwalk:   return Color(red: 0.55, green: 0.47, blue: 0.34)
        case .hillsideHeights:    return Color(red: 0.30, green: 0.31, blue: 0.30)
        case .industrialDistrict: return Color(red: 0.26, green: 0.25, blue: 0.23)
        }
    }

    var grassColor: Color {
        switch self {
        case .sunnysideSuburb:    return Color(red: 0.36, green: 0.62, blue: 0.35)
        case .downtownCore:       return Color(red: 0.40, green: 0.42, blue: 0.45)
        case .coastalBoardwalk:   return Color(red: 0.86, green: 0.80, blue: 0.55)
        case .hillsideHeights:    return Color(red: 0.30, green: 0.55, blue: 0.32)
        case .industrialDistrict: return Color(red: 0.45, green: 0.44, blue: 0.40)
        }
    }

    var houseEmoji: [String] {
        switch self {
        case .sunnysideSuburb:    return ["🏠", "🏡"]
        case .downtownCore:       return ["🏢", "🏬"]
        case .coastalBoardwalk:   return ["🏖️", "🏠"]
        case .hillsideHeights:    return ["🏘️", "🏡"]
        case .industrialDistrict: return ["🏭", "🏚️"]
        }
    }
}

// MARK: - Obstacles

enum ObstacleType: String, CaseIterable, Codable {
    case car, dog, pedestrian, tree, mailbox, construction, oilSpill, wind

    var emoji: String {
        switch self {
        case .car:          return "🚗"
        case .dog:          return "🐕"
        case .pedestrian:   return "🚶"
        case .tree:         return "🌳"
        case .mailbox:      return "📫"
        case .construction: return "🚧"
        case .oilSpill:     return "🛢️"
        case .wind:         return "🌀"
        }
    }

    /// Whether this obstacle lives on the road (true) or on the sidewalk/verge (false).
    var onRoad: Bool {
        switch self {
        case .car, .oilSpill, .construction, .pedestrian, .wind: return true
        case .dog, .tree, .mailbox: return false
        }
    }

    /// Extra downward speed relative to world scroll (cars come toward the player faster).
    var relativeSpeed: CGFloat {
        switch self {
        case .car: return 120
        default:   return 0
        }
    }

    /// Oil spills and wind cause a control effect rather than a hard crash.
    var isHazard: Bool { self == .oilSpill || self == .wind }
}

// MARK: - Bikes

/// A purchasable bicycle. Stats are 0...1 normalized and combined with upgrade levels.
struct BikeModel: Identifiable, Hashable {
    let id: String
    let name: String
    let emoji: String
    let price: Int
    let baseSpeed: CGFloat      // forward scroll speed factor
    let baseHandling: CGFloat   // steering responsiveness
    let baseCapacity: Int       // papers carried

    static let all: [BikeModel] = [
        BikeModel(id: "starter",  name: "Rusty Cruiser",  emoji: "🚲", price: 0,    baseSpeed: 0.85, baseHandling: 0.80, baseCapacity: 10),
        BikeModel(id: "citybike", name: "City Sprinter",  emoji: "🚴", price: 500,  baseSpeed: 1.0,  baseHandling: 0.9,  baseCapacity: 14),
        BikeModel(id: "bmx",      name: "Trick BMX",      emoji: "🚵", price: 1200, baseSpeed: 1.1,  baseHandling: 1.1,  baseCapacity: 12),
        BikeModel(id: "ebike",    name: "Turbo E-Bike",   emoji: "🛵", price: 2500, baseSpeed: 1.35, baseHandling: 1.0,  baseCapacity: 18),
        BikeModel(id: "pro",      name: "Pro Courier",    emoji: "🏍️", price: 4500, baseSpeed: 1.5,  baseHandling: 1.25, baseCapacity: 22),
    ]

    static func model(id: String) -> BikeModel {
        all.first(where: { $0.id == id }) ?? all[0]
    }
}

// MARK: - Route definition

/// A single delivery route. Content is generated deterministically from `seed`.
struct RouteDefinition: Identifiable, Hashable {
    let id: Int
    let name: String
    let neighborhood: Neighborhood
    let seed: UInt64
    let length: CGFloat          // world distance to the finish (points)
    let subscriberCount: Int
    let obstacleDensity: Int     // obstacles spawned per route
    let weather: Weather
    let difficulty: Int          // 1...5

    var difficultyStars: String {
        String(repeating: "★", count: difficulty) + String(repeating: "☆", count: 5 - difficulty)
    }
}
