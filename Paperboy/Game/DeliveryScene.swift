//
//  DeliveryScene.swift
//  Paperboy
//
//  The SpriteKit gameplay: a top-down vertical scroller where the player rides up the
//  street, steers with drag, throws papers with taps and brakes with a hold. Content is
//  generated deterministically from the route seed. Rendering uses colored sprites and
//  emoji labels so the game is fully self-contained (no external art assets).
//

import SpriteKit
import UIKit
import QuartzCore
import SwiftUI

/// A single moving actor in the world (subscriber, obstacle, paper or pickup).
final class GameEntity: SKSpriteNode {
    enum Role { case subscriber, obstacle, paper, pickup, finish }

    var role: Role = .obstacle
    var obstacleType: ObstacleType?
    var vx: CGFloat = 0
    var vy: CGFloat = 0
    var delivered = false      // subscriber served successfully
    var passed = false         // subscriber scrolled past (counted as missed)
    var hit = false            // obstacle already resolved a collision
    var chasesPlayer = false   // dogs drift toward the player
}

final class DeliveryScene: SKScene {

    // Injected before presentation.
    var controller: GameController!

    // MARK: Layout (computed in buildWorld)
    private var roadLeft: CGFloat = 0
    private var roadRight: CGFloat = 0
    private var roadWidth: CGFloat = 0
    private var playerY: CGFloat = 0
    private var leftVergeX: CGFloat = 0
    private var rightVergeX: CGFloat = 0
    private let playerHalfW: CGFloat = 20

    // MARK: Nodes
    private let player = GameEntity()
    private var entities: [GameEntity] = []
    private var papers: [GameEntity] = []
    private var laneDashes: [SKShapeNode] = []
    private var weatherOverlay: SKSpriteNode?
    private var finishSpawned = false

    // MARK: Spawn schedule
    private struct SpawnEvent {
        var trigger: CGFloat
        var role: GameEntity.Role
        var obstacleType: ObstacleType?
        var onRoad: Bool
        var side: Int          // -1 left verge, +1 right verge
        var roadFrac: CGFloat  // 0...1 across the road when onRoad
        var chases: Bool
    }
    private var schedule: [SpawnEvent] = []
    private var scheduleIndex = 0

    // MARK: Runtime state
    private var lastUpdate: TimeInterval = 0
    private var baseScroll: CGFloat = 250
    private var targetX: CGFloat = 0
    private var invulnTimer: TimeInterval = 0
    private var brakeTimer: TimeInterval = 0
    private var slipTimer: TimeInterval = 0
    private var slipVelocity: CGFloat = 0
    private let throwSpeed: CGFloat = 540

    // MARK: Input tracking
    private var touchStart: CGPoint?
    private var touchStartTime: TimeInterval = 0
    private var touchMoved = false
    private var isBraking = false

    // MARK: - Lifecycle

    override func didMove(to view: SKView) {
        anchorPoint = .zero
        backgroundColor = SKColor(controller.route.neighborhood.grassColor)
        buildWorld()
        controller.begin()
    }

    /// Full (re)build of the world, used on first load and on retry.
    func restart() {
        buildWorld()
    }

