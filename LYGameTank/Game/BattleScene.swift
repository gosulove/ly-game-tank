import SpriteKit
import UIKit

/// True 2.5D 45° Isometric Full-Screen Battlefield Engine (Build #5 — 60 FPS Performance & Seam Polish).
/// - Static background single-texture pre-baking + cached static obstacle Z-order
/// - Hard-capped pooled VFX queues (28 tread groups, 16 casings, 24 particles) & 1.35x viewport culling
/// - Locked 60 FPS ProMotion pacing, ignoresSiblingOrder batching & isolated 15 Hz radar updates
/// - Irreversible `StageOutcome` victory lock, 250-HP Command HQ & 3-tier spread weapon evolution.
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

    // MARK: - World Objects (Dynamic Entities vs Static Cached-Z Obstacles)
    private var staticCullableNodes: [SKNode] = []
    private var bushes: [IsoBushNode] = []
    private var hqNode: CommandHQNode?
    private var playerTank: IsoTankNode?
    private var enemies: [IsoTankNode] = []
    private var bossNode: IsoBossNode?
    private var pickups: [PickupNode] = []
    private var activeProjectiles: [ProjectileNode] = []
    private var lockReticleNode: SKShapeNode?

    // MARK: - 360° Analog Input State
    private var joystickVector: CGVector = .zero
    private var isFiringHeld: Bool = false

    // MARK: - Irreversible Outcome Lock, Culling & Match Counters
    private var stageOutcome: StageOutcome?
    private var isBattlePaused: Bool = false
    private var isDebugOverlayEnabled: Bool = false

    private var lastUpdateTime: TimeInterval = 0
    private var matchElapsed: TimeInterval = 0
    private var bossCountdownRemaining: TimeInterval = 45.0
    private var lastPublishedCountdownSec: Int = 45
    private var enemySpawnTimer: TimeInterval = 0.9
    private var radarSyncTimer: TimeInterval = 0
    private var staticCullTimer: TimeInterval = 0
    private var activeCullRect: CGRect = .zero
    private var bossTriggered: Bool = false
    private var bossSpawned: Bool = false

    private var currentScore: Int = 0
    private var currentBombs: Int = 2
    private var weaponLevel: Int = 1
    private var enemiesDestroyedCount: Int = 0

    private var isMatchLocked: Bool {
        stageOutcome != nil
    }

    // MARK: - Initialization

    init(stage: StageMapData, hudState: GameHUDState) {
        self.stageData = stage
        self.hudState = hudState
        super.init(size: CGSize(width: 430, height: 932))
        self.scaleMode = .resizeFill
        self.backgroundColor = UIColor(red: 78 / 255, green: 69 / 255, blue: 54 / 255, alpha: 1.0)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMove(to view: SKView) {
        super.didMove(to: view)
        // Lock 60 FPS & enable SpriteKit batching + frustum culling on iPad & iPhone
        view.preferredFramesPerSecond = 60
        view.ignoresSiblingOrder = true
        view.shouldCullNonVisibleNodes = true
        view.showsPhysics = isDebugOverlayEnabled
        view.showsFPS = isDebugOverlayEnabled
        view.showsNodeCount = isDebugOverlayEnabled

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

    private func updateCameraZoom(for viewportSize: CGSize) {
        let shortSide = max(320, min(viewportSize.width, viewportSize.height))
        let desiredShortWorldSpan: CGFloat = shortSide >= 700 ? 1120.0 : 840.0
        let zoomScale = desiredShortWorldSpan / shortSide
        battleCamera.setScale(min(2.35, max(1.15, zoomScale)))
    }

    // MARK: - Public Controls

    func setJoystickVector(_ vector: CGVector) {
        joystickVector = vector
    }

    func setFireHeld(_ held: Bool) {
        isFiringHeld = held
        if held && !isBattlePaused && !isMatchLocked {
            attemptPlayerFire()
        }
    }

    func triggerTacticalBomb() {
        guard !isBattlePaused, !isMatchLocked, currentBombs > 0, let player = playerTank else { return }
        currentBombs -= 1

        SoundEngine.shared.play(.bombShockwave, volume: 1.0)
        Task { @MainActor in
            HapticManager.shared.bombBlast()
            self.hudState?.bombs = self.currentBombs
        }

        EffectsFactory.spawnBombShockwave(at: player.position, worldSize: worldSize, in: fxLayer)
        triggerCameraShake(intensity: 24, duration: 0.58)

        let cull = activeCullRect
        activeProjectiles.removeAll { bullet in
            if !bullet.isPlayerOwned {
                EffectsFactory.spawnSparks(at: bullet.position, in: self.fxLayer, cullRect: cull)
                bullet.removeFromParent()
                return true
            }
            return bullet.parent == nil
        }

        let snapshot = enemies
        for enemy in snapshot {
            destroyEnemy(enemy, allowDrop: true)
        }

        if let boss = bossNode, !boss.isEntering {
            let blastDamage = 185
            EffectsFactory.spawnExplosion(at: boss.position, in: fxLayer, scale: 1.9, cullRect: cull)
            EffectsFactory.spawnFloatingText("-\(blastDamage) BLAST", at: CGPoint(x: boss.position.x, y: boss.position.y + 84), color: .orange, in: fxLayer)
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
        guard !isMatchLocked else { return }
        isBattlePaused = paused
        worldNode.isPaused = paused
        physicsWorld.speed = paused ? 0.0 : 1.0
        let elapsedSnap = matchElapsed
        Task { @MainActor in
            if self.stageOutcome == nil {
                self.hudState?.elapsedSeconds = elapsedSnap
                self.hudState?.outcome = paused ? .paused : .playing
            }
        }
    }

    func setDebugOverlay(enabled: Bool) {
        isDebugOverlayEnabled = enabled
        view?.showsPhysics = enabled
        view?.showsFPS = enabled
        view?.showsNodeCount = enabled
    }

    func restartMission() {
        stageData = MapLoader.shared.loadStage(named: "stage_1_1")
        startNewMission()
    }

    // MARK: - Mission Initialization

    private func startNewMission() {
        removeAllActions()
        EffectsFactory.resetPools()
        groundLayer.removeAllChildren()
        physicsLayer.removeAllChildren()
        actorLayer.removeAllChildren()
        fxLayer.removeAllChildren()

        worldNode.speed = 1.0
        worldNode.isPaused = false
        physicsWorld.speed = 1.0

        staticCullableNodes.removeAll()
        bushes.removeAll()
        enemies.removeAll()
        pickups.removeAll()
        activeProjectiles.removeAll()
        bossNode = nil
        hqNode = nil
        lockReticleNode = nil

        stageOutcome = nil
        isBattlePaused = false
        lastUpdateTime = 0
        matchElapsed = 0
        bossCountdownRemaining = stageData.bossTriggerSeconds
        lastPublishedCountdownSec = Int(ceil(stageData.bossTriggerSeconds))
        enemySpawnTimer = 0.85
        radarSyncTimer = 0
        staticCullTimer = 0
        bossTriggered = false
        bossSpawned = false
        joystickVector = .zero
        isFiringHeld = false
        shakeIntensity = 0
        cameraShakeOffset = .zero

        currentScore = 0
        currentBombs = stageData.playerConfig.initialBombs
        weaponLevel = 1
        enemiesDestroyedCount = 0

        let borderNode = SKNode()
        let borderBody = SKPhysicsBody(edgeLoopFrom: CGRect(origin: .zero, size: worldSize))
        borderBody.friction = 0
        borderBody.restitution = 0
        borderBody.categoryBitMask = PhysicsCategory.worldBorder
        borderBody.collisionBitMask = PhysicsCategory.player | PhysicsCategory.enemy | PhysicsCategory.boss
        borderBody.contactTestBitMask = PhysicsCategory.playerBullet | PhysicsCategory.enemyBullet
        borderNode.physicsBody = borderBody
        physicsLayer.addChild(borderNode)

        // One-shot static background pre-baking into 1 single SKTexture sprite!
        let staticBarrels = IsometricEnvironmentBuilder.buildGroundAndRoads(
            stage: stageData,
            view: self.view,
            groundLayer: groundLayer,
            physicsLayer: physicsLayer,
            actorLayer: actorLayer
        )
        staticCullableNodes.append(contentsOf: staticBarrels)

        // Include lightweight animated water glints in offscreen visibility culling
        for child in groundLayer.children where child.name == "water_glint" {
            staticCullableNodes.append(child)
        }

        buildStructures()

        // Hardened 250-HP Command HQ Fortress with static cached Z-order & spinning radar
        let hqMax = stageData.hqMaxHealth ?? 250
        let hq = CommandHQNode(position: stageData.hqPosition.cgPoint, maxHealth: hqMax)
        actorLayer.addChild(hq)
        self.hqNode = hq

        let reticle = SKShapeNode(ellipseOf: CGSize(width: 96, height: 58))
        reticle.fillColor = .clear
        reticle.strokeColor = UIColor(red: 1.0, green: 0.42, blue: 0.08, alpha: 0.65)
        reticle.lineWidth = 2.5
        reticle.zPosition = 64
        reticle.isHidden = true
        reticle.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.scale(to: 1.10, duration: 0.35),
            SKAction.scale(to: 0.95, duration: 0.35)
        ])))
        groundLayer.addChild(reticle)
        self.lockReticleNode = reticle

        spawnPlayerTank()
        if let p = playerTank {
            battleCamera.position = clampedCameraTarget(for: p.position)
        }
        activeCullRect = computeViewportCullRect()
        updateOffscreenStaticCulling()

        if let s0 = stageData.enemySpawns.first {
            spawnEnemy(at: s0.cgPoint, forcedType: .scout)
        }
        if stageData.enemySpawns.count > 2 {
            spawnEnemy(at: stageData.enemySpawns[2].cgPoint, forcedType: .medium)
        }

        let stageSnap = stageData
        Task { @MainActor in
            self.hudState?.reset(from: stageSnap)
        }
        syncRadarToHUD()
    }

    /// Spawns static battlefield obstacles with one-time cached Z-order (never re-sorted in `update`).
    private func buildStructures() {
        for item in stageData.structures {
            let pt = CGPoint(x: item.x, y: item.y)
            switch item.type {
            case "brick_ruin":
                let ruin = DestructibleStructureNode(kind: .brickRuin, position: pt, hp: item.hp)
                actorLayer.addChild(ruin)
                staticCullableNodes.append(ruin)
            case "sandbag":
                let sandbag = DestructibleStructureNode(kind: .sandbag, position: pt, hp: item.hp)
                actorLayer.addChild(sandbag)
                staticCullableNodes.append(sandbag)
            case "hedgehog":
                let hedgehog = SteelHedgehogNode(position: pt)
                actorLayer.addChild(hedgehog)
                staticCullableNodes.append(hedgehog)
            case "bush":
                let bush = IsoBushNode(position: pt)
                actorLayer.addChild(bush)
                bushes.append(bush)
                staticCullableNodes.append(bush)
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
            size: CGSize(width: 148, height: 148),
            collisionRadius: 34,
            health: cfg.initialArmor,
            maxHealth: cfg.initialArmor,
            moveSpeed: CGFloat(cfg.moveSpeed),
            fireCooldown: cfg.fireCooldown,
            bulletSpeed: CGFloat(cfg.bulletSpeed),
            bulletDamage: cfg.bulletDamage,
            scoreValue: 0
        )
        tank.position = stageData.playerSpawn.cgPoint
        let initialFacing: CGFloat = 5.0 * .pi / 6.0
        tank.hullAngle = initialFacing
        tank.turretAngle = initialFacing
        tank.invulnerableTimer = 1.6
        tank.zPosition = IsoAngleMath.dynamicZ(forY: tank.position.y)
        actorLayer.addChild(tank)
        self.playerTank = tank

        EffectsFactory.spawnDeploymentFlash(at: tank.position, in: fxLayer)
    }

    // MARK: - Viewport Culling Helpers (1.35x Camera Bounds)

    private func computeViewportCullRect() -> CGRect {
        let cullW = max(320, size.width) * battleCamera.xScale * 1.35
        let cullH = max(320, size.height) * battleCamera.yScale * 1.35
        return CGRect(
            x: battleCamera.position.x - cullW * 0.5,
            y: battleCamera.position.y - cullH * 0.5,
            width: cullW,
            height: cullH
        )
    }

    private func updateOffscreenStaticCulling() {
        let rect = activeCullRect
        staticCullableNodes.removeAll { $0.parent == nil }
        for node in staticCullableNodes {
            let visible = rect.contains(node.position)
            if node.isHidden == visible {
                node.isHidden = !visible
            }
        }
    }

    // MARK: - Frame Update Loop (60 FPS Locked)

    override func update(_ currentTime: TimeInterval) {
        if lastUpdateTime == 0 {
            lastUpdateTime = currentTime
            return
        }
        let dt = min(1.0 / 20.0, max(0, currentTime - lastUpdateTime))
        lastUpdateTime = currentTime

        guard !isBattlePaused, !isMatchLocked else { return }

        matchElapsed += dt
        activeCullRect = computeViewportCullRect()

        updatePlayer(dt: dt)
        updateWaveAndBossCountdown(dt: dt)
        updateEnemies(dt: dt)
        updateBoss(dt: dt)
        updateDynamicZOrderAndBushes()
        updateSmoothCamera(dt: dt)
        cleanupOutOfBoundsProjectiles()

        staticCullTimer += dt
        if staticCullTimer >= 0.10 {
            staticCullTimer = 0
            updateOffscreenStaticCulling()
        }

        // Throttled 15 Hz (0.0667s) mini-radar refresh isolated from main HUD layout
        radarSyncTimer += dt
        if radarSyncTimer >= (1.0 / 15.0) {
            radarSyncTimer = 0
            syncRadarToHUD()
        }
    }

    // MARK: - 360° Free Movement + Smart Turret + 3-Tier Spread Weapon Evolution

    private func updatePlayer(dt: TimeInterval) {
        guard let player = playerTank else { return }
        player.fireTimer = max(0, player.fireTimer - dt)
        player.invulnerableTimer = max(0, player.invulnerableTimer - dt)

        let mag = min(1.0, hypot(joystickVector.dx, joystickVector.dy))
        if mag > 0.08 {
            let desiredAngle = atan2(joystickVector.dy, joystickVector.dx)
            let speed = player.moveSpeed * mag
            player.physicsBody?.velocity = CGVector(dx: cos(desiredAngle) * speed, dy: sin(desiredAngle) * speed)

            let delta = IsoAngleMath.shortestAngleDelta(from: player.hullAngle, to: desiredAngle)
            player.hullAngle += delta * min(1.0, CGFloat(dt) * 14.0)

            player.treadDistanceAccum += speed * CGFloat(dt)
            if player.treadDistanceAccum >= 28.0 {
                player.treadDistanceAccum = 0
                EffectsFactory.spawnTreadMarks(
                    at: player.position,
                    angle: player.hullAngle,
                    trackHalfSpan: 21.0,
                    in: groundLayer,
                    cullRect: activeCullRect
                )
            }
        } else {
            player.physicsBody?.velocity = .zero
        }

        let (targetAngle, lockedPos) = preferredPlayerTurretTarget(for: player)
        let turretDelta = IsoAngleMath.shortestAngleDelta(from: player.turretAngle, to: targetAngle)
        player.turretAngle += turretDelta * min(1.0, CGFloat(dt) * 18.0)

        if let lockPt = lockedPos {
            lockReticleNode?.isHidden = false
            lockReticleNode?.position = CGPoint(x: lockPt.x, y: lockPt.y - 16)
            player.setVisualFacingAngle(player.turretAngle)
        } else {
            lockReticleNode?.isHidden = true
            player.setVisualFacingAngle(isFiringHeld ? player.turretAngle : player.hullAngle)
        }

        if isFiringHeld && player.fireTimer <= 0 {
            attemptPlayerFire()
        }
    }

    private func preferredPlayerTurretTarget(for player: IsoTankNode) -> (CGFloat, CGPoint?) {
        let baseAngle = player.hullAngle
        let maxAssistRange: CGFloat = 600.0
        let maxAssistCone: CGFloat = 0.92

        var bestAngle: CGFloat?
        var bestPos: CGPoint?
        var bestScore: CGFloat = .greatestFiniteMagnitude

        var candidates: [CGPoint] = enemies.map { $0.position }
        if let boss = bossNode, !boss.isEntering {
            candidates.append(boss.position)
        }

        for targetPos in candidates {
            let dx = targetPos.x - player.position.x
            let dy = targetPos.y - player.position.y
            let dist = hypot(dx, dy)
            guard dist > 15 && dist <= maxAssistRange else { continue }
            let ang = atan2(dy, dx)
            let diff = abs(IsoAngleMath.shortestAngleDelta(from: baseAngle, to: ang))
            if diff <= maxAssistCone {
                let score = dist + diff * 210.0
                if score < bestScore {
                    bestScore = score
                    bestAngle = ang
                    bestPos = targetPos
                }
            }
        }
        return (bestAngle ?? baseAngle, bestPos)
    }

    private func attemptPlayerFire() {
        guard !isMatchLocked, let player = playerTank, player.fireTimer <= 0 else { return }

        // LV.3 grants +20% fire rate boost
        let effectiveCooldown = (weaponLevel >= 3) ? (player.fireCooldown * 0.80) : player.fireCooldown
        player.fireTimer = effectiveCooldown

        let aim = player.turretAngle
        // Sync 8-direction sprite pose immediately so muzzle tip matches displayed barrels on frame 0
        player.setVisualFacingAngle(aim)
        let muzzle = player.nextMuzzleWorldPosition()

        switch weaponLevel {
        case 1:
            spawnPlayerShell(angle: aim, muzzle: muzzle, speed: player.bulletSpeed, damage: player.bulletDamage, tier: 1, piercesBrick: false)
        case 2:
            let spreadRad: CGFloat = 14.0 * .pi / 180.0
            let centerDmg = Int(Double(player.bulletDamage) * 1.25)
            let sideDmg = Int(Double(player.bulletDamage) * 1.08)
            spawnPlayerShell(angle: aim, muzzle: muzzle, speed: player.bulletSpeed * 1.04, damage: centerDmg, tier: 2, piercesBrick: false)
            spawnPlayerShell(angle: aim - spreadRad, muzzle: muzzle, speed: player.bulletSpeed, damage: sideDmg, tier: 2, piercesBrick: false)
            spawnPlayerShell(angle: aim + spreadRad, muzzle: muzzle, speed: player.bulletSpeed, damage: sideDmg, tier: 2, piercesBrick: false)
        default:
            let anglesDeg: [CGFloat] = [-24.0, -12.0, 0.0, 12.0, 24.0]
            let heavyDmg = Int(Double(player.bulletDamage) * 1.30)
            for deg in anglesDeg {
                let rad = aim + deg * .pi / 180.0
                spawnPlayerShell(angle: rad, muzzle: muzzle, speed: player.bulletSpeed * 1.08, damage: heavyDmg, tier: 3, piercesBrick: true)
            }
        }

        EffectsFactory.spawnMuzzleFlash(at: muzzle, aimAngle: aim, in: fxLayer, scale: weaponLevel >= 3 ? 1.35 : (weaponLevel == 2 ? 1.2 : 1.08), cullRect: activeCullRect)
        EffectsFactory.spawnShellCasing(at: player.shellEjectionPosition(), aimAngle: aim, in: fxLayer, cullRect: activeCullRect)
        player.playTurretRecoil()
        SoundEngine.shared.play(.playerFire, volume: weaponLevel >= 3 ? 0.86 : 0.76)
        Task { @MainActor in
            HapticManager.shared.fire()
        }
    }

    private func spawnPlayerShell(angle: CGFloat, muzzle: CGPoint, speed: CGFloat, damage: Int, tier: Int, piercesBrick: Bool) {
        let velocity = CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed)
        let bullet = ProjectileNode(
            isPlayerOwned: true,
            isHeavyShell: false,
            piercesBrick: piercesBrick,
            weaponTier: tier,
            damage: damage,
            velocity: velocity,
            startPosition: muzzle
        )
        actorLayer.addChild(bullet)
        activeProjectiles.append(bullet)
    }

    // MARK: - Smooth Camera Follow

    private func updateSmoothCamera(dt: TimeInterval) {
        guard let player = playerTank else { return }

        let lookAhead = CGPoint(
            x: player.position.x + joystickVector.dx * 78.0,
            y: player.position.y + joystickVector.dy * 62.0
        )
        let target = clampedCameraTarget(for: lookAhead)

        let smooth = min(1.0, CGFloat(dt) * 6.5)
        let baseX = battleCamera.position.x - cameraShakeOffset.x
        let baseY = battleCamera.position.y - cameraShakeOffset.y
        let nextX = baseX + (target.x - baseX) * smooth
        let nextY = baseY + (target.y - baseY) * smooth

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
        let pad: CGFloat = 150.0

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
            let crowded = enemies.contains { hypot($0.position.x - pt.x, $0.position.y - pt.y) < 130 }
            if !crowded { return pt }
        }
        return nil
    }

    private func spawnEnemy(at point: CGPoint, forcedType: EnemyArchetype) {
        let cfg = (forcedType == .scout) ? stageData.waveConfig.enemies.scout : stageData.waveConfig.enemies.medium
        let size = (forcedType == .scout) ? CGSize(width: 134, height: 134) : CGSize(width: 152, height: 152)
        let radius: CGFloat = (forcedType == .scout) ? 30 : 35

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
        enemy.hullAngle = -.pi / 6.0
        enemy.aiMoveAngle = -.pi / 6.0
        enemy.fireTimer = Double.random(in: 0.9...1.8)
        enemy.aiDecisionTimer = Double.random(in: 0.35...0.9)
        enemy.zPosition = IsoAngleMath.dynamicZ(forY: point.y)
        actorLayer.addChild(enemy)
        enemies.append(enemy)

        EffectsFactory.spawnDeploymentFlash(at: point, in: fxLayer, cullRect: activeCullRect)
    }

    // MARK: - Player-Prioritized, Bridge-Aware Enemy AI (Protects HQ from Stray Backdoor Shots)

    private func updateEnemies(dt: TimeInterval) {
        let cull = activeCullRect
        for enemy in enemies {
            enemy.fireTimer -= dt
            enemy.aiDecisionTimer -= dt

            if enemy.aiDecisionTimer <= 0 {
                enemy.aiMoveAngle = computeEnemySteeringAngle(for: enemy)
                enemy.aiDecisionTimer = Double.random(in: 0.70...1.45)
            }

            let speed = enemy.moveSpeed
            enemy.physicsBody?.velocity = CGVector(dx: cos(enemy.aiMoveAngle) * speed, dy: sin(enemy.aiMoveAngle) * speed)

            let delta = IsoAngleMath.shortestAngleDelta(from: enemy.hullAngle, to: enemy.aiMoveAngle)
            enemy.hullAngle += delta * min(1.0, CGFloat(dt) * 8.5)

            enemy.treadDistanceAccum += speed * CGFloat(dt)
            if enemy.treadDistanceAccum >= 40.0 {
                enemy.treadDistanceAccum = 0
                EffectsFactory.spawnTreadMarks(at: enemy.position, angle: enemy.hullAngle, trackHalfSpan: 17.0, in: groundLayer, cullRect: cull)
            }

            if enemy.fireTimer <= 0 {
                fireEnemyShell(from: enemy)
                enemy.fireTimer = enemy.fireCooldown * Double.random(in: 0.84...1.24)
            }
        }
    }

    private func signedDistanceToCanal(_ point: CGPoint) -> CGFloat {
        let canal = stageData.canal
        let rad = CGFloat(canal.angleDeg) * .pi / 180.0
        let nx = -sin(rad)
        let ny = cos(rad)
        return (point.x - CGFloat(canal.originX)) * nx + (point.y - CGFloat(canal.originY)) * ny
    }

    private func bridgeExitWorldPoints() -> [CGPoint] {
        let canal = stageData.canal
        let rad = CGFloat(canal.angleDeg) * .pi / 180.0
        let cosA = cos(rad)
        let sinA = sin(rad)
        return canal.bridges.map { b in
            let off = CGFloat(b.offsetAlongCanal)
            let bx = CGFloat(canal.originX) + off * cosA
            let by = CGFloat(canal.originY) + off * sinA
            return CGPoint(x: bx + 115.0 * 0.866, y: by - 115.0 * 0.5)
        }
    }

    private func computeEnemySteeringAngle(for enemy: IsoTankNode) -> CGFloat {
        if signedDistanceToCanal(enemy.position) > 20 {
            let exits = bridgeExitWorldPoints()
            if let nearest = exits.min(by: {
                hypot($0.x - enemy.position.x, $0.y - enemy.position.y) <
                hypot($1.x - enemy.position.x, $1.y - enemy.position.y)
            }) {
                let dx = nearest.x - enemy.position.x
                let dy = nearest.y - enemy.position.y
                return atan2(dy, dx) + CGFloat.random(in: -0.10...0.10)
            }
        }

        // Strongly prioritize engaging the Player tank (92%) so HQ is not sniped off-screen
        let targetPoint: CGPoint
        if let player = playerTank, Double.random(in: 0...1) < 0.92 {
            targetPoint = player.position
        } else if let hq = hqNode {
            targetPoint = hq.position
        } else {
            targetPoint = stageData.roads.intersectionCenter.cgPoint
        }

        let dx = targetPoint.x - enemy.position.x
        let dy = targetPoint.y - enemy.position.y
        let dist = hypot(dx, dy)
        let direct = atan2(dy, dx)

        if dist < 260 {
            return direct + (Bool.random() ? 0.82 : -0.82)
        }
        return direct + CGFloat.random(in: -0.32...0.32)
    }

    private func fireEnemyShell(from enemy: IsoTankNode) {
        let targetPos: CGPoint
        if let player = playerTank, hypot(player.position.x - enemy.position.x, player.position.y - enemy.position.y) < 700 {
            targetPos = player.position
        } else if let hq = hqNode, hypot(hq.position.x - enemy.position.x, hq.position.y - enemy.position.y) < 380 {
            // Enemies only fire at HQ if they physically breach close to the HQ defenses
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
        activeProjectiles.append(bullet)

        EffectsFactory.spawnMuzzleFlash(at: muzzle, aimAngle: aim, in: fxLayer, scale: 0.88, cullRect: activeCullRect)
        SoundEngine.shared.play(.enemyFire, volume: 0.44)
    }

    // MARK: - Phase 2: IRON BEHEMOTH Boss Breach

    private func triggerBossIncomingSequence() {
        bossTriggered = true
        SoundEngine.shared.play(.bossWarning, volume: 0.95)
        triggerCameraShake(intensity: 12, duration: 0.75)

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
        guard !bossSpawned, !isMatchLocked else { return }
        bossSpawned = true

        let boss = IsoBossNode(config: stageData.bossConfig)
        boss.position = stageData.bossSpawn.cgPoint
        boss.headingAngle = -.pi / 6.0
        boss.zPosition = IsoAngleMath.dynamicZ(forY: boss.position.y)
        actorLayer.addChild(boss)
        self.bossNode = boss

        Task { @MainActor in
            self.hudState?.isBossWarningActive = false
            self.hudState?.isBossActive = true
            self.hudState?.bossHealth = boss.health
            self.hudState?.bossMaxHealth = boss.maxHealth
        }

        let arrivalPoint = CGPoint(x: 945, y: 910)
        let rumbleIn = SKAction.move(to: arrivalPoint, duration: 2.6)
        rumbleIn.timingMode = .easeOut
        boss.run(SKAction.sequence([
            rumbleIn,
            SKAction.run { [weak boss, weak self] in
                boss?.isEntering = false
                self?.triggerCameraShake(intensity: 15, duration: 0.38)
            }
        ]))
    }

    private func updateBoss(dt: TimeInterval) {
        guard let boss = bossNode else { return }
        let cull = activeCullRect

        if boss.isEntering {
            boss.treadDistanceAccum += 150 * CGFloat(dt)
            if boss.treadDistanceAccum >= 36 {
                boss.treadDistanceAccum = 0
                EffectsFactory.spawnTreadMarks(at: boss.position, angle: -.pi / 6.0, trackHalfSpan: 48, in: groundLayer, cullRect: cull)
            }
            return
        }

        if !boss.isChargingHeavy {
            boss.patrolPhase += CGFloat(dt) * 0.65
            let center = CGPoint(x: 960, y: 900)
            let sway = sin(boss.patrolPhase) * 190.0
            let nextPos = CGPoint(x: center.x + sway * 0.866, y: center.y + sway * 0.5)
            let moveDist = hypot(nextPos.x - boss.position.x, nextPos.y - boss.position.y)
            boss.position = nextPos
            boss.treadDistanceAccum += moveDist
            if boss.treadDistanceAccum >= 38 {
                boss.treadDistanceAccum = 0
                EffectsFactory.spawnTreadMarks(at: boss.position, angle: .pi / 6.0, trackHalfSpan: 46, in: groundLayer, cullRect: cull)
            }
        }

        if let player = playerTank {
            let aim = atan2(player.position.y - boss.position.y, player.position.x - boss.position.x)
            let delta = IsoAngleMath.shortestAngleDelta(from: boss.headingAngle, to: aim)
            boss.headingAngle += delta * min(1.0, CGFloat(dt) * 3.8)
        }

        let hpFrac = boss.healthFraction

        // Activate Boss Enrage Phase when HP drops below 40%
        if !boss.isEnraged && hpFrac < 0.40 && boss.health > 0 {
            boss.activateEnrageMode()
            triggerCameraShake(intensity: 16, duration: 0.65)
            SoundEngine.shared.play(.bossWarning, volume: 0.96)
            EffectsFactory.spawnFloatingText(
                "BOSS ENRAGED!",
                at: CGPoint(x: boss.position.x, y: boss.position.y + 92),
                color: UIColor(red: 1.0, green: 0.30, blue: 0.08, alpha: 1.0),
                in: fxLayer
            )
            EffectsFactory.spawnMuzzleFlash(at: boss.mainCannonMuzzleWorldPos, aimAngle: boss.headingAngle, in: fxLayer, scale: 2.2, cullRect: cull)
            Task { @MainActor in
                HapticManager.shared.bossWarning()
                self.hudState?.isBossEnraged = true
            }
        }

        if hpFrac < 0.65 {
            boss.damageSmokeTimer -= dt
            let interval: TimeInterval = boss.isEnraged ? 0.14 : (hpFrac < 0.35 ? 0.18 : 0.34)
            if boss.damageSmokeTimer <= 0 {
                boss.damageSmokeTimer = interval
                let ox = CGFloat.random(in: -70...70)
                let oy = CGFloat.random(in: -44...52)
                let pt = CGPoint(x: boss.position.x + ox, y: boss.position.y + oy)
                EffectsFactory.spawnSparks(at: pt, in: fxLayer, cullRect: cull)
                if hpFrac < 0.40 {
                    EffectsFactory.spawnDamageSmoke(at: pt, in: fxLayer, cullRect: cull)
                }
            }
        }

        let effectiveChargeDur = boss.isEnraged ? (boss.config.heavyChargeDuration * 0.85) : boss.config.heavyChargeDuration
        if boss.isChargingHeavy {
            boss.heavyChargeElapsed += dt
            if let player = playerTank {
                boss.updateHeavyAimLine(targetPoint: player.position)
            }
            if boss.heavyChargeElapsed >= effectiveChargeDur {
                fireBossHeavyCannon(boss)
            }
            return
        }

        boss.spreadTimer -= dt
        boss.heavyTimer -= dt

        // Enrage Phase cuts main cannon & twin-turret spread cooldowns by 20%
        let cooldownFactor: Double = boss.isEnraged ? 0.80 : 1.0

        if boss.heavyTimer <= 0 {
            let target = playerTank?.position ?? stageData.roads.intersectionCenter.cgPoint
            boss.beginHeavyCharge(targetPoint: target, in: fxLayer)
            SoundEngine.shared.play(.bossCharge, volume: 0.90)
            boss.heavyTimer = boss.config.heavyCooldown * cooldownFactor
            return
        }

        if boss.spreadTimer <= 0 {
            fireBossFanSpread(boss)
            boss.spreadTimer = boss.config.spreadCooldown * cooldownFactor
        }
    }

    private func fireBossFanSpread(_ boss: IsoBossNode) {
        let speed: CGFloat = boss.isEnraged ? 500.0 : 460.0
        let target = playerTank?.position ?? stageData.roads.intersectionCenter.cgPoint
        let aim = atan2(target.y - boss.position.y, target.x - boss.position.x)

        let shots: [(CGPoint, CGFloat)] = [
            (boss.leftCannonMuzzleWorldPos, aim - 0.30),
            (boss.mainCannonMuzzleWorldPos, aim),
            (boss.rightCannonMuzzleWorldPos, aim + 0.30)
        ]

        let flashScale: CGFloat = boss.isEnraged ? 1.65 : 1.25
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
            activeProjectiles.append(shell)
            EffectsFactory.spawnMuzzleFlash(at: muzzle, aimAngle: angle, in: fxLayer, scale: flashScale, cullRect: activeCullRect)
        }
        SoundEngine.shared.play(.enemyFire, volume: 0.82)
    }

    private func fireBossHeavyCannon(_ boss: IsoBossNode) {
        boss.endHeavyCharge()
        let origin = boss.mainCannonMuzzleWorldPos
        let target = playerTank?.position ?? stageData.roads.intersectionCenter.cgPoint
        let aim = atan2(target.y - origin.y, target.x - origin.x)
        let heavySpeed: CGFloat = boss.isEnraged ? 620.0 : 580.0
        let vel = CGVector(dx: cos(aim) * heavySpeed, dy: sin(aim) * heavySpeed)

        let heavyShell = ProjectileNode(
            isPlayerOwned: false,
            isHeavyShell: true,
            damage: boss.config.heavyBulletDamage,
            velocity: vel,
            startPosition: origin
        )
        actorLayer.addChild(heavyShell)
        activeProjectiles.append(heavyShell)
        EffectsFactory.spawnMuzzleFlash(at: origin, aimAngle: aim, in: fxLayer, scale: boss.isEnraged ? 2.55 : 2.1, cullRect: activeCullRect)
        triggerCameraShake(intensity: boss.isEnraged ? 13 : 10, duration: 0.30)
        SoundEngine.shared.play(.explosionSmall, volume: 0.94)
    }

    // MARK: - Dynamic 2.5D Y-Sorted Z-Order (Moving Entities Only — Static Obstacles Use Cached Z)

    private func updateDynamicZOrderAndBushes() {
        var vehiclePoints: [CGPoint] = []
        vehiclePoints.reserveCapacity(enemies.count + 2)

        if let p = playerTank {
            p.zPosition = IsoAngleMath.dynamicZ(forY: p.position.y)
            vehiclePoints.append(p.position)
        }
        for e in enemies {
            e.zPosition = IsoAngleMath.dynamicZ(forY: e.position.y)
            vehiclePoints.append(e.position)
        }
        if let b = bossNode {
            b.zPosition = IsoAngleMath.dynamicZ(forY: b.position.y, bias: 14)
            vehiclePoints.append(b.position)
        }

        // Prune expired pickups & sort active ones
        pickups.removeAll { $0.parent == nil }
        for pk in pickups {
            pk.zPosition = IsoAngleMath.dynamicZ(forY: pk.position.y, bias: -6)
        }

        // Sort moving projectiles by live Y so shells pass cleanly behind/in front of static ruins
        for bullet in activeProjectiles where bullet.parent != nil {
            bullet.zPosition = IsoAngleMath.dynamicZ(forY: bullet.position.y, bias: 85)
        }

        // Only evaluate visible bushes near the camera
        for bush in bushes where !bush.isHidden {
            let inside = vehiclePoints.contains {
                hypot($0.x - bush.position.x, $0.y - bush.position.y) < 94.0
            }
            bush.setVehicleInside(inside)
        }
    }

    // MARK: - Continuous Physics Contacts (Guarded by Irreversible StageOutcome Lock!)

    func didBegin(_ contact: SKPhysicsContact) {
        guard !isMatchLocked else { return }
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
                EffectsFactory.spawnSparks(at: contact.contactPoint, in: fxLayer, cullRect: activeCullRect)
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
        guard !isMatchLocked else {
            bullet.removeFromParent()
            return
        }
        let cull = activeCullRect

        // LV.3 High-Energy Plasma Shells pierce straight through red-brick ruins without being consumed!
        if bullet.isPlayerOwned && bullet.piercesBrick && targetBody.categoryBitMask == PhysicsCategory.brick {
            if let structure = targetBody.node as? DestructibleStructureNode {
                let collapsed = structure.applyDamage(3)
                SoundEngine.shared.play(.brickHit, volume: 0.62)
                if collapsed {
                    EffectsFactory.spawnExplosion(at: structure.position, in: fxLayer, scale: 1.05, cullRect: cull)
                } else {
                    EffectsFactory.spawnSparks(at: point, in: fxLayer, color: UIColor(red: 0.25, green: 0.88, blue: 1.0, alpha: 1.0), cullRect: cull)
                }
            }
            return
        }

        guard bullet.consumeHit() else { return }

        switch targetBody.categoryBitMask {
        case PhysicsCategory.worldBorder:
            EffectsFactory.spawnSparks(at: point, in: fxLayer, cullRect: cull)
            bullet.removeFromParent()

        case PhysicsCategory.steel:
            EffectsFactory.spawnSparks(at: point, in: fxLayer, color: .white, cullRect: cull)
            SoundEngine.shared.play(.ricochet, volume: bullet.isPlayerOwned ? 0.65 : 0.35)
            bullet.removeFromParent()

        case PhysicsCategory.brick, PhysicsCategory.sandbag:
            if let structure = targetBody.node as? DestructibleStructureNode {
                let dmg = bullet.isHeavyShell ? 3 : 1
                let collapsed = structure.applyDamage(dmg)
                SoundEngine.shared.play(.brickHit, volume: 0.58)
                if collapsed {
                    EffectsFactory.spawnExplosion(at: structure.position, in: fxLayer, scale: 1.0, cullRect: cull)
                } else {
                    EffectsFactory.spawnSparks(at: point, in: fxLayer, color: UIColor(red: 0.88, green: 0.50, blue: 0.28, alpha: 1.0), cullRect: cull)
                }
            }
            bullet.removeFromParent()

        case PhysicsCategory.enemy:
            guard bullet.isPlayerOwned, let enemy = targetBody.node as? IsoTankNode else {
                bullet.removeFromParent()
                return
            }
            bullet.removeFromParent()
            EffectsFactory.spawnSparks(at: point, in: fxLayer, cullRect: cull)
            if enemy.takeDamage(bullet.damage) {
                destroyEnemy(enemy, allowDrop: true)
            } else {
                SoundEngine.shared.play(.brickHit, volume: 0.52)
            }

        case PhysicsCategory.boss:
            guard bullet.isPlayerOwned, let boss = targetBody.node as? IsoBossNode else {
                bullet.removeFromParent()
                return
            }
            bullet.removeFromParent()
            EffectsFactory.spawnSparks(at: point, in: fxLayer, cullRect: cull)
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
                SoundEngine.shared.play(.brickHit, volume: 0.50)
            }

        case PhysicsCategory.player:
            guard !bullet.isPlayerOwned, let player = targetBody.node as? IsoTankNode else {
                bullet.removeFromParent()
                return
            }
            bullet.removeFromParent()
            guard !player.isInvincible else { return }
            let destroyed = player.takeDamage(bullet.damage)
            EffectsFactory.spawnExplosion(at: point, in: fxLayer, scale: bullet.isHeavyShell ? 1.35 : 0.78, cullRect: cull)
            triggerCameraShake(intensity: bullet.isHeavyShell ? 13 : 6.5, duration: 0.22)
            SoundEngine.shared.play(.explosionSmall, volume: 0.74)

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
            if !bullet.isPlayerOwned, let hq = hqNode, !hq.isDestroyed, !hq.isInvincible {
                let destroyed = hq.takeDamage(bullet.damage)
                let hqNow = hq.health
                EffectsFactory.spawnSparks(at: point, in: fxLayer, color: .orange, cullRect: cull)
                EffectsFactory.spawnFloatingText("-\(bullet.damage) HQ", at: CGPoint(x: hq.position.x, y: hq.position.y + 44), color: UIColor(red: 1.0, green: 0.45, blue: 0.16, alpha: 1.0), in: fxLayer)
                SoundEngine.shared.play(.brickHit, volume: 0.72)

                Task { @MainActor in
                    self.hudState?.hqHealth = hqNow
                    self.hudState?.hqUnderAttackFlash = true
                    try? await Task.sleep(nanoseconds: 550_000_000)
                    self.hudState?.hqUnderAttackFlash = false
                }

                if destroyed {
                    triggerDefeat(reason: "COMMAND HQ DESTROYED", explosionPoint: hq.position)
                }
            } else {
                EffectsFactory.spawnSparks(at: point, in: fxLayer, color: .yellow, cullRect: cull)
                SoundEngine.shared.play(.ricochet, volume: 0.45)
            }

        default:
            bullet.removeFromParent()
        }
    }

    // MARK: - Enemy Destruction & 3-Type Supply Drops (HP Kit, Bomb Crate & Weapon Power Core)

    private func destroyEnemy(_ enemy: IsoTankNode, allowDrop: Bool) {
        guard let idx = enemies.firstIndex(where: { $0 === enemy }) else { return }
        enemies.remove(at: idx)

        let pos = enemy.position
        let pts = enemy.scoreValue
        let arch = enemy.archetype ?? .scout
        enemy.removeFromParent()

        currentScore += pts
        enemiesDestroyedCount += 1

        EffectsFactory.spawnExplosion(at: pos, in: fxLayer, scale: 1.35)
        EffectsFactory.spawnFloatingText("+\(pts)", at: CGPoint(x: pos.x, y: pos.y + 32), color: UIColor(red: 1.0, green: 0.90, blue: 0.44, alpha: 1.0), in: fxLayer)
        SoundEngine.shared.play(.explosionSmall, volume: 0.84)

        let scoreSnap = currentScore
        let killsSnap = enemiesDestroyedCount
        Task { @MainActor in
            self.hudState?.score = scoreSnap
            self.hudState?.enemiesDestroyed = killsSnap
        }

        if allowDrop {
            rollSupplyDrop(at: pos, archetype: arch)
        }
    }

    private func rollSupplyDrop(at point: CGPoint, archetype: EnemyArchetype) {
        let roll = Double.random(in: 0...1)
        let baseWeaponChance = stageData.waveConfig.weaponPowerDropChance ?? 0.45
        // Medium tanks have a high drop rate for Weapon Power Core (especially while player is below LV.3!)
        let weaponChance: Double
        if archetype == .medium {
            weaponChance = (weaponLevel < 3) ? min(0.68, baseWeaponChance + 0.18) : 0.25
        } else {
            weaponChance = (weaponLevel < 3) ? 0.16 : 0.08
        }

        let hpChance = stageData.waveConfig.hpKitDropChance
        let bombChance = stageData.waveConfig.bombCrateDropChance

        let dropType: PickupType?
        if roll < weaponChance {
            dropType = .weaponPower
        } else if roll < weaponChance + hpChance {
            dropType = .hpKit
        } else if roll < weaponChance + hpChance + bombChance {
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
        guard !isMatchLocked, pickup.claim(), let player = playerTank else { return }
        pickups.removeAll { $0 === pickup }
        let pos = pickup.position
        pickup.removeFromParent()

        switch pickup.pickupType {
        case .weaponPower:
            SoundEngine.shared.play(.weaponUpgrade, volume: 0.95)
            // Expanding blue-gold energy ring burst around player
            let aura = SKShapeNode(ellipseOf: CGSize(width: 90, height: 56))
            aura.position = player.position
            aura.fillColor = UIColor(red: 0.16, green: 0.78, blue: 1.0, alpha: 0.28)
            aura.strokeColor = UIColor(red: 1.0, green: 0.84, blue: 0.26, alpha: 0.96)
            aura.lineWidth = 4
            aura.glowWidth = 8
            aura.zPosition = 3600
            fxLayer.addChild(aura)
            aura.run(SKAction.sequence([
                SKAction.group([SKAction.scale(to: 2.4, duration: 0.42), SKAction.fadeOut(withDuration: 0.42)]),
                SKAction.removeFromParent()
            ]))

            if weaponLevel < 3 {
                weaponLevel += 1
                let tierLabel = weaponLevel == 2 ? "WEAPON UPGRADED! (LV.2)" : "WEAPON UPGRADED! (MAX LV.3)"
                EffectsFactory.spawnFloatingText(tierLabel, at: CGPoint(x: pos.x, y: pos.y + 38), color: UIColor(red: 0.36, green: 0.94, blue: 1.0, alpha: 1.0), in: fxLayer)
                let lvlSnap = weaponLevel
                Task { @MainActor in
                    HapticManager.shared.pickup()
                    self.hudState?.weaponLevel = lvlSnap
                }
            } else {
                currentScore += 350
                EffectsFactory.spawnFloatingText("MAX WEAPON +350", at: CGPoint(x: pos.x, y: pos.y + 38), color: UIColor(red: 1.0, green: 0.86, blue: 0.34, alpha: 1.0), in: fxLayer)
                let scoreSnap = currentScore
                Task { @MainActor in
                    HapticManager.shared.pickup()
                    self.hudState?.score = scoreSnap
                }
            }

        case .hpKit:
            SoundEngine.shared.play(.pickup, volume: 0.88)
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
            SoundEngine.shared.play(.pickup, volume: 0.88)
            let maxBombs = stageData.playerConfig.maxBombs
            if currentBombs < maxBombs {
                currentBombs += 1
                EffectsFactory.spawnFloatingText("+1 BOMB", at: pos, color: UIColor(red: 1.0, green: 0.62, blue: 0.16, alpha: 1.0), in: fxLayer)
            } else {
                currentScore += 200
                EffectsFactory.spawnFloatingText("MAX BOMBS +200", at: pos, color: UIColor(red: 1.0, green: 0.86, blue: 0.34, alpha: 1.0), in: fxLayer)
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

    // MARK: - Irreversible Victory & Defeat Sequences

    private func triggerBossDefeatedSequence(_ boss: IsoBossNode) {
        // Irreversible state lock: once set to .victory, defeat is strictly impossible!
        guard stageOutcome == nil else { return }
        stageOutcome = .victory

        // 1. Grant immediate absolute invincibility to Player & Command HQ
        playerTank?.isInvincible = true
        playerTank?.physicsBody?.velocity = .zero
        hqNode?.isInvincible = true

        // 2. Neutralize Boss physics & cancel any pending Boss charge laser
        boss.endHeavyCharge()
        boss.physicsBody?.categoryBitMask = PhysicsCategory.none
        lockReticleNode?.isHidden = true

        // 3. Immediately obliterate ALL hostile projectiles & ALL residual enemy units on the entire battlefield!
        let cull = activeCullRect
        activeProjectiles.removeAll { bullet in
            if !bullet.isPlayerOwned {
                EffectsFactory.spawnSparks(at: bullet.position, in: self.fxLayer, cullRect: cull)
                bullet.removeFromParent()
                return true
            }
            return bullet.parent == nil
        }
        let residualEnemies = enemies
        enemies.removeAll()
        for enemy in residualEnemies {
            EffectsFactory.spawnExplosion(at: enemy.position, in: fxLayer, scale: 0.95, cullRect: cull)
            enemy.removeFromParent()
        }

        currentScore += boss.config.scoreValue
        enemiesDestroyedCount += 1

        worldNode.speed = 0.42
        triggerCameraShake(intensity: 22, duration: 1.25)
        SoundEngine.shared.play(.explosionLarge, volume: 1.0)
        Task { @MainActor in
            HapticManager.shared.bossExplosion()
            self.hudState?.bossHealth = 0
        }

        let bossPos = boss.position
        var actions: [SKAction] = []
        for i in 0..<6 {
            let ox = CGFloat.random(in: -78...78)
            let oy = CGFloat.random(in: -56...62)
            actions.append(SKAction.run { [weak self] in
                guard let self else { return }
                EffectsFactory.spawnExplosion(at: CGPoint(x: bossPos.x + ox, y: bossPos.y + oy), in: self.fxLayer, scale: CGFloat.random(in: 1.4...2.2))
                if i % 2 == 0 {
                    SoundEngine.shared.play(.explosionSmall, volume: 0.88)
                }
            })
            actions.append(SKAction.wait(forDuration: 0.14))
        }

        actions.append(SKAction.run { [weak self, weak boss] in
            guard let self else { return }
            EffectsFactory.spawnExplosion(at: bossPos, in: self.fxLayer, scale: 3.1)
            EffectsFactory.spawnBombShockwave(at: bossPos, worldSize: self.worldSize, in: self.fxLayer)
            boss?.removeFromParent()
            self.bossNode = nil
            self.worldNode.speed = 1.0
            SoundEngine.shared.play(.victory, volume: 0.94)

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
        // Irreversible state lock: NEVER overwrite .victory or a prior .defeat!
        guard stageOutcome == nil else { return }
        stageOutcome = .defeat(reason: reason)

        bossNode?.endHeavyCharge()
        playerTank?.physicsBody?.velocity = .zero
        lockReticleNode?.isHidden = true
        EffectsFactory.spawnExplosion(at: explosionPoint, in: fxLayer, scale: 2.4)
        triggerCameraShake(intensity: 16, duration: 0.58)
        SoundEngine.shared.play(.explosionLarge, volume: 0.96)
        SoundEngine.shared.play(.defeat, volume: 0.86)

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

    // MARK: - O(k) Projectile Cleanup & Throttled 15 Hz Isolated Radar Telemetry

    private func cleanupOutOfBoundsProjectiles() {
        let margin: CGFloat = 90
        let maxW = worldSize.width + margin
        let maxH = worldSize.height + margin
        activeProjectiles.removeAll { node in
            if node.parent == nil { return true }
            if node.position.x < -margin || node.position.x > maxW ||
                node.position.y < -margin || node.position.y > maxH {
                node.removeFromParent()
                return true
            }
            return false
        }
    }

    private func syncRadarToHUD() {
        var blips: [RadarBlip] = []
        blips.reserveCapacity(enemies.count + pickups.count + 3)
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
        for (idx, pickup) in pickups.enumerated() where pickup.parent != nil {
            let (nx, ny) = norm(pickup.position)
            blips.append(RadarBlip(id: "p_\(idx)", normalizedX: nx, normalizedY: ny, kind: .pickup))
        }

        // Only publish bossCountdown to main HUD when the displayed whole second changes (1 Hz)
        let wholeSec = max(0, Int(ceil(bossCountdownRemaining)))
        let shouldUpdateClock = (wholeSec != lastPublishedCountdownSec)
        if shouldUpdateClock {
            lastPublishedCountdownSec = wholeSec
        }
        let countdownSnap = bossCountdownRemaining

        Task { @MainActor in
            self.hudState?.radarState.blips = blips
            if shouldUpdateClock {
                self.hudState?.bossCountdown = countdownSnap
            }
        }
    }
}
