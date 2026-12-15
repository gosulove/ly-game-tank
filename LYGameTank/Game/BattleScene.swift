import SpriteKit
import UIKit

/// True 2.5D 45° Isometric Full-Screen Battlefield Engine (STAGE 1-1: OPERATION CROSSING).
/// Features SKCameraNode smooth follow, 360° continuous rigid-body movement, 16-direction
/// hull + independent turret stereo rendering, tread marks, dynamic Y-sorted Z-order,
/// urban crossroads with canal bridges, enemy wave AI, and the 45-second IRON BEHEMOTH Boss.
final class BattleScene: SKScene, SKPhysicsContactDelegate {

    // MARK: - Stage & HUD State
    private var stageData: StageMapData
    private weak var hudState: GameHUDState?
    private var worldSize: CGSize {
        CGSize(width: CGFloat(stageData.worldWidth), height: CGFloat(stageData.worldHeight))
    }

    // MARK: - Scene Hierarchy & Camera
    private let worldNode = SKNode()
    private let groundLayer = SKNode()
    private let physicsLayer = SKNode()
    private let actorLayer = SKNode()
    private let fxLayer = SKNode()
    private let battleCamera = SKCameraNode()

    private var cameraShakeOffset: CGPoint = .zero
    private var shakeIntensity: CGFloat = 0
    private var shakeDuration: TimeInterval = 0
    private var shakeElapsed: TimeInterval = 0

    // MARK: - World Objects
    private var bushes: [IsoBushNode] = []
    private var hqNode: CommandHQNode?
    private var playerTank: IsoTankNode?
    private var enemies: [IsoTankNode] = []
    private var bossNode: IsoBossNode?
    private var pickups: [PickupNode] = []

    // MARK: - 360° Analog Input State
    private var joystickVector: CGVector = .zero
    private var isFiringHeld: Bool = false

    // MARK: - Timers & Mission Counters
    private var lastUpdateTime: TimeInterval = 0
    private var matchElapsed: TimeInterval = 0
    private var bossCountdownRemaining: TimeInterval = 45.0
    private var enemySpawnTimer: TimeInterval = 1.1
    private var radarSyncTimer: TimeInterval = 0
    private var bossTriggered: Bool = false
    private var bossSpawned: Bool = false
    private var isMatchEnded: Bool = false
    private var isBattlePaused: Bool = false

    private var currentScore: Int = 0
    private var currentBombs: Int = 2
    private var enemiesDestroyedCount: Int = 0

    // MARK: - Initialization