    private func buildWorld() {
        removeAllChildren()
        entities.removeAll()
        papers.removeAll()
        laneDashes.removeAll()
        weatherOverlay = nil
        finishSpawned = false
        scheduleIndex = 0
        lastUpdate = 0
        invulnTimer = 0
        brakeTimer = 0
        slipTimer = 0

        let route = controller.route
        let n = route.neighborhood

        // Geometry
        roadWidth = size.width * 0.56
        roadLeft = (size.width - roadWidth) / 2
        roadRight = roadLeft + roadWidth
        playerY = size.height * 0.22
        leftVergeX = roadLeft * 0.5
        rightVergeX = roadRight + (size.width - roadRight) * 0.5

        baseScroll = 250 * controller.bikeSpeed * route.weather.speedFactor

        // Road surface
        let road = SKSpriteNode(color: SKColor(n.roadColor), size: CGSize(width: roadWidth, height: size.height))
        road.anchorPoint = CGPoint(x: 0.5, y: 0)
        road.position = CGPoint(x: size.width / 2, y: 0)
        road.zPosition = 0
        addChild(road)

        // Sidewalks
        for sx in [roadLeft, roadRight] {
            let walk = SKSpriteNode(color: SKColor(white: 0.75, alpha: 0.35),
                                    size: CGSize(width: 10, height: size.height))
            walk.anchorPoint = CGPoint(x: 0.5, y: 0)
            walk.position = CGPoint(x: sx, y: 0)
            walk.zPosition = 0.5
            addChild(walk)
        }

        // Scrolling centre lane dashes
        let dashCount = Int(size.height / 60) + 2
        for i in 0..<dashCount {
            let dash = SKShapeNode(rectOf: CGSize(width: 6, height: 30), cornerRadius: 3)
            dash.fillColor = SKColor(white: 0.95, alpha: 0.8)
            dash.strokeColor = .clear
            dash.position = CGPoint(x: size.width / 2, y: CGFloat(i) * 60)
            dash.zPosition = 1
            addChild(dash)
            laneDashes.append(dash)
        }

        // Player
        player.role = .obstacle
        player.color = .clear
        player.size = CGSize(width: 44, height: 52)
        player.position = CGPoint(x: size.width / 2, y: playerY)
        player.zPosition = 10
        player.removeAllChildren()
        let bikeLabel = SKLabelNode(text: profileBikeEmoji())
        bikeLabel.fontSize = 40
        bikeLabel.verticalAlignmentMode = .center
        bikeLabel.horizontalAlignmentMode = .center
        player.addChild(bikeLabel)
        targetX = player.position.x
        addChild(player)

        // Weather overlay
        let weather = route.weather
        if weather.obscuration > 0 {
            let overlayColor: SKColor
            switch weather {
            case .fog:  overlayColor = SKColor(white: 0.85, alpha: 1)
            case .snow: overlayColor = SKColor(white: 0.95, alpha: 1)
            case .rain: overlayColor = SKColor(red: 0.5, green: 0.55, blue: 0.7, alpha: 1)
            default:    overlayColor = .clear
            }
            let overlay = SKSpriteNode(color: overlayColor, size: size)
            overlay.anchorPoint = .zero
            overlay.alpha = weather.obscuration
            overlay.zPosition = 50
            addChild(overlay)
            weatherOverlay = overlay
        }

        buildSchedule()
    }

    /// The player's chosen bike emoji, read via the controller's route difficulty is unrelated;
    /// we resolve it from the selected bike passed through the controller configuration.
    private func profileBikeEmoji() -> String {
        // Speed factor maps loosely back to a bike for the glyph; fall back to a bicycle.
        BikeModel.all.min(by: { abs($0.baseSpeed - controller.bikeSpeed) < abs($1.baseSpeed - controller.bikeSpeed) })?.emoji ?? "🚲"
    }

    // MARK: - Schedule generation

    private func buildSchedule() {
        schedule.removeAll()
        let route = controller.route
        var rng = SeededGenerator(seed: route.seed)

        // Subscribers spread across the route, alternating sides with jitter.
        let usable = route.length - 300
        var side = Bool.random(using: &rng) ? -1 : 1
        for i in 0..<route.subscriberCount {
            let base = 250 + usable * CGFloat(i) / CGFloat(max(1, route.subscriberCount))
            let jitter = CGFloat.random(in: -60...60, using: &rng)
            schedule.append(SpawnEvent(trigger: max(200, base + jitter),
                                       role: .subscriber, obstacleType: nil,
                                       onRoad: false, side: side, roadFrac: 0, chases: false))
            side *= -1
        }

        // Obstacles scattered throughout.
        for _ in 0..<route.obstacleDensity {
            let type = ObstacleType.allCases.randomElement(using: &rng) ?? .car
            let trigger = CGFloat.random(in: 300...(route.length - 150), using: &rng)
            let onRoad = type.onRoad
            let side = Bool.random(using: &rng) ? -1 : 1
            let frac = CGFloat.random(in: 0.15...0.85, using: &rng)
            schedule.append(SpawnEvent(trigger: trigger, role: .obstacle, obstacleType: type,
                                       onRoad: onRoad, side: side, roadFrac: frac,
                                       chases: type == .dog))
        }

        // Paper pickups so the player can refill mid-route.
        let pickupCount = max(1, route.subscriberCount / 6 + 1)
        for i in 0..<pickupCount {
            let trigger = route.length * CGFloat(i + 1) / CGFloat(pickupCount + 1)
            let frac = CGFloat.random(in: 0.3...0.7, using: &rng)
            schedule.append(SpawnEvent(trigger: trigger, role: .pickup, obstacleType: nil,
                                       onRoad: true, side: 1, roadFrac: frac, chases: false))
        }

        schedule.sort { $0.trigger < $1.trigger }
        scheduleIndex = 0
    }

