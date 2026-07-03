//
//  GameController.swift
//  Paperboy
//
//  Observable bridge between the SwiftUI HUD and the SpriteKit `DeliveryScene`.
//  Holds live gameplay counters and the configuration for the current run.
//

import SwiftUI
import SpriteKit
import Observation

enum GamePlayState {
    case ready, playing, paused, won, lost
}

/// Result of a completed (or failed) run, used to award progression and show the summary.
struct GameResult {
    var completed: Bool
    var score: Int
    var deliveries: Int
    var subscriberCount: Int
    var missed: Int
    var stars: Int
    var moneyEarned: Int
    var reputationEarned: Int
}

@Observable
final class GameController {

    // MARK: Configuration (set before the scene starts)
    private(set) var route: RouteDefinition = RouteGenerator.routes[0]
    private(set) var bikeSpeed: CGFloat = 1
    private(set) var bikeHandling: CGFloat = 1
    private(set) var capacity: Int = 10
    private(set) var reduceMotion = false
    private(set) var hapticsEnabled = true

    // MARK: Live state
    var state: GamePlayState = .ready
    var score = 0
    var deliveries = 0
    var missed = 0
    var papersLeft = 10
    var lives = 3
    var combo = 0
    var distance: CGFloat = 0

    var result: GameResult?

    /// Called by the hosting view to leave the game.
    var onExit: () -> Void = {}

    // Weak link so the HUD can pause/resume the running scene.
    weak var scene: DeliveryScene?

    var progress: CGFloat {
        guard route.length > 0 else { return 0 }
        return min(1, distance / route.length)
    }

    var comboMultiplier: Int { max(1, min(5, 1 + combo / 3)) }

    // MARK: Setup

    func configure(route: RouteDefinition, profile: PlayerProfile) {
        self.route = route
        self.bikeSpeed = profile.effectiveSpeed
        self.bikeHandling = profile.effectiveHandling
        self.capacity = profile.effectiveCapacity
        self.reduceMotion = profile.reduceMotion
        self.hapticsEnabled = profile.hapticsEnabled
        resetCounters()
    }

    func resetCounters() {
        state = .ready
        score = 0
        deliveries = 0
        missed = 0
        papersLeft = capacity
        lives = 3
        combo = 0
        distance = 0
        result = nil
    }

    // MARK: Transitions

    func begin() {
        state = .playing
        scene?.isPaused = false
        AudioManager.shared.playMusic(.gameplay)
    }

    func pause() {
        guard state == .playing else { return }
        state = .paused
        scene?.isPaused = true
        AudioManager.shared.pauseMusic()
    }

    func resume() {
        guard state == .paused else { return }
        state = .playing
        scene?.isPaused = false
        AudioManager.shared.resumeMusic()
    }

    func retry() {
        resetCounters()
        scene?.restart()
        state = .playing
        scene?.isPaused = false
        AudioManager.shared.playMusic(.gameplay, restart: true)
    }

    /// Called by the scene when the run ends. Computes rewards from the final counters.
    func endGame(completed: Bool) {
        guard state == .playing || state == .ready else { return }

        let subs = max(1, route.subscriberCount)
        let ratio = Double(deliveries) / Double(subs)
        var stars = 0
        if completed {
            if ratio >= 1.0 { stars = 3 }
            else if ratio >= 0.7 { stars = 2 }
            else { stars = 1 }
        }

        let money = deliveries * 15 + (completed ? 100 + route.difficulty * 40 : 0)
        let reputation = max(0, deliveries * 5 + (completed ? 50 : 0) - missed * 2)

        result = GameResult(
            completed: completed,
            score: score,
            deliveries: deliveries,
            subscriberCount: route.subscriberCount,
            missed: missed,
            stars: stars,
            moneyEarned: money,
            reputationEarned: reputation
        )
        state = completed ? .won : .lost
        scene?.isPaused = true
        AudioManager.shared.stopMusic()
        AudioManager.shared.play(completed ? .win : .lose)
    }
}