    init(stage: StageMapData, hudState: GameHUDState) {
        self.stageData = stage
        self.hudState = hudState
        super.init(size: CGSize(width: 430, height: 932))
        // Full-screen edge-to-edge battlefield (zero black letterboxing on iPhone & iPad)
        self.scaleMode = .resizeFill
        self.backgroundColor = UIColor(red: 54 / 255, green: 50 / 255, blue: 42 / 255, alpha: 1.0)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMove(to view: SKView) {
        super.didMove(to: view)
        physicsWorld.gravity = .zero
        physicsWorld.contactDelegate = self

        setupSceneGraph()
        updateCameraZoom(for: view.bounds.size)
        startNewMission()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        updateCameraZoom(for: size)
    }

    private func setupSceneGraph() {
        removeAllChildren()
        worldNode.removeAllChildren()
        groundLayer.removeAllChildren()
        physicsLayer.removeAllChildren()
        actorLayer.removeAllChildren()
        fxLayer.removeAllChildren()

        addChild(worldNode)
        worldNode.addChild(groundLayer)
        worldNode.addChild(physicsLayer)
        worldNode.addChild(actorLayer)
        worldNode.addChild(fxLayer)

        addChild(battleCamera)
        self.camera = battleCamera
    }

    /// Dynamically scales camera FOV so iPhone 16+ and iPad (portrait/landscape) both frame an ideal tactical view.
    private func updateCameraZoom(for viewportSize: CGSize) {
        let shortSide = max(320, min(viewportSize.width, viewportSize.height))
        let desiredShortWorldSpan: CGFloat = shortSide >= 700 ? 840.0 : 620.0
        let zoomScale = desiredShortWorldSpan / shortSide
        battleCamera.setScale(min(1.85, max(0.88, zoomScale)))
    }

    // MARK: - Public Controls (SwiftUI / UIKit Bridge)

    func setJoystickVector(_ vector: CGVector) {
        joystickVector = vector
    }

    func setFireHeld(_ held: Bool) {
        isFiringHeld = held
        if held && !isBattlePaused && !isMatchEnded {
            attemptPlayerFire()
        }
    }

    func triggerTacticalBomb() {
        guard !isBattlePaused, !isMatchEnded, currentBombs > 0, let player = playerTank else { return }
        currentBombs -= 1

        SoundEngine.shared.play(.bombShockwave, volume: 1.0)
        Task { @MainActor in
            HapticManager.shared.bombBlast()
            self.hudState?.bombs = self.currentBombs
        }

        EffectsFactory.spawnBombShockwave(at: player.position, worldSize: worldSize, in: fxLayer)
        triggerCameraShake(intensity: 20, duration: 0.55)

        // 1. Purge all hostile projectiles across the battlefield
        actorLayer.enumerateChildNodes(withName: "enemy_bullet") { node, _ in
            EffectsFactory.spawnSparks(at: node.position, in: self.fxLayer)
            node.removeFromParent()
        }

        // 2. Obliterate all regular enemy units on screen / nearby
        let snapshot = enemies
        for enemy in snapshot {
            destroyEnemy(enemy, allowDrop: true)
        }

        // 3. Heavy shockwave blast against Boss if active
        if let boss = bossNode, !boss.isEntering {
            let blastDamage = 175
            EffectsFactory.spawnExplosion(at: boss.position, in: fxLayer, scale: 1.75)
            EffectsFactory.spawnFloatingText("-\(blastDamage) BLAST", at: CGPoint(x: boss.position.x, y: boss.position.y + 62), color: .orange, in: fxLayer)
            let defeated = boss.takeDamage(blastDamage)
            let hpNow = boss.health
            Task { @MainActor in
                self.hudState?.bossHealth = hpNow
            }
            if defeated {
                triggerBossDefeatedSequence(boss)
            }
        }
    }

    func setPaused(_ paused: Bool) {
        isBattlePaused = paused
        worldNode.isPaused = paused
        physicsWorld.speed = paused ? 0.0 : 1.0
        Task { @MainActor in
            if !self.isMatchEnded {
                self.hudState?.outcome = paused ? .paused : .playing
            }
        }
    }

    func setDebugOverlay(enabled: Bool) {
        view?.showsPhysics = enabled
        view?.showsFPS = enabled
        view?.showsNodeCount = enabled
    }

    func restartMission() {
        stageData = MapLoader.shared.loadStage(named: "stage_1_1")
        startNewMission()
    }

    // MARK: - Mission Setup

    private func startNewMission() {
        groundLayer.removeAllChildren()
        physicsLayer.removeAllChildren()
        actorLayer.removeAllChildren()
        fxLayer.removeAllChildren()

        worldNode.speed = 1.0
        worldNode.isPaused = false
        physicsWorld.speed = 1.0

        bushes.removeAll()
        enemies.removeAll()
        pickups.removeAll()
        bossNode = nil
        hqNode = nil

        lastUpdateTime = 0
        matchElapsed = 0
        bossCountdownRemaining = stageData.bossTriggerSeconds
        enemySpawnTimer = 1.0
        radarSyncTimer = 0
        bossTriggered = false
        bossSpawned = false
        isMatchEnded = false
        isBattlePaused = false
        joystickVector = .zero
        isFiringHeld = false
        shakeIntensity = 0
        cameraShakeOffset = .zero

        currentScore = 0
        currentBombs = stageData.playerConfig.initialBombs
        enemiesDestroyedCount = 0

        // World boundary physics edge loop
        let borderNode = SKNode()
        let borderBody = SKPhysicsBody(edgeLoopFrom: CGRect(origin: .zero, size: worldSize))
        borderBody.friction = 0
        borderBody.restitution = 0
        borderBody.categoryBitMask = PhysicsCategory.worldBorder
        borderBody.collisionBitMask = PhysicsCategory.player | PhysicsCategory.enemy | PhysicsCategory.boss
        borderBody.contactTestBitMask = PhysicsCategory.playerBullet | PhysicsCategory.enemyBullet
        borderNode.physicsBody = borderBody
        physicsLayer.addChild(borderNode)

        // Build urban crossroads, zebra crosswalks, shimmering canal, 3 concrete bridges & craters
        IsometricEnvironmentBuilder.buildGroundAndRoads(
            stage: stageData,
            groundLayer: groundLayer,
            physicsLayer: physicsLayer
        )

        // Build 2.5D vertical structures (ruined red-brick buildings, sandbags, steel hedgehogs, bushes)
        buildStructures()

        // Allied Command HQ Bunker with rotating radar dish
        let hq = CommandHQNode(position: stageData.hqPosition.cgPoint)
        actorLayer.addChild(hq)
        self.hqNode = hq

        // Spawn Player Option 02 Desert Light Assault Tank
        spawnPlayerTank()
        if let p = playerTank {
            battleCamera.position = clampedCameraTarget(for: p.position)
        }

        // Opening enemy scouts deploying across northern bridges
        if let s0 = stageData.enemySpawns.first {
            spawnEnemy(at: s0.cgPoint, forcedType: .scout)
        }
        if stageData.enemySpawns.count > 2 {
            spawnEnemy(at: stageData.enemySpawns[2].cgPoint, forcedType: .scout)
        }

        let stageSnap = stageData
        Task { @MainActor in
            self.hudState?.reset(from: stageSnap)
        }
        syncRadarToHUD()
    }

    private func buildStructures() {
        for item in stageData.structures {
            let pt = CGPoint(x: item.x, y: item.y)
            switch item.type {
            case "brick_ruin":
                let ruin = DestructibleStructureNode(kind: .brickRuin, position: pt, hp: item.hp)
                actorLayer.addChild(ruin)
            case "sandbag":
                let bag = DestructibleStructureNode(kind: .sandbag, position: pt, hp: item.hp)
                actorLayer.addChild(bag)
            case "hedgehog":
                let hedge = SteelHedgehogNode(position: pt)
                actorLayer.addChild(hedge)
            case "bush":
                let bush = IsoBushNode(position: pt)
                actorLayer.addChild(bush)
                bushes.append(bush)
            default:
                break
            }
        }
    }

    private func spawnPlayerTank() {
        let cfg = stageData.playerConfig
        let tank = IsoTankNode(
            isPlayer: true,
            archetype: nil,
            assetPrefix: cfg.vehicleAsset,
            size: CGSize(width: 92, height: 92),
            collisionRadius: 23,
            health: cfg.initialArmor,
            maxHealth: cfg.initialArmor,
            moveSpeed: CGFloat(cfg.moveSpeed),
            fireCooldown: cfg.fireCooldown,
            bulletSpeed: CGFloat(cfg.bulletSpeed),
            bulletDamage: cfg.bulletDamage,
            scoreValue: 0
        )
        tank.position = stageData.playerSpawn.cgPoint
        tank.hullAngle = .pi / 2
        tank.turretAngle = .pi / 2
        tank.invulnerableTimer = 1.6
        tank.zPosition = IsoAngleMath.dynamicZ(forY: tank.position.y)
        actorLayer.addChild(tank)
        self.playerTank = tank

        EffectsFactory.spawnDeploymentFlash(at: tank.position, in: fxLayer)
    }

    // MARK: - Frame Update Loop

    override func update(_ currentTime: TimeInterval) {
        if lastUpdateTime == 0 {
            lastUpdateTime = currentTime
            return
        }
        let dt = min(1.0 / 20.0, max(0, currentTime - lastUpdateTime))
        lastUpdateTime = currentTime

        guard !isBattlePaused, !isMatchEnded else { return }

        matchElapsed += dt

        updatePlayer(dt: dt)
        updateWaveAndBossCountdown(dt: dt)
        updateEnemies(dt: dt)
        updateBoss(dt: dt)
        updateDynamicZOrderAndBushes()
        updateSmoothCamera(dt: dt)
        cleanupOutOfBoundsProjectiles()

        radarSyncTimer += dt
        if radarSyncTimer >= 0.08 {
            radarSyncTimer = 0
            syncRadarToHUD()
        }
    }

    // MARK: - 360° Free Player Control, Independent Turret Tracking & Tread Marks

    private func updatePlayer(dt: TimeInterval) {
        guard let player = playerTank else { return }
        player.fireTimer = max(0, player.fireTimer - dt)
        player.invulnerableTimer = max(0, player.invulnerableTimer - dt)

        let mag = min(1.0, hypot(joystickVector.dx, joystickVector.dy))
        if mag > 0.08 {
            let desiredAngle = atan2(joystickVector.dy, joystickVector.dx)
            let speed = player.moveSpeed * mag
            player.physicsBody?.velocity = CGVector(dx: cos(desiredAngle) * speed, dy: sin(desiredAngle) * speed)

            // Smooth hull turn toward driving direction
            let delta = IsoAngleMath.shortestAngleDelta(from: player.hullAngle, to: desiredAngle)
            player.hullAngle += delta * min(1.0, CGFloat(dt) * 14.0)

            // Stamp persistent fading tread marks behind moving tracks
            player.treadDistanceAccum += speed * CGFloat(dt)
            if player.treadDistanceAccum >= 18.0 {
                player.treadDistanceAccum = 0
                EffectsFactory.spawnTreadMarks(at: player.position, angle: player.hullAngle, trackHalfSpan: 13.0, in: groundLayer)
            }
        } else {
            player.physicsBody?.velocity = .zero
        }

        // Independent Turret Aiming: subtle smart-lead toward closest hostile inside forward 48° arc, else aligns smoothly with hull
        let targetTurretAngle = preferredPlayerTurretAngle(for: player)
        let turretDelta = IsoAngleMath.shortestAngleDelta(from: player.turretAngle, to: targetTurretAngle)
        player.turretAngle += turretDelta * min(1.0, CGFloat(dt) * 16.0)

        if isFiringHeld && player.fireTimer <= 0 {
            attemptPlayerFire()
        }
    }

    private func preferredPlayerTurretAngle(for player: IsoTankNode) -> CGFloat {
        let baseAngle = player.hullAngle
        let maxAssistRange: CGFloat = 430.0
        let maxAssistCone: CGFloat = 0.72 // ~41 degrees each side

        var bestAngle: CGFloat?
        var bestScore: CGFloat = .greatestFiniteMagnitude

        var candidates: [CGPoint] = enemies.map { $0.position }
        if let boss = bossNode, !boss.isEntering {
            candidates.append(boss.position)
        }

        for targetPos in candidates {
            let dx = targetPos.x - player.position.x
            let dy = targetPos.y - player.position.y
            let dist = hypot(dx, dy)
            guard dist > 10 && dist <= maxAssistRange else { continue }
            let ang = atan2(dy, dx)
            let diff = abs(IsoAngleMath.shortestAngleDelta(from: baseAngle, to: ang))
            if diff <= maxAssistCone {
                let score = dist + diff * 180.0
                if score < bestScore {
                    bestScore = score
                    bestAngle = ang
                }
            }
        }
        return bestAngle ?? baseAngle
    }

    private func attemptPlayerFire() {
        guard let player = playerTank, player.fireTimer <= 0 else { return }
        player.fireTimer = player.fireCooldown

        let aim = player.turretAngle
        let muzzle = player.nextMuzzleWorldPosition()
        let velocity = CGVector(dx: cos(aim) * player.bulletSpeed, dy: sin(aim) * player.bulletSpeed)

        let bullet = ProjectileNode(
            isPlayerOwned: true,
            isHeavyShell: false,
            damage: player.bulletDamage,
            velocity: velocity,
            startPosition: muzzle
        )
        actorLayer.addChild(bullet)

        EffectsFactory.spawnMuzzleFlash(at: muzzle, aimAngle: aim, in: fxLayer, scale: 0.95)
        EffectsFactory.spawnShellCasing(at: player.shellEjectionPosition(), aimAngle: aim, in: fxLayer)
        player.playTurretRecoil()
        SoundEngine.shared.play(.playerFire, volume: 0.74)
        Task { @MainActor in
            HapticManager.shared.fire()
        }
    }

    // MARK: - Smooth Camera Follow & Shake

    private func updateSmoothCamera(dt: TimeInterval) {
        guard let player = playerTank else { return }

        // Subtle tactical look-ahead in travel direction
        let lookAhead = CGPoint(
            x: player.position.x + joystickVector.dx * 54.0,
            y: player.position.y + joystickVector.dy * 42.0
        )
        let target = clampedCameraTarget(for: lookAhead)

        let smooth = min(1.0, CGFloat(dt) * 6.5)
        let baseX = battleCamera.position.x - cameraShakeOffset.x
        let baseY = battleCamera.position.y - cameraShakeOffset.y
        let nextX = baseX + (target.x - baseX) * smooth
        let nextY = baseY + (target.y - baseY) * smooth

        // Decay screen shake smoothly
        if shakeElapsed < shakeDuration && shakeIntensity > 0.2 {
            shakeElapsed += dt
            let remain = CGFloat(max(0, 1.0 - shakeElapsed / max(0.01, shakeDuration)))
            cameraShakeOffset = CGPoint(
                x: CGFloat.random(in: -shakeIntensity...shakeIntensity) * remain,
                y: CGFloat.random(in: -shakeIntensity...shakeIntensity) * remain
            )
        } else {
            cameraShakeOffset = .zero
            shakeIntensity = 0
        }

        battleCamera.position = CGPoint(x: nextX + cameraShakeOffset.x, y: nextY + cameraShakeOffset.y)
    }

    private func clampedCameraTarget(for desired: CGPoint) -> CGPoint {
        let halfVisW = size.width * 0.5 * battleCamera.xScale
        let halfVisH = size.height * 0.5 * battleCamera.yScale
        let pad: CGFloat = 110.0

        let minX = min(worldSize.width * 0.5, halfVisW - pad)
        let maxX = max(worldSize.width * 0.5, worldSize.width - halfVisW + pad)
        let minY = min(worldSize.height * 0.5, halfVisH - pad)
        let maxY = max(worldSize.height * 0.5, worldSize.height - halfVisH + pad)

        return CGPoint(
            x: min(maxX, max(minX, desired.x)),
            y: min(maxY, max(minY, desired.y))
        )
    }

    private func triggerCameraShake(intensity: CGFloat, duration: TimeInterval) {
        shakeIntensity = max(shakeIntensity, intensity)
        shakeDuration = max(shakeDuration, duration)
        shakeElapsed = 0
    }

    // MARK: - Phase 1 Waves & Phase 2 45-Second Boss Breach

    private func updateWaveAndBossCountdown(dt: TimeInterval) {
        if !bossTriggered {
            bossCountdownRemaining = max(0, bossCountdownRemaining - dt)

            if bossCountdownRemaining <= 0 {
                triggerBossIncomingSequence()
                return
            }

            enemySpawnTimer -= dt
            if enemySpawnTimer <= 0 && enemies.count < stageData.waveConfig.maxConcurrentEnemies {
                if let spawnPoint = pickAvailableEnemySpawn() {
                    let isScout = Double.random(in: 0...1) < stageData.waveConfig.scoutRatio
                    spawnEnemy(at: spawnPoint, forcedType: isScout ? .scout : .medium)
                }
                let progress = 1.0 - (bossCountdownRemaining / max(1.0, stageData.bossTriggerSeconds))
                let interval = stageData.waveConfig.spawnIntervalSeconds -
                    (stageData.waveConfig.spawnIntervalSeconds - stageData.waveConfig.minSpawnIntervalSeconds) * progress
                enemySpawnTimer = max(stageData.waveConfig.minSpawnIntervalSeconds, interval)
            }
        }
    }

    private func pickAvailableEnemySpawn() -> CGPoint? {
        for sp in stageData.enemySpawns.shuffled() {
            let pt = sp.cgPoint
            let crowded = enemies.contains { hypot($0.position.x - pt.x, $0.position.y - pt.y) < 95 }
            if !crowded { return pt }
        }
        return nil
    }

    private func spawnEnemy(at point: CGPoint, forcedType: EnemyArchetype) {
        let cfg = (forcedType == .scout) ? stageData.waveConfig.enemies.scout : stageData.waveConfig.enemies.medium
        let size = (forcedType == .scout) ? CGSize(width: 84, height: 84) : CGSize(width: 96, height: 96)
        let radius: CGFloat = (forcedType == .scout) ? 21 : 25

        let enemy = IsoTankNode(
            isPlayer: false,
            archetype: forcedType,
            assetPrefix: cfg.asset,
            size: size,
            collisionRadius: radius,
            health: cfg.maxHealth,
            maxHealth: cfg.maxHealth,
            moveSpeed: CGFloat(cfg.moveSpeed),
            fireCooldown: cfg.fireCooldown,
            bulletSpeed: CGFloat(cfg.bulletSpeed),
            bulletDamage: cfg.bulletDamage,
            scoreValue: cfg.scoreValue
        )
        enemy.position = point
        enemy.hullAngle = -.pi / 2
        enemy.aiMoveAngle = -.pi / 2
        enemy.fireTimer = Double.random(in: 0.9...1.8)
        enemy.aiDecisionTimer = Double.random(in: 0.4...1.0)
        enemy.zPosition = IsoAngleMath.dynamicZ(forY: point.y)
        actorLayer.addChild(enemy)
        enemies.append(enemy)

        EffectsFactory.spawnDeploymentFlash(at: point, in: fxLayer)
    }

    // MARK: - Bridge-Aware Free-Roaming Enemy AI

    private func updateEnemies(dt: TimeInterval) {
        let canalY = CGFloat(stageData.canal.centerY)

        for enemy in enemies {
            enemy.fireTimer -= dt
            enemy.aiDecisionTimer -= dt

            if enemy.aiDecisionTimer <= 0 {
                enemy.aiMoveAngle = computeEnemySteeringAngle(for: enemy, canalY: canalY)
                enemy.aiDecisionTimer = Double.random(in: 0.75...1.6)
            }

            let speed = enemy.moveSpeed
            enemy.physicsBody?.velocity = CGVector(dx: cos(enemy.aiMoveAngle) * speed, dy: sin(enemy.aiMoveAngle) * speed)

            let delta = IsoAngleMath.shortestAngleDelta(from: enemy.hullAngle, to: enemy.aiMoveAngle)
            enemy.hullAngle += delta * min(1.0, CGFloat(dt) * 8.0)

            enemy.treadDistanceAccum += speed * CGFloat(dt)
            if enemy.treadDistanceAccum >= 26.0 {
                enemy.treadDistanceAccum = 0
                EffectsFactory.spawnTreadMarks(at: enemy.position, angle: enemy.hullAngle, trackHalfSpan: 11.0, in: groundLayer)
            }

            if enemy.fireTimer <= 0 {
                fireEnemyShell(from: enemy)
                enemy.fireTimer = enemy.fireCooldown * Double.random(in: 0.85...1.25)
            }
        }
    }

    private func computeEnemySteeringAngle(for enemy: IsoTankNode, canalY: CGFloat) -> CGFloat {
        // If still north of the canal, steer cleanly across the nearest concrete bridge!
        if enemy.position.y > canalY + 28 {
            if let nearestBridge = stageData.canal.bridges.min(by: {
                abs(CGFloat($0.x) - enemy.position.x) < abs(CGFloat($1.x) - enemy.position.x)
            }) {
                let bridgeEntry = CGPoint(x: CGFloat(nearestBridge.x), y: canalY - 68)
                let dx = bridgeEntry.x - enemy.position.x
                let dy = bridgeEntry.y - enemy.position.y
                return atan2(dy, dx) + CGFloat.random(in: -0.14...0.14)
            }
        }

        // South of canal: engage Player or flank toward Command HQ
        let targetPoint: CGPoint
        if let player = playerTank, Double.random(in: 0...1) < 0.72 {
            targetPoint = player.position
        } else if let hq = hqNode {
            targetPoint = hq.position
        } else {
            targetPoint = CGPoint(x: worldSize.width * 0.5, y: 300)
        }

        let dx = targetPoint.x - enemy.position.x
        let dy = targetPoint.y - enemy.position.y
        let dist = hypot(dx, dy)
        let direct = atan2(dy, dx)

        // Strafe slightly when close to player instead of ramming head-on
        if dist < 210 {
            return direct + (Bool.random() ? 0.85 : -0.85)
        }
        return direct + CGFloat.random(in: -0.35...0.35)
    }

    private func fireEnemyShell(from enemy: IsoTankNode) {
        let targetPos: CGPoint
        if let player = playerTank, hypot(player.position.x - enemy.position.x, player.position.y - enemy.position.y) < 580 {
            targetPos = player.position
        } else if let hq = hqNode, hypot(hq.position.x - enemy.position.x, hq.position.y - enemy.position.y) < 520 {
            targetPos = hq.position
        } else {
            return
        }

        let aim = atan2(targetPos.y - enemy.position.y, targetPos.x - enemy.position.x)
        enemy.hullAngle = aim
        let muzzle = enemy.nextMuzzleWorldPosition()
        let velocity = CGVector(dx: cos(aim) * enemy.bulletSpeed, dy: sin(aim) * enemy.bulletSpeed)

        let bullet = ProjectileNode(
            isPlayerOwned: false,
            isHeavyShell: false,
            damage: enemy.bulletDamage,
            velocity: velocity,
            startPosition: muzzle
        )
        actorLayer.addChild(bullet)

        EffectsFactory.spawnMuzzleFlash(at: muzzle, aimAngle: aim, in: fxLayer, scale: 0.76)
        SoundEngine.shared.play(.enemyFire, volume: 0.42)
    }

    // MARK: - Phase 2: IRON BEHEMOTH Boss Breach Across Central Bridge

    private func triggerBossIncomingSequence() {
        bossTriggered = true
        SoundEngine.shared.play(.bossWarning, volume: 0.95)
        triggerCameraShake(intensity: 10, duration: 0.75)

        Task { @MainActor in
            HapticManager.shared.bossWarning()
            self.hudState?.bossCountdown = 0
            self.hudState?.isBossWarningActive = true
        }

        run(SKAction.sequence([
            SKAction.wait(forDuration: 0.85),
            SKAction.run { SoundEngine.shared.play(.bossWarning, volume: 0.9) },
            SKAction.wait(forDuration: 1.45),
            SKAction.run { [weak self] in
                self?.spawnIronBehemoth()
            }
        ]))
    }

    private func spawnIronBehemoth() {
        guard !bossSpawned, !isMatchEnded else { return }
        bossSpawned = true

        let boss = IsoBossNode(config: stageData.bossConfig)
        boss.position = CGPoint(x: stageData.bossSpawn.x, y: stageData.bossSpawn.y + 80)
        boss.headingAngle = -.pi / 2
        boss.zPosition = IsoAngleMath.dynamicZ(forY: boss.position.y)
        actorLayer.addChild(boss)
        self.bossNode = boss

        Task { @MainActor in
            self.hudState?.isBossWarningActive = false
            self.hudState?.isBossActive = true
            self.hudState?.bossHealth = boss.health
            self.hudState?.bossMaxHealth = boss.maxHealth
        }

        // Roll across the Central Reinforced Concrete Bridge into the northern Crossroads approach!
        let arrivalPoint = CGPoint(x: stageData.roads.intersectionCenter.x, y: stageData.canal.centerY - 140)
        let rumbleIn = SKAction.move(to: arrivalPoint, duration: 2.3)
        rumbleIn.timingMode = .easeOut
        boss.run(SKAction.sequence([
            rumbleIn,
            SKAction.run { [weak boss, weak self] in
                boss?.isEntering = false
                self?.triggerCameraShake(intensity: 12, duration: 0.35)
            }
        ]))
    }

    private func updateBoss(dt: TimeInterval) {
        guard let boss = bossNode else { return }

        // Stamp colossal twin tread tracks as Boss rumbles forward
        if boss.isEntering {
            boss.treadDistanceAccum += 120 * CGFloat(dt)
            if boss.treadDistanceAccum >= 22 {
                boss.treadDistanceAccum = 0
                EffectsFactory.spawnTreadMarks(at: boss.position, angle: -.pi / 2, trackHalfSpan: 34, in: groundLayer)
            }
            return
        }

        // Armored horizontal patrol across the northern Crossroads plaza
        let patrolSpeed = CGFloat(boss.config.moveSpeed)
        let minX: CGFloat = 460
        let maxX: CGFloat = 1140

        if !boss.isChargingHeavy {
            boss.position.x += boss.patrolDirection * patrolSpeed * CGFloat(dt)
            if boss.position.x <= minX {
                boss.position.x = minX
                boss.patrolDirection = 1.0
            } else if boss.position.x >= maxX {
                boss.position.x = maxX
                boss.patrolDirection = -1.0
            }
            boss.treadDistanceAccum += patrolSpeed * CGFloat(dt)
            if boss.treadDistanceAccum >= 24 {
                boss.treadDistanceAccum = 0
                EffectsFactory.spawnTreadMarks(at: boss.position, angle: boss.patrolDirection > 0 ? 0 : .pi, trackHalfSpan: 32, in: groundLayer)
            }
        }

        // Smoothly angle Boss hull/turrets toward Player
        if let player = playerTank {
            let aim = atan2(player.position.y - boss.position.y, player.position.x - boss.position.x)
            let delta = IsoAngleMath.shortestAngleDelta(from: boss.headingAngle, to: aim)
            boss.headingAngle += delta * min(1.0, CGFloat(dt) * 3.5)
        }

        // Progressive damage VFX (sparks <65%, black smoke plumes <35%)
        let hpFrac = boss.healthFraction
        if hpFrac < 0.65 {
            boss.damageSmokeTimer -= dt
            let interval: TimeInterval = hpFrac < 0.35 ? 0.13 : 0.30
            if boss.damageSmokeTimer <= 0 {
                boss.damageSmokeTimer = interval
                let ox = CGFloat.random(in: -48...48)
                let oy = CGFloat.random(in: -30...34)
                let pt = CGPoint(x: boss.position.x + ox, y: boss.position.y + oy)
                EffectsFactory.spawnSparks(at: pt, in: fxLayer)
                if hpFrac < 0.35 {
                    EffectsFactory.spawnDamageSmoke(at: pt, in: fxLayer)
                }
            }
        }

        // Attack Mode 2: Charged Main Siege Cannon
        if boss.isChargingHeavy {
            boss.heavyChargeElapsed += dt
            if let player = playerTank {
                boss.updateHeavyAimLine(targetPoint: player.position)
            }
            if boss.heavyChargeElapsed >= boss.config.heavyChargeDuration {
                fireBossHeavyCannon(boss)
            }
            return
        }

        boss.spreadTimer -= dt
        boss.heavyTimer -= dt

        if boss.heavyTimer <= 0 {
            let target = playerTank?.position ?? stageData.hqPosition.cgPoint
            boss.beginHeavyCharge(targetPoint: target, in: fxLayer)
            SoundEngine.shared.play(.bossCharge, volume: 0.88)
            boss.heavyTimer = boss.config.heavyCooldown
            return
        }

        // Attack Mode 1: 3-Way Fan Spread Autocannons
        if boss.spreadTimer <= 0 {
            fireBossFanSpread(boss)
            boss.spreadTimer = boss.config.spreadCooldown
        }
    }

    private func fireBossFanSpread(_ boss: IsoBossNode) {
        let speed: CGFloat = 390.0
        let target = playerTank?.position ?? stageData.hqPosition.cgPoint
        let aim = atan2(target.y - boss.position.y, target.x - boss.position.x)

        let shots: [(CGPoint, CGFloat)] = [
            (boss.leftCannonMuzzleWorldPos, aim - 0.32),
            (boss.mainCannonMuzzleWorldPos, aim),
            (boss.rightCannonMuzzleWorldPos, aim + 0.32)
        ]

        for (muzzle, angle) in shots {
            let vel = CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed)
            let shell = ProjectileNode(
                isPlayerOwned: false,
                isHeavyShell: false,
                damage: boss.config.spreadBulletDamage,
                velocity: vel,
                startPosition: muzzle
            )
            actorLayer.addChild(shell)
            EffectsFactory.spawnMuzzleFlash(at: muzzle, aimAngle: angle, in: fxLayer, scale: 1.05)
        }
        SoundEngine.shared.play(.enemyFire, volume: 0.80)
    }