    // MARK: - Spawning

    private func spawnDue(distance: CGFloat) {
        while scheduleIndex < schedule.count && schedule[scheduleIndex].trigger <= distance {
            spawn(schedule[scheduleIndex])
            scheduleIndex += 1
        }
    }

    private func spawn(_ event: SpawnEvent) {
        let entity = GameEntity()
        entity.role = event.role
        entity.size = CGSize(width: 42, height: 42)
        entity.color = .clear
        entity.zPosition = 8

        let x: CGFloat
        if event.onRoad {
            x = roadLeft + event.roadFrac * roadWidth
        } else {
            x = event.side < 0 ? leftVergeX : rightVergeX
        }
        entity.position = CGPoint(x: x, y: size.height + 50)

        let label = SKLabelNode()
        label.fontSize = 34
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center

        switch event.role {
        case .subscriber:
            let houses = controller.route.neighborhood.houseEmoji
            label.text = houses.randomElement() ?? "🏠"
            // A visible target marker beneath the house.
            let target = SKShapeNode(circleOfRadius: 16)
            target.fillColor = SKColor(red: 0.2, green: 0.6, blue: 1.0, alpha: 0.35)
            target.strokeColor = SKColor(red: 0.2, green: 0.6, blue: 1.0, alpha: 0.9)
            target.lineWidth = 2
            target.zPosition = -1
            entity.addChild(target)
        case .obstacle:
            label.text = event.obstacleType?.emoji ?? "🚗"
            entity.obstacleType = event.obstacleType
            entity.chasesPlayer = event.chases
            entity.vy = event.obstacleType?.relativeSpeed ?? 0
        case .pickup:
            label.text = "📰"
            let ring = SKShapeNode(circleOfRadius: 15)
            ring.fillColor = SKColor(red: 1.0, green: 0.85, blue: 0.2, alpha: 0.3)
            ring.strokeColor = SKColor(red: 1.0, green: 0.85, blue: 0.2, alpha: 0.9)
            ring.lineWidth = 2
            ring.zPosition = -1
            entity.addChild(ring)
        case .paper, .finish:
            break
        }

        entity.addChild(label)
        addChild(entity)
        entities.append(entity)
    }

    private func spawnFinishBanner() {
        finishSpawned = true
        let banner = GameEntity()
        banner.role = .finish
        banner.color = SKColor(white: 0.1, alpha: 0.9)
        banner.size = CGSize(width: size.width, height: 24)
        banner.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        banner.position = CGPoint(x: size.width / 2, y: size.height + 40)
        banner.zPosition = 9
        let label = SKLabelNode(text: "🏁  FINISH  🏁")
        label.fontSize = 18
        label.fontName = "AvenirNext-Bold"
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        banner.addChild(label)
        addChild(banner)
        entities.append(banner)
    }

    // MARK: - Update loop

    override func update(_ currentTime: TimeInterval) {
        if lastUpdate == 0 { lastUpdate = currentTime }
        var dt = currentTime - lastUpdate
        lastUpdate = currentTime
        guard controller.state == .playing else { return }
        dt = min(dt, 1.0 / 30.0)

        // Timers
        if invulnTimer > 0 { invulnTimer -= dt }
        if brakeTimer > 0 { brakeTimer -= dt }
        if slipTimer > 0 { slipTimer -= dt }

        let braking = isBraking || brakeTimer > 0
        let speed = baseScroll * (braking ? 0.5 : 1.0)

        controller.distance += speed * dt
        let distance = controller.distance

        updatePlayer(dt: dt)
        scrollLaneDashes(dt: dt, speed: speed)
        moveEntities(dt: dt, speed: speed)

        if distance < controller.route.length {
            spawnDue(distance: distance)
        } else if !finishSpawned {
            spawnFinishBanner()
        }
    }

