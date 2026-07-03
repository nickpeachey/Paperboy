//
//  GamePlayView.swift
//  Paperboy
//
//  Hosts the SpriteKit delivery scene and overlays the HUD, pause menu and results.
//  Applies progression rewards to the persisted profile when a run ends.
//

import SwiftUI
import SpriteKit
import SwiftData

struct GamePlayView: View {
    let route: RouteDefinition
    @Bindable var profile: PlayerProfile

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    @State private var controller = GameController()
    @State private var scene: DeliveryScene?
    @State private var didConfigure = false
    @State private var appliedResult = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let scene {
                    SpriteView(scene: scene, preferredFramesPerSecond: 60)
                        .ignoresSafeArea()
                } else {
                    Color.black.ignoresSafeArea()
                }

                HUDOverlay(controller: controller,
                           leftHanded: profile.leftHandedControls,
                           onPause: { controller.pause() })

                if controller.state == .paused {
                    pauseOverlay
                }
                if controller.state == .won || controller.state == .lost {
                    resultsOverlay
                }
            }
            .onAppear { setup(size: geo.size) }
        }
        .statusBarHidden()
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { controller.pause() }
        }
        .onChange(of: controller.state) { _, newState in
            if newState == .won || newState == .lost { applyResult() }
        }
        .onDisappear {
            // Back to the title music when leaving gameplay.
            AudioManager.shared.playMusic(.menu)
        }
    }

    // MARK: - Setup

    private func setup(size: CGSize) {
        guard !didConfigure else { return }
        didConfigure = true

        controller.configure(route: route, profile: profile)
        controller.onExit = { dismiss() }

        // Mirror audio preferences before the scene starts its music.
        AudioManager.shared.isSoundEnabled = profile.soundEnabled
        AudioManager.shared.isMusicEnabled = profile.musicEnabled

        let newScene = DeliveryScene(size: size == .zero ? CGSize(width: 390, height: 844) : size)
        newScene.scaleMode = .resizeFill
        newScene.controller = controller
        controller.scene = newScene
        scene = newScene
    }

    // MARK: - Reward application

    private func applyResult() {
        guard let result = controller.result, !appliedResult else { return }
        appliedResult = true

        profile.money += result.moneyEarned
        profile.reputation += result.reputationEarned

        let record = profile.record(for: route.id) ?? {
            let r = RouteRecord(routeID: route.id)
            r.profile = profile
            profile.routeRecords.append(r)
            context.insert(r)
            return r
        }()
        record.bestScore = max(record.bestScore, result.score)
        record.bestDeliveries = max(record.bestDeliveries, result.deliveries)
        record.stars = max(record.stars, result.stars)
        if result.completed { record.completed = true }

        try? context.save()

        // Game Center reporting (safe no-ops when unavailable).
        let gc = GameCenterManager.shared
        gc.submit(score: result.score)
        if result.deliveries > 0 { gc.report(.firstDelivery) }
        if result.completed { gc.report(.routeComplete) }
        if result.stars == 3 { gc.report(.perfectRoute) }
        if profile.completedRouteCount >= 10 { gc.report(.tenRoutes) }
    }

    // MARK: - Overlays

    private var pauseOverlay: some View {
        OverlayCard(title: "Paused") {
            VStack(spacing: 12) {
                bigButton("Resume", systemImage: "play.fill", tint: .green) { controller.resume() }
                bigButton("Retry", systemImage: "arrow.clockwise", tint: .orange) {
                    appliedResult = false
                    controller.retry()
                }
                bigButton("Quit", systemImage: "xmark", tint: .red) { controller.onExit() }
            }
        }
    }

    private var resultsOverlay: some View {
        let result = controller.result
        let won = controller.state == .won
        return OverlayCard(title: won ? "Route Complete!" : "Wiped Out!") {
            VStack(spacing: 14) {
                if won {
                    Text(String(repeating: "⭐️", count: result?.stars ?? 0)
                         + String(repeating: "▫️", count: 3 - (result?.stars ?? 0)))
                        .font(.title)
                }
                VStack(spacing: 6) {
                    statLine("Score", "\(result?.score ?? 0)")
                    statLine("Delivered", "\(result?.deliveries ?? 0)/\(result?.subscriberCount ?? 0)")
                    statLine("Missed", "\(result?.missed ?? 0)")
                    Divider().background(.white.opacity(0.3))
                    statLine("💰 Earned", "+\(result?.moneyEarned ?? 0)")
                    statLine("⭐️ Reputation", "+\(result?.reputationEarned ?? 0)")
                }
                .font(.headline)
                .foregroundStyle(.white)

                bigButton("Retry", systemImage: "arrow.clockwise", tint: .orange) {
                    appliedResult = false
                    controller.retry()
                }
                bigButton("Menu", systemImage: "house.fill", tint: .blue) { controller.onExit() }
            }
        }
    }

    private func statLine(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value).bold()
        }
        .frame(maxWidth: 240)
    }

    private func bigButton(_ title: String, systemImage: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.title3.bold())
                .frame(maxWidth: 240)
                .padding(.vertical, 10)
        }
        .buttonStyle(.borderedProminent)
        .tint(tint)
    }
}

// MARK: - HUD

private struct HUDOverlay: View {
    let controller: GameController
    let leftHanded: Bool
    let onPause: () -> Void

    var body: some View {
        VStack {
            HStack(alignment: .top) {
                if leftHanded { pauseButton }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Score \(controller.score)")
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                    HStack(spacing: 12) {
                        Label("\(controller.papersLeft)", systemImage: "newspaper.fill")
                        HStack(spacing: 2) {
                            ForEach(0..<3, id: \.self) { i in
                                Image(systemName: i < controller.lives ? "heart.fill" : "heart")
                                    .foregroundStyle(.red)
                            }
                        }
                        if controller.combo >= 3 {
                            Text("x\(controller.comboMultiplier)")
                                .bold()
                                .foregroundStyle(.yellow)
                        }
                    }
                    .font(.subheadline)
                    .foregroundStyle(.white)
                }
                Spacer()
                Image(systemName: controller.route.weather.symbol)
                    .font(.title2)
                    .foregroundStyle(.white)
                if !leftHanded { pauseButton }
            }
            .padding(.horizontal)
            .padding(.top, 8)

            ProgressView(value: controller.progress)
                .tint(.green)
                .padding(.horizontal)

            Spacer()
        }
        .shadow(radius: 3)
    }

    private var pauseButton: some View {
        Button(action: onPause) {
            Image(systemName: "pause.circle.fill")
                .font(.largeTitle)
                .foregroundStyle(.white.opacity(0.9))
        }
    }
}

// MARK: - Overlay card

private struct OverlayCard<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(spacing: 18) {
                Text(title)
                    .font(.largeTitle.bold())
                    .foregroundStyle(.white)
                content
            }
            .padding(28)
            .background(Color(red: 0.1, green: 0.12, blue: 0.2).opacity(0.95),
                        in: RoundedRectangle(cornerRadius: 24))
            .padding(40)
        }
    }
}