    private func fireBossHeavyCannon(_ boss: IsoBossNode) {
        boss.endHeavyCharge()
        let origin = boss.mainCannonMuzzleWorldPos
        let target = playerTank?.position ?? stageData.hqPosition.cgPoint
        let aim = atan2(target.y - origin.y, target.x - origin.x)
        let heavySpeed: CGFloat = 480.0
        let vel = CGVector(dx: cos(aim) * heavySpeed, dy: sin(aim) * heavySpeed)

        let heavyShell = ProjectileNode(
            isPlayerOwned: false,
            isHeavyShell: true,
            damage: boss.config.heavyBulletDamage,
            velocity: vel,
            startPosition: origin
        )
        actorLayer.addChild(heavyShell)
        EffectsFactory.spawnMuzzleFlash(at: origin, aimAngle: aim, in: fxLayer, scale: 1.9)
        triggerCameraShake(intensity: 8, duration: 0.25)
        SoundEngine.shared.play(.explosionSmall, volume: 0.90)
    }

    // MARK: - Dynamic 2.5D Y-Sorted Z-Order & Bush Shrouding

    private func updateDynamicZOrderAndBushes() {
        var vehiclePoints: [CGPoint] = []
        if let p = playerTank {
            p.zPosition = IsoAngleMath.dynamicZ(forY: p.position.y)
            vehiclePoints.append(p.position)
        }
        for e in enemies {
            e.zPosition = IsoAngleMath.dynamicZ(forY: e.position.y)
            vehiclePoints.append(e.position)
        }
        if let b = bossNode {
            b.zPosition = IsoAngleMath.dynamicZ(forY: b.position.y, bias: 10)
            vehiclePoints.append(b.position)
        }
        for pk in pickups {
            pk.zPosition = IsoAngleMath.dynamicZ(forY: pk.position.y, bias: -4)
        }

        for bush in bushes {
            let inside = vehiclePoints.contains {
                hypot($0.x - bush.position.x, $0.y - bush.position.y) < 56.0
            }
            bush.setVehicleInside(inside)
        }
    }