    private func updatePlayer(dt: TimeInterval) {
        let minX = roadLeft + playerHalfW
        let maxX = roadRight - playerHalfW
        let weather = controller.route.weather

        // Wind nudges the intended resting position; the player must steer to correct.
        if weather.windDrift != 0 {
            targetX += weather.windDrift * CGFloat(dt)
        }
        targetX = min(maxX, max(minX, targetX))

        if slipTimer > 0 {
            // Loss of control on an oil slick.
            player.position.x += slipVelocity * CGFloat(dt)
        } else {
            let responsiveness = min(1, 10 * controller.bikeHandling * CGFloat(dt))
            player.position.x += (targetX - player.position.x) * responsiveness
        }
        player.position.x = min(maxX, max(minX, player.position.x))

        // Blink while invulnerable (skip if reduce motion).
        if !controller.reduceMotion {
            player.alpha = invulnTimer > 0 ? (sin(lastUpdate * 30) > 0 ? 0.35 : 1.0) : 1.0
        } else {
            player.alpha = invulnTimer > 0 ? 0.5 : 1.0
        }
    }

    private func scrollLaneDashes(dt: TimeInterval, speed: CGFloat) {
        for dash in laneDashes {
            dash.position.y -= speed * CGFloat(dt)
            if dash.position.y < -30 {
                dash.position.y += CGFloat(laneDashes.count) * 60
            }
        }
    }

    private func moveEntities(dt: TimeInterval, speed: CGFloat) {
        var survivors: [GameEntity] = []
        survivors.reserveCapacity(entities.count)

        for e in entities {
            e.position.y -= (speed + e.vy) * CGFloat(dt)

            if e.chasesPlayer {
                let dir: CGFloat = player.position.x > e.position.x ? 1 : -1
                e.vx = dir * 70
            }
            e.position.x += e.vx * CGFloat(dt)

            switch e.role {
            case .finish:
                if e.position.y <= playerY {
                    controller.endGame(completed: true)
                }
            case .subscriber:
                resolveSubscriber(e)
            case .obstacle:
                resolveObstacle(e)
            case .pickup:
                resolvePickup(e)
            case .paper:
                break
            }

            if e.position.y > -70 {
                survivors.append(e)
            } else {
                e.removeFromParent()
            }
        }
        entities = survivors

        // Papers (thrown, not affected by scroll).
        var paperSurvivors: [GameEntity] = []
        for p in papers {
            p.position.x += p.vx * CGFloat(dt)
            p.position.y += p.vy * CGFloat(dt)
            var remove = false
            if p.position.x < -40 || p.position.x > size.width + 40 || p.position.y > size.height + 40 {
                remove = true
            } else if let sub = deliveryTarget(for: p) {
                deliver(sub)
                remove = true
            }
            if remove { p.removeFromParent() } else { paperSurvivors.append(p) }
        }
        papers = paperSurvivors
    }

    // MARK: - Resolution helpers

    private func hitFrame(_ node: SKNode, inset: CGFloat) -> CGRect {
        node.frame.insetBy(dx: inset, dy: inset)
    }

    private func resolveSubscriber(_ sub: GameEntity) {
        if !sub.delivered && !sub.passed && sub.position.y < playerY - 30 {
            sub.passed = true
            controller.missed += 1
            controller.combo = 0
            markResolved(sub, success: false)
            AudioManager.shared.play(.miss)
        }
    }

    private func deliveryTarget(for paper: GameEntity) -> GameEntity? {
        for e in entities where e.role == .subscriber && !e.delivered && !e.passed {
            if hitFrame(e, inset: -6).intersects(paper.frame) {
                return e
            }
        }
        return nil
    }

    private func deliver(_ sub: GameEntity) {
        sub.delivered = true
        controller.deliveries += 1
        controller.combo += 1
        let points = 100 * controller.comboMultiplier
        controller.score += points
        markResolved(sub, success: true)
        popScore("+\(points)", at: sub.position, color: .green)
        AudioManager.shared.play(.deliver)
        haptic(.medium)
    }

    private func markResolved(_ sub: GameEntity, success: Bool) {
        let color: SKColor = success
            ? SKColor(red: 0.2, green: 0.8, blue: 0.3, alpha: 0.5)
            : SKColor(red: 0.9, green: 0.3, blue: 0.2, alpha: 0.5)
        if let ring = sub.children.compactMap({ $0 as? SKShapeNode }).first {
            ring.fillColor = color
        }
    }

