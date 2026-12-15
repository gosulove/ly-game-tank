import SpriteKit
import UIKit

/// True 2.5D 45° Isometric Full-Screen Battlefield Engine (Build #3 — STAGE 1-1: OPERATION CROSSING).
/// - Strictly unified ±30° isometric crossroads, angled water canal & perpendicular concrete bridges
/// - 1.6x enlarged painterly 16-direction Option 02 tank (hull + independent smart-tracking dual-30mm turret)
/// - Smooth SKCameraNode follow, continuous rigid-body movement, dynamic Y-sorted Z-order, and 45s IRON BEHEMOTH Boss.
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
    private var lockReticleNode: SKShapeNode?

    // MARK: - 360° Analog Input State
    private var joystickVector: CGVector = .zero
    private var isFiringHeld: Bool = false

    // MARK: - Timers & Mission Counters
    private var lastUpdateTime: TimeInterval = 0
    private var matchElapsed: TimeInterval = 0
    private var bossCountdownRemaining: TimeInterval = 45.0
    private var enemySpawnTimer: TimeInterval = 0.9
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
        self.scaleMode = .resizeFill
        self.backgroundColor = UIColor(red: 78 / 255, green: 69 / 255, blue: 54 / 255, alpha: 1.0)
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

    /// Tunes camera FOV so our 1.6x enlarged 148pt player tank spans ~1/6 of iPhone width with commanding detail.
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
        triggerCameraShake(intensity: 24, duration: 0.58)

        actorLayer.enumerateChildNodes(withName: "enemy_bullet") { node, _ in
            EffectsFactory.spawnSparks(at: node.position, in: self.fxLayer)
            node.removeFromParent()
        }

        let snapshot = enemies
        for enemy in snapshot {
            destroyEnemy(enemy, allowDrop: true)
        }

        if let boss = bossNode, !boss.isEntering {
            let blastDamage = 185
            EffectsFactory.spawnExplosion(at: boss.position, in: fxLayer, scale: 1.9)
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
        lockReticleNode = nil

        lastUpdateTime = 0
        matchElapsed = 0
        bossCountdownRemaining = stageData.bossTriggerSeconds
        enemySpawnTimer = 0.85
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

        // World boundary collider
        let borderNode = SKNode()
        let borderBody = SKPhysicsBody(edgeLoopFrom: CGRect(origin: .zero, size: worldSize))
        borderBody.friction = 0
        borderBody.restitution = 0
        borderBody.categoryBitMask = PhysicsCategory.worldBorder
        borderBody.collisionBitMask = PhysicsCategory.player | PhysicsCategory.enemy | PhysicsCategory.boss
        borderBody.contactTestBitMask = PhysicsCategory.playerBullet | PhysicsCategory.enemyBullet
        borderNode.physicsBody = borderBody
        physicsLayer.addChild(borderNode)

        // Build unified 45° isometric crossroads, angled canal + concrete bridges, craters & oil barrels
        IsometricEnvironmentBuilder.buildGroundAndRoads(
            stage: stageData,
            groundLayer: groundLayer,
            physicsLayer: physicsLayer,
            actorLayer: actorLayer
        )

        buildStructures()

        // Allied Command HQ Bunker with spinning radar dish
        let hq = CommandHQNode(position: stageData.hqPosition.cgPoint)
        actorLayer.addChild(hq)
        self.hqNode = hq

        // Tactical smart-lock indicator ring (appears lightly under locked hostile in forward arc)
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

        // Opening enemy scouts rolling across the two 45° concrete bridges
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
                actorLayer.addChild(DestructibleStructureNode(kind: .brickRuin, position: pt, hp: item.hp))
            case "sandbag":
                actorLayer.addChild(DestructibleStructureNode(kind: .sandbag, position: pt, hp: item.hp))
            case "hedgehog":
                actorLayer.addChild(SteelHedgehogNode(position: pt))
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
        // Face NW up Avenue B (+150° = 5*pi/6) directly toward Central Crossroads & Main Bridge!
        let initialFacing: CGFloat = 5.0 * .pi / 6.0
        tank.hullAngle = initialFacing
        tank.turretAngle = initialFacing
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

    // MARK: - 360° Free Player Movement + Forward-Cone Smart Turret Assist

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
            if player.treadDistanceAccum >= 22.0 {
                player.treadDistanceAccum = 0
                EffectsFactory.spawnTreadMarks(at: player.position, angle: player.hullAngle, trackHalfSpan: 21.0, in: groundLayer)
            }
        } else {
            player.physicsBody?.velocity = .zero
        }

        // Smart Forward-Cone Auto-Tracking Turret (locks onto closest enemy in ±52° forward sector within 600pt)
        let (targetAngle, lockedPos) = preferredPlayerTurretTarget(for: player)
        let turretDelta = IsoAngleMath.shortestAngleDelta(from: player.turretAngle, to: targetAngle)
        player.turretAngle += turretDelta * min(1.0, CGFloat(dt) * 18.0)

        if let lockPt = lockedPos {
            lockReticleNode?.isHidden = false
            lockReticleNode?.position = CGPoint(x: lockPt.x, y: lockPt.y - 16)
        } else {
            lockReticleNode?.isHidden = true
        }

        if isFiringHeld && player.fireTimer <= 0 {
            attemptPlayerFire()
        }
    }

    private func preferredPlayerTurretTarget(for player: IsoTankNode) -> (CGFloat, CGPoint?) {
        let baseAngle = player.hullAngle
        let maxAssistRange: CGFloat = 600.0
        let maxAssistCone: CGFloat = 0.92 // ~52 degrees on each side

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

        EffectsFactory.spawnMuzzleFlash(at: muzzle, aimAngle: aim, in: fxLayer, scale: 1.08)
        EffectsFactory.spawnShellCasing(at: player.shellEjectionPosition(), aimAngle: aim, in: fxLayer)
        player.playTurretRecoil()
        SoundEngine.shared.play(.playerFire, volume: 0.76)
        Task { @MainActor in
            HapticManager.shared.fire()
        }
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
        enemy.hullAngle = -.pi / 6.0 // SE along Avenue B crossing bridges!
        enemy.aiMoveAngle = -.pi / 6.0
        enemy.fireTimer = Double.random(in: 0.9...1.8)
        enemy.aiDecisionTimer = Double.random(in: 0.35...0.9)
        enemy.zPosition = IsoAngleMath.dynamicZ(forY: point.y)
        actorLayer.addChild(enemy)
        enemies.append(enemy)

        EffectsFactory.spawnDeploymentFlash(at: point, in: fxLayer)
    }

    // MARK: - 45° Angled Canal & Bridge-Aware Enemy AI

    private func updateEnemies(dt: TimeInterval) {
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
            if enemy.treadDistanceAccum >= 32.0 {
                enemy.treadDistanceAccum = 0
                EffectsFactory.spawnTreadMarks(at: enemy.position, angle: enemy.hullAngle, trackHalfSpan: 17.0, in: groundLayer)
            }

            if enemy.fireTimer <= 0 {
                fireEnemyShell(from: enemy)
                enemy.fireTimer = enemy.fireCooldown * Double.random(in: 0.84...1.24)
            }
        }
    }

    /// Computes signed perpendicular distance from the angled canal center line (positive = NW enemy bank).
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
        // Cross SE along Avenue B (-30°: dx = +0.866, dy = -0.5) past the bridge deck
        return canal.bridges.map { b in
            let off = CGFloat(b.offsetAlongCanal)
            let bx = CGFloat(canal.originX) + off * cosA
            let by = CGFloat(canal.originY) + off * sinA
            return CGPoint(x: bx + 115.0 * 0.866, y: by - 115.0 * 0.5)
        }
    }

    private func computeEnemySteeringAngle(for enemy: IsoTankNode) -> CGFloat {
        // If still on NW bank of the 45° canal, navigate smoothly across the nearest concrete bridge!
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

        // Crossed bridge: flank into Crossroads to engage Player or Command HQ
        let targetPoint: CGPoint
        if let player = playerTank, Double.random(in: 0...1) < 0.74 {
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
        if let player = playerTank, hypot(player.position.x - enemy.position.x, player.position.y - enemy.position.y) < 720 {
            targetPos = player.position
        } else if let hq = hqNode, hypot(hq.position.x - enemy.position.x, hq.position.y - enemy.position.y) < 660 {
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

        EffectsFactory.spawnMuzzleFlash(at: muzzle, aimAngle: aim, in: fxLayer, scale: 0.88)
        SoundEngine.shared.play(.enemyFire, volume: 0.44)
    }

    // MARK: - Phase 2: IRON BEHEMOTH Boss Breach Across 45° Central Concrete Bridge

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
        guard !bossSpawned, !isMatchEnded else { return }
        bossSpawned = true

        let boss = IsoBossNode(config: stageData.bossConfig)
        boss.position = stageData.bossSpawn.cgPoint
        boss.headingAngle = -.pi / 6.0 // Rolling SE along Avenue B across Main Concrete Bridge #1!
        boss.zPosition = IsoAngleMath.dynamicZ(forY: boss.position.y)
        actorLayer.addChild(boss)
        self.bossNode = boss

        Task { @MainActor in
            self.hudState?.isBossWarningActive = false
            self.hudState?.isBossActive = true
            self.hudState?.bossHealth = boss.health
            self.hudState?.bossMaxHealth = boss.maxHealth
        }

        // Roll across Concrete Bridge #1 straight into the NW approach of the Central Crossroads Plaza!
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

        if boss.isEntering {
            boss.treadDistanceAccum += 150 * CGFloat(dt)
            if boss.treadDistanceAccum >= 26 {
                boss.treadDistanceAccum = 0
                EffectsFactory.spawnTreadMarks(at: boss.position, angle: -.pi / 6.0, trackHalfSpan: 48, in: groundLayer)
            }
            return
        }

        // Armored patrol parallel to the +30° Avenue A axis across the upper Crossroads plaza
        if !boss.isChargingHeavy {
            boss.patrolPhase += CGFloat(dt) * 0.65
            let center = CGPoint(x: 960, y: 900)
            let sway = sin(boss.patrolPhase) * 190.0
            let nextPos = CGPoint(x: center.x + sway * 0.866, y: center.y + sway * 0.5)
            let moveDist = hypot(nextPos.x - boss.position.x, nextPos.y - boss.position.y)
            boss.position = nextPos
            boss.treadDistanceAccum += moveDist
            if boss.treadDistanceAccum >= 28 {
                boss.treadDistanceAccum = 0
                EffectsFactory.spawnTreadMarks(at: boss.position, angle: .pi / 6.0, trackHalfSpan: 46, in: groundLayer)
            }
        }

        if let player = playerTank {
            let aim = atan2(player.position.y - boss.position.y, player.position.x - boss.position.x)
            let delta = IsoAngleMath.shortestAngleDelta(from: boss.headingAngle, to: aim)
            boss.headingAngle += delta * min(1.0, CGFloat(dt) * 3.8)
        }

        // Progressive Boss damage VFX (sparks <65%, black smoke plumes <35%)
        let hpFrac = boss.healthFraction
        if hpFrac < 0.65 {
            boss.damageSmokeTimer -= dt
            let interval: TimeInterval = hpFrac < 0.35 ? 0.13 : 0.28
            if boss.damageSmokeTimer <= 0 {
                boss.damageSmokeTimer = interval
                let ox = CGFloat.random(in: -70...70)
                let oy = CGFloat.random(in: -44...52)
                let pt = CGPoint(x: boss.position.x + ox, y: boss.position.y + oy)
                EffectsFactory.spawnSparks(at: pt, in: fxLayer)
                if hpFrac < 0.35 {
                    EffectsFactory.spawnDamageSmoke(at: pt, in: fxLayer)
                }
            }
        }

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

        if boss.spreadTimer <= 0 {
            fireBossFanSpread(boss)
            boss.spreadTimer = boss.config.spreadCooldown
        }
    }

    private func fireBossFanSpread(_ boss: IsoBossNode) {
        let speed: CGFloat = 460.0
        let target = playerTank?.position ?? stageData.hqPosition.cgPoint
        let aim = atan2(target.y - boss.position.y, target.x - boss.position.x)

        let shots: [(CGPoint, CGFloat)] = [
            (boss.leftCannonMuzzleWorldPos, aim - 0.30),
            (boss.mainCannonMuzzleWorldPos, aim),
            (boss.rightCannonMuzzleWorldPos, aim + 0.30)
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
            EffectsFactory.spawnMuzzleFlash(at: muzzle, aimAngle: angle, in: fxLayer, scale: 1.25)
        }
        SoundEngine.shared.play(.enemyFire, volume: 0.82)
    }

    private func fireBossHeavyCannon(_ boss: IsoBossNode) {
        boss.endHeavyCharge()
        let origin = boss.mainCannonMuzzleWorldPos
        let target = playerTank?.position ?? stageData.hqPosition.cgPoint
        let aim = atan2(target.y - origin.y, target.x - origin.x)
        let heavySpeed: CGFloat = 580.0
        let vel = CGVector(dx: cos(aim) * heavySpeed, dy: sin(aim) * heavySpeed)

        let heavyShell = ProjectileNode(
            isPlayerOwned: false,
            isHeavyShell: true,
            damage: boss.config.heavyBulletDamage,
            velocity: vel,
            startPosition: origin
        )
        actorLayer.addChild(heavyShell)
        EffectsFactory.spawnMuzzleFlash(at: origin, aimAngle: aim, in: fxLayer, scale: 2.1)
        triggerCameraShake(intensity: 10, duration: 0.28)
        SoundEngine.shared.play(.explosionSmall, volume: 0.92)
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
            b.zPosition = IsoAngleMath.dynamicZ(forY: b.position.y, bias: 14)
            vehiclePoints.append(b.position)
        }
        for pk in pickups {
            pk.zPosition = IsoAngleMath.dynamicZ(forY: pk.position.y, bias: -6)
        }

        for bush in bushes {
            let inside = vehiclePoints.contains {
                hypot($0.x - bush.position.x, $0.y - bush.position.y) < 78.0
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
                    EffectsFactory.spawnExplosion(at: structure.position, in: fxLayer, scale: 1.0)
                } else {
                    EffectsFactory.spawnSparks(at: point, in: fxLayer, color: UIColor(red: 0.88, green: 0.50, blue: 0.28, alpha: 1.0))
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
                SoundEngine.shared.play(.brickHit, volume: 0.52)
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
                SoundEngine.shared.play(.brickHit, volume: 0.50)
            }

        case PhysicsCategory.player:
            guard !bullet.isPlayerOwned, let player = targetBody.node as? IsoTankNode else {
                bullet.removeFromParent()
                return
            }
            bullet.removeFromParent()
            let destroyed = player.takeDamage(bullet.damage)
            EffectsFactory.spawnExplosion(at: point, in: fxLayer, scale: bullet.isHeavyShell ? 1.35 : 0.78)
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

    // MARK: - Victory & Defeat

    private func triggerBossDefeatedSequence(_ boss: IsoBossNode) {
        guard !isMatchEnded else { return }
        isMatchEnded = true
        boss.endHeavyCharge()
        boss.physicsBody?.categoryBitMask = PhysicsCategory.none
        lockReticleNode?.isHidden = true

        actorLayer.enumerateChildNodes(withName: "enemy_bullet") { node, _ in
            node.removeFromParent()
        }

        currentScore += boss.config.scoreValue
        enemiesDestroyedCount += 1

        worldNode.speed = 0.42
        triggerCameraShake(intensity: 22, duration: 1.25)
        SoundEngine.shared.play(.explosionLarge, volume: 1.0)
        Task { @MainActor in
            HapticManager.shared.bossExplosion()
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

    // MARK: - Cleanup & Radar Telemetry

    private func cleanupOutOfBoundsProjectiles() {
        let margin: CGFloat = 90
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