    // MARK: - Continuous Physics Contacts

    func didBegin(_ contact: SKPhysicsContact) {
        guard !isMatchEnded else { return }
        let a = contact.bodyA
        let b = contact.bodyB
        let sorted: (SKPhysicsBody, SKPhysicsBody) = a.categoryBitMask < b.categoryBitMask ? (a, b) : (b, a)
        let maskA = sorted.0.categoryBitMask
        let maskB = sorted.1.categoryBitMask

        if maskA == PhysicsCategory.player && maskB == PhysicsCategory.pickup {
            if let pickup = sorted.1.node as? PickupNode {
                handlePickupCollection(pickup)
            }
            return
        }

        if maskA == PhysicsCategory.playerBullet && maskB == PhysicsCategory.enemyBullet {
            if let pb = sorted.0.node as? ProjectileNode,
               let eb = sorted.1.node as? ProjectileNode,
               !eb.isHeavyShell,
               pb.consumeHit(), eb.consumeHit() {
                EffectsFactory.spawnSparks(at: contact.contactPoint, in: fxLayer)
                pb.removeFromParent()
                eb.removeFromParent()
            }
            return
        }

        if maskA == PhysicsCategory.playerBullet, let bullet = sorted.0.node as? ProjectileNode {
            handleBulletImpact(bullet, targetBody: sorted.1, point: contact.contactPoint)
            return
        }
        if maskB == PhysicsCategory.playerBullet, let bullet = sorted.1.node as? ProjectileNode {
            handleBulletImpact(bullet, targetBody: sorted.0, point: contact.contactPoint)
            return
        }
        if maskA == PhysicsCategory.enemyBullet, let bullet = sorted.0.node as? ProjectileNode {
            handleBulletImpact(bullet, targetBody: sorted.1, point: contact.contactPoint)
            return
        }
        if maskB == PhysicsCategory.enemyBullet, let bullet = sorted.1.node as? ProjectileNode {
            handleBulletImpact(bullet, targetBody: sorted.0, point: contact.contactPoint)
            return
        }
    }