    private func resolveObstacle(_ ob: GameEntity) {
        guard !ob.hit, invulnTimer <= 0 else { return }
        guard hitFrame(ob, inset: 8).intersects(hitFrame(player, inset: 6)) else { return }
        ob.hit = true

        if ob.obstacleType?.isHazard == true {
            // Oil / gust: lose control briefly instead of crashing.
            slipTimer = 0.8
            slipVelocity = CGFloat.random(in: -160...160)
            targetX = player.position.x
            AudioManager.shared.play(.slip)
            haptic(.light)
        } else {
            crash()
        }
    }

    private func crash() {
        controller.lives -= 1
        controller.combo = 0
        invulnTimer = 1.3
        brakeTimer = 0.6
        AudioManager.shared.play(.crash)
        haptic(.heavy)
        if !controller.reduceMotion {
            let shake = SKAction.sequence([
                .moveBy(x: -8, y: 0, duration: 0.04),
                .moveBy(x: 16, y: 0, duration: 0.08),
                .moveBy(x: -8, y: 0, duration: 0.04)
            ])
            player.run(shake)
        }
        if controller.lives <= 0 {
            controller.endGame(completed: false)
        }
    }

    private func resolvePickup(_ pickup: GameEntity) {
        guard !pickup.hit else { return }
        guard hitFrame(pickup, inset: 4).intersects(hitFrame(player, inset: 4)) else { return }
        pickup.hit = true
        controller.papersLeft = min(controller.capacity, controller.papersLeft + max(4, controller.capacity / 2))
        popScore("📰", at: pickup.position, color: .yellow)
        AudioManager.shared.play(.pickup)
        pickup.removeFromParent()
        pickup.position.y = -200 // ensure it is culled next pass
    }

    private func popScore(_ text: String, at position: CGPoint, color: SKColor) {
        let label = SKLabelNode(text: text)
        label.fontSize = 22
        label.fontName = "AvenirNext-Bold"
        label.fontColor = color
        label.position = position
        label.zPosition = 40
        addChild(label)
        label.run(.sequence([
            .group([.moveBy(x: 0, y: 40, duration: 0.6), .fadeOut(withDuration: 0.6)]),
            .removeFromParent()
        ]))
    }

    // MARK: - Throwing

    private func throwPaper(toLeft: Bool) {
        guard controller.papersLeft > 0 else {
            haptic(.light)
            return
        }
        controller.papersLeft -= 1

        let paper = GameEntity()
        paper.role = .paper
        paper.size = CGSize(width: 22, height: 22)
        paper.color = .clear
        paper.position = player.position
        paper.zPosition = 12
        paper.vx = toLeft ? -throwSpeed : throwSpeed
        paper.vy = throwSpeed * 0.4
        let label = SKLabelNode(text: "📄")
        label.fontSize = 20
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        label.run(.repeatForever(.rotate(byAngle: .pi * 2, duration: 0.4)))
        paper.addChild(label)
        addChild(paper)
        papers.append(paper)
        AudioManager.shared.play(.throwPaper)
        haptic(.light)
    }

    // MARK: - Haptics

    private func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        guard controller.hapticsEnabled else { return }
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.impactOccurred()
    }

    // MARK: - Touch input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        touchStart = touch.location(in: self)
        touchStartTime = CACurrentMediaTime()
        touchMoved = false
        isBraking = false
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let start = touchStart else { return }
        let loc = touch.location(in: self)
        if abs(loc.x - start.x) > 12 || abs(loc.y - start.y) > 12 {
            touchMoved = true
        }
        // Drag to steer.
        targetX = loc.x
        // A held, mostly-stationary touch engages the brake.
        if !touchMoved && CACurrentMediaTime() - touchStartTime > 0.25 {
            isBraking = true
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        defer { resetTouch() }
        guard let touch = touches.first, touchStart != nil else { return }
        let loc = touch.location(in: self)
        let duration = CACurrentMediaTime() - touchStartTime
        // Quick tap with little movement = throw a paper toward the tapped side.
        if !touchMoved && !isBraking && duration < 0.35 {
            throwPaper(toLeft: loc.x < player.position.x)
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        resetTouch()
    }

    private func resetTouch() {
        touchStart = nil
        touchMoved = false
        isBraking = false
    }
}
