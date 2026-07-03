//
//  GameCenterManager.swift
//  Paperboy
//
//  Thin wrapper around GameKit for authentication, leaderboard submission and achievements.
//  All calls degrade gracefully when Game Center is unavailable or the player is signed out.
//

import GameKit
import SwiftUI
import Observation

@Observable
final class GameCenterManager {

    static let shared = GameCenterManager()

    /// Configure these IDs in App Store Connect. Submissions no-op safely if they don't exist yet.
    static let leaderboardID = "com.cawooka.Paperboy.total_score"

    enum Achievement: String, CaseIterable {
        case firstDelivery = "com.cawooka.Paperboy.first_delivery"
        case routeComplete  = "com.cawooka.Paperboy.route_complete"
        case perfectRoute   = "com.cawooka.Paperboy.perfect_route"
        case tenRoutes      = "com.cawooka.Paperboy.ten_routes"
    }

    private(set) var isAuthenticated = false

    private init() {}

    // MARK: Authentication

    func authenticate() {
        GKLocalPlayer.local.authenticateHandler = { [weak self] viewController, error in
            if let viewController {
                Self.present(viewController)
            } else if error != nil {
                self?.isAuthenticated = false
            } else {
                self?.isAuthenticated = GKLocalPlayer.local.isAuthenticated
            }
        }
    }

    // MARK: Leaderboards

    func submit(score: Int) {
        guard GKLocalPlayer.local.isAuthenticated, score > 0 else { return }
        Task {
            try? await GKLeaderboard.submitScore(
                score,
                context: 0,
                player: GKLocalPlayer.local,
                leaderboardIDs: [Self.leaderboardID]
            )
        }
    }

    // MARK: Achievements

    func report(_ achievement: Achievement, percent: Double = 100) {
        guard GKLocalPlayer.local.isAuthenticated else { return }
        let ach = GKAchievement(identifier: achievement.rawValue)
        ach.percentComplete = percent
        ach.showsCompletionBanner = true
        Task {
            try? await GKAchievement.report([ach])
        }
    }

    // MARK: Presentation helper

    private static func present(_ viewController: UIViewController) {
        guard let root = keyWindow?.rootViewController else { return }
        var top = root
        while let presented = top.presentedViewController { top = presented }
        top.present(viewController, animated: true)
    }

    static var keyWindow: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
    }
}

/// SwiftUI wrapper that presents the native Game Center dashboard.
struct GameCenterDashboardView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> GKGameCenterViewController {
        let vc = GKGameCenterViewController(state: .dashboard)
        vc.gameCenterDelegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ uiViewController: GKGameCenterViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, GKGameCenterControllerDelegate {
        func gameCenterViewControllerDidFinish(_ gameCenterViewController: GKGameCenterViewController) {
            gameCenterViewController.dismiss(animated: true)
        }
    }
}