    private func handleBulletImpact(_ bullet: ProjectileNode, targetBody: SKPhysicsBody, point: CGPoint) {
        guard bullet.consumeHit() else { return }

        switch targetBody.categoryBitMask {
        case PhysicsCategory.worldBorder:
            EffectsFactory.spawnSparks(at: point, in: fxLayer)
            bullet.removeFromParent()

        case PhysicsCategory.steel:
            EffectsFactory.spawnSparks(at: point, in: fxLayer, color: .white)
            SoundEngine.shared.play(.ricochet, volume: bullet.isPlayerOwned ? 0.65 : 0.35)
            bullet.removeFromParent()

        case PhysicsCategory.brick, PhysicsCategory.sandbag:
            if let structure = targetBody.node as? DestructibleStructureNode {
                let dmg = bullet.isHeavyShell ? 3 : 1
                let collapsed = structure.applyDamage(dmg)
                SoundEngine.shared.play(.brickHit, volume: 0.58)
                if collapsed {
                    EffectsFactory.spawnExplosion(at: structure.position, in: fxLayer, scale: 0.85)
                } else {
                    EffectsFactory.spawnSparks(at: point, in: fxLayer, color: UIColor(red: 0.86, green: 0.48, blue: 0.28, alpha: 1.0))
                }
            }
            bullet.removeFromParent()

        case PhysicsCategory.enemy:
            guard bullet.isPlayerOwned, let enemy = targetBody.node as? IsoTankNode else {
                bullet.removeFromParent()
                return
            }
            bullet.removeFromParent()
            EffectsFactory.spawnSparks(at: point, in: fxLayer)
            if enemy.takeDamage(bullet.damage) {
                destroyEnemy(enemy, allowDrop: true)
            } else {
                SoundEngine.shared.play(.brickHit, volume: 0.50)
            }

        case PhysicsCategory.boss:
            guard bullet.isPlayerOwned, let boss = targetBody.node as? IsoBossNode else {
                bullet.removeFromParent()
                return
            }
            bullet.removeFromParent()
            EffectsFactory.spawnSparks(at: point, in: fxLayer)
            if boss.isEntering {
                SoundEngine.shared.play(.ricochet, volume: 0.5)
                return
            }
            let defeated = boss.takeDamage(bullet.damage)
            let hpNow = boss.health
            Task { @MainActor in
                self.hudState?.bossHealth = hpNow
            }
            if defeated {
                triggerBossDefeatedSequence(boss)
            } else {
                SoundEngine.shared.play(.brickHit, volume: 0.48)
            }

        case PhysicsCategory.player:
            guard !bullet.isPlayerOwned, let player = targetBody.node as? IsoTankNode else {
                bullet.removeFromParent()
                return
            }
            bullet.removeFromParent()
            let destroyed = player.takeDamage(bullet.damage)
            EffectsFactory.spawnExplosion(at: point, in: fxLayer, scale: bullet.isHeavyShell ? 1.2 : 0.7)
            triggerCameraShake(intensity: bullet.isHeavyShell ? 11 : 5.5, duration: 0.20)
            SoundEngine.shared.play(.explosionSmall, volume: 0.72)

            let hpNow = player.health
            Task { @MainActor in
                HapticManager.shared.hit()
                self.hudState?.armor = hpNow
            }
            if destroyed {
                triggerDefeat(reason: "VEHICLE DESTROYED", explosionPoint: player.position)
            }

        case PhysicsCategory.hq:
            bullet.removeFromParent()
            if !bullet.isPlayerOwned, let hq = hqNode, !hq.isDestroyed {
                hq.markDestroyed()
                triggerDefeat(reason: "COMMAND HQ DESTROYED", explosionPoint: hq.position)
            } else {
                EffectsFactory.spawnSparks(at: point, in: fxLayer, color: .yellow)
                SoundEngine.shared.play(.ricochet, volume: 0.45)
            }

        default:
            bullet.removeFromParent()
        }
    }

