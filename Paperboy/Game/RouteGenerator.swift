//
//  RouteGenerator.swift
//  Paperboy
//
//  Deterministic procedural generation of delivery routes. The catalog exceeds the
//  20-route acceptance criterion and each route reproduces identical content from its seed.
//

import SwiftUI

/// A small, fast, deterministic PRNG (SplitMix64) usable as a `RandomNumberGenerator`.
/// The same seed always yields the same sequence, so a route's layout is reproducible.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { self.state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

enum RouteGenerator {

    /// The full catalog of routes, grouped by neighborhood with escalating difficulty.
    static let routes: [RouteDefinition] = buildCatalog()

    static func routes(in neighborhood: Neighborhood) -> [RouteDefinition] {
        routes.filter { $0.neighborhood == neighborhood }
    }

    static func route(id: Int) -> RouteDefinition? {
        routes.first(where: { $0.id == id })
    }

    private static func buildCatalog() -> [RouteDefinition] {
        var result: [RouteDefinition] = []
        var nextID = 0

        // Five neighborhoods, five routes each -> 25 unique routes.
        for (nIndex, neighborhood) in Neighborhood.allCases.enumerated() {
            for routeIndex in 0..<5 {
                let seed = UInt64(0xDE1152 &+ (nIndex * 101) &+ (routeIndex * 17))
                var rng = SeededGenerator(seed: seed)

                // Difficulty rises within a neighborhood and across neighborhoods.
                let localDifficulty = routeIndex + 1
                let difficulty = min(5, max(1, (nIndex + localDifficulty + 1) / 2))

                let length = 2200 + CGFloat(routeIndex) * 500 + CGFloat(nIndex) * 300
                let subscriberCount = 6 + routeIndex + nIndex
                let obstacleDensity = 8 + routeIndex * 3 + nIndex * 2
                let weather = pickWeather(for: neighborhood, rng: &rng)

                let route = RouteDefinition(
                    id: nextID,
                    name: "\(neighborhood.displayName) — Route \(routeIndex + 1)",
                    neighborhood: neighborhood,
                    seed: seed,
                    length: length,
                    subscriberCount: subscriberCount,
                    obstacleDensity: obstacleDensity,
                    weather: weather,
                    difficulty: difficulty
                )
                result.append(route)
                nextID += 1
            }
        }
        return result
    }

    /// Weather is biased by neighborhood flavor but chosen deterministically.
    private static func pickWeather(for neighborhood: Neighborhood, rng: inout SeededGenerator) -> Weather {
        let pool: [Weather]
        switch neighborhood {
        case .sunnysideSuburb:    pool = [.clear, .clear, .rain, .wind]
        case .downtownCore:       pool = [.clear, .rain, .fog, .rain]
        case .coastalBoardwalk:   pool = [.wind, .clear, .fog, .wind]
        case .hillsideHeights:    pool = [.clear, .fog, .wind, .snow]
        case .industrialDistrict: pool = [.fog, .rain, .clear, .snow]
        }
        return pool.randomElement(using: &rng) ?? .clear
    }
}