    // MARK: - Enemy Destruction & Supply Drops

    private func destroyEnemy(_ enemy: IsoTankNode, allowDrop: Bool) {
        guard let idx = enemies.firstIndex(where: { $0 === enemy }) else { return }
        enemies.remove(at: idx)

        let pos = enemy.position
        let pts = enemy.scoreValue
        enemy.removeFromParent()

        currentScore += pts
        enemiesDestroyedCount += 1

        EffectsFactory.spawnExplosion(at: pos, in: fxLayer, scale: 1.15)
        EffectsFactory.spawnFloatingText("+\(pts)", at: CGPoint(x: pos.x, y: pos.y + 22), color: UIColor(red: 1.0, green: 0.88, blue: 0.42, alpha: 1.0), in: fxLayer)
        SoundEngine.shared.play(.explosionSmall, volume: 0.82)

        let scoreSnap = currentScore
        let killsSnap = enemiesDestroyedCount
        Task { @MainActor in
            self.hudState?.score = scoreSnap
            self.hudState?.enemiesDestroyed = killsSnap
        }

        if allowDrop {
            rollSupplyDrop(at: pos)
        }
    }

    private func rollSupplyDrop(at point: CGPoint) {
        let roll = Double.random(in: 0...1)
        let hpChance = stageData.waveConfig.hpKitDropChance
        let bombChance = stageData.waveConfig.bombCrateDropChance

        let dropType: PickupType?
        if roll < hpChance {
            dropType = .hpKit
        } else if roll < hpChance + bombChance {
            dropType = .bombCrate
        } else {
            dropType = nil
        }

        if let type = dropType {
            let pickup = PickupNode(type: type, position: point)
            actorLayer.addChild(pickup)
            pickups.append(pickup)
        }
    }

    private func handlePickupCollection(_ pickup: PickupNode) {
        guard pickup.claim(), let player = playerTank else { return }
        pickups.removeAll { $0 === pickup }
        let pos = pickup.position
        pickup.removeFromParent()

        SoundEngine.shared.play(.pickup, volume: 0.88)

        switch pickup.pickupType {
        case .hpKit:
            let cap = stageData.playerConfig.maxArmorCap
            let newMax = min(cap, player.maxHealth + stageData.waveConfig.hpKitMaxBonus)
            player.maxHealth = newMax
            player.health = min(player.maxHealth, player.health + stageData.waveConfig.hpKitHealAmount)

            let hpNow = player.health
            let maxNow = player.maxHealth
            EffectsFactory.spawnFloatingText("+\(stageData.waveConfig.hpKitHealAmount) ARMOR MAX", at: pos, color: UIColor(red: 0.35, green: 0.96, blue: 0.52, alpha: 1.0), in: fxLayer)
            Task { @MainActor in
                HapticManager.shared.pickup()
                self.hudState?.maxArmor = maxNow
                self.hudState?.armor = hpNow
            }

        case .bombCrate:
            let maxBombs = stageData.playerConfig.maxBombs
            if currentBombs < maxBombs {
                currentBombs += 1
                EffectsFactory.spawnFloatingText("+1 BOMB", at: pos, color: UIColor(red: 1.0, green: 0.60, blue: 0.16, alpha: 1.0), in: fxLayer)
            } else {
                currentScore += 200
                EffectsFactory.spawnFloatingText("MAX BOMBS +200", at: pos, color: UIColor(red: 1.0, green: 0.85, blue: 0.32, alpha: 1.0), in: fxLayer)
            }
            let bombsSnap = currentBombs
            let scoreSnap = currentScore
            Task { @MainActor in
                HapticManager.shared.pickup()
                self.hudState?.bombs = bombsSnap
                self.hudState?.score = scoreSnap
            }
        }
    }

    // MARK: - Victory & Defeat Sequences

    private func triggerBossDefeatedSequence(_ boss: IsoBossNode) {
        guard !isMatchEnded else { return }
        isMatchEnded = true
        boss.endHeavyCharge()
        boss.physicsBody?.categoryBitMask = PhysicsCategory.none

        actorLayer.enumerateChildNodes(withName: "enemy_bullet") { node, _ in
            node.removeFromParent()
        }

        currentScore += boss.config.scoreValue
        enemiesDestroyedCount += 1

        worldNode.speed = 0.42
        triggerCameraShake(intensity: 18, duration: 1.2)
        SoundEngine.shared.play(.explosionLarge, volume: 1.0)
        Task { @MainActor in
            HapticManager.shared.bossExplosion()
        }

        let bossPos = boss.position
        var actions: [SKAction] = []
        for i in 0..<6 {
            let ox = CGFloat.random(in: -55...55)
            let oy = CGFloat.random(in: -40...45)
            actions.append(SKAction.run { [weak self] in
                guard let self else { return }
                EffectsFactory.spawnExplosion(at: CGPoint(x: bossPos.x + ox, y: bossPos.y + oy), in: self.fxLayer, scale: CGFloat.random(in: 1.2...1.9))
                if i % 2 == 0 {
                    SoundEngine.shared.play(.explosionSmall, volume: 0.85)
                }
            })
            actions.append(SKAction.wait(forDuration: 0.14))
        }

        actions.append(SKAction.run { [weak self, weak boss] in
            guard let self else { return }
            EffectsFactory.spawnExplosion(at: bossPos, in: self.fxLayer, scale: 2.8)
            EffectsFactory.spawnBombShockwave(at: bossPos, worldSize: self.worldSize, in: self.fxLayer)
            boss?.removeFromParent()
            self.bossNode = nil
            self.worldNode.speed = 1.0
            SoundEngine.shared.play(.victory, volume: 0.92)

            let finalScore = self.currentScore
            let finalKills = self.enemiesDestroyedCount
            let finalTime = self.matchElapsed
            Task { @MainActor in
                self.hudState?.score = finalScore
                self.hudState?.enemiesDestroyed = finalKills
                self.hudState?.elapsedSeconds = finalTime
                self.hudState?.bossHealth = 0
                self.hudState?.outcome = .victory
            }
        })

        run(SKAction.sequence(actions))
    }

    private func triggerDefeat(reason: String, explosionPoint: CGPoint) {
        guard !isMatchEnded else { return }
        isMatchEnded = true

        bossNode?.endHeavyCharge()
        playerTank?.physicsBody?.velocity = .zero
        EffectsFactory.spawnExplosion(at: explosionPoint, in: fxLayer, scale: 2.2)
        triggerCameraShake(intensity: 14, duration: 0.55)
        SoundEngine.shared.play(.explosionLarge, volume: 0.95)
        SoundEngine.shared.play(.defeat, volume: 0.85)

        if reason == "VEHICLE DESTROYED" {
            playerTank?.removeFromParent()
            playerTank = nil
        }

        let finalScore = currentScore
        let finalKills = enemiesDestroyedCount
        let finalTime = matchElapsed
        Task { @MainActor in
            HapticManager.shared.defeat()
            self.hudState?.score = finalScore
            self.hudState?.enemiesDestroyed = finalKills
            self.hudState?.elapsedSeconds = finalTime
            self.hudState?.outcome = .defeat(reason: reason)
        }
    }

    // MARK: - Cleanup & Live Radar Telemetry

    private func cleanupOutOfBoundsProjectiles() {
        let margin: CGFloat = 60
        for name in ["player_bullet", "enemy_bullet"] {
            actorLayer.enumerateChildNodes(withName: name) { node, _ in
                if node.position.x < -margin || node.position.x > self.worldSize.width + margin ||
                    node.position.y < -margin || node.position.y > self.worldSize.height + margin {
                    node.removeFromParent()
                }
            }
        }
    }

    private func syncRadarToHUD() {
        var blips: [RadarBlip] = []
        let w = max(1, worldSize.width)
        let h = max(1, worldSize.height)

        func norm(_ pt: CGPoint) -> (CGFloat, CGFloat) {
            (
                min(1, max(0, pt.x / w)),
                min(1, max(0, 1.0 - (pt.y / h)))
            )
        }

        if let hq = hqNode, !hq.isDestroyed {
            let (nx, ny) = norm(hq.position)
            blips.append(RadarBlip(id: "hq", normalizedX: nx, normalizedY: ny, kind: .hq))
        }
        if let player = playerTank {
            let (nx, ny) = norm(player.position)
            blips.append(RadarBlip(id: "player", normalizedX: nx, normalizedY: ny, kind: .player))
        }
        for (idx, enemy) in enemies.enumerated() {
            let (nx, ny) = norm(enemy.position)
            blips.append(RadarBlip(id: "e_\(idx)", normalizedX: nx, normalizedY: ny, kind: .enemy))
        }
        if let boss = bossNode {
            let (nx, ny) = norm(boss.position)
            blips.append(RadarBlip(id: "boss", normalizedX: nx, normalizedY: ny, kind: .boss))
        }
        for (idx, pickup) in pickups.enumerated() {
            let (nx, ny) = norm(pickup.position)
            blips.append(RadarBlip(id: "p_\(idx)", normalizedX: nx, normalizedY: ny, kind: .pickup))
        }

        let countdown = bossCountdownRemaining
        let elapsed = matchElapsed
        Task { @MainActor in
            self.hudState?.radarBlips = blips
            self.hudState?.bossCountdown = countdown
            self.hudState?.elapsedSeconds = elapsed
        }
    }
}
