import SpriteKit
import UIKit

/// Core 2.5D Military Tactical SpriteKit Battle Scene for STAGE 1-1.
/// Handles tile map construction, Corner Sliding tank navigation, dual-barrel firing,
/// enemy wave AI, tactical BOMB shockwaves, 45-second IRON BEHEMOTH Boss sequence,
/// live radar telemetry, and victory/defeat states.
final class BattleScene: SKScene, SKPhysicsContactDelegate {

    // MARK: - Constants & Configuration
    private let tileSize: CGFloat = 48.0
    private var stageData: StageMapData
    private weak var hudState: GameHUDState?

    // MARK: - Scene Hierarchy
    private let worldNode = SKNode()
    private let groundLayer = SKNode()
    private let tileLayer = SKNode()
    private let entityLayer = SKNode()
    private let fxLayer = SKNode()

    // MARK: - Map Grid State
    private var blockingGrid: [[Bool]] = []
    private var destructibleTiles: [String: DestructibleTileNode] = [:]
    private var bushTiles: [BushTileNode] = []
    private var hqNode: HQTileNode?
    private var bossGateLeft: SKShapeNode?
    private var bossGateRight: SKShapeNode?

    // MARK: - Active Entities
    private var playerTank: TankNode?
    private var enemies: [TankNode] = []
    private var bossNode: BossNode?
    private var pickups: [PickupNode] = []

    // MARK: - Input State
    private var inputDirection: Direction?
    private var isFiringHeld: Bool = false

    // MARK: - Timers & Match State
    private var lastUpdateTime: TimeInterval = 0
    private var matchElapsed: TimeInterval = 0
    private var bossCountdownRemaining: TimeInterval = 45.0
    private var enemySpawnTimer: TimeInterval = 1.2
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
        let sceneSize = CGSize(
            width: CGFloat(stage.gridColumns) * 48.0,
            height: CGFloat(stage.gridRows) * 48.0
        )
        super.init(size: sceneSize)
        self.scaleMode = .aspectFit
        self.backgroundColor = UIColor(red: 24 / 255, green: 28 / 255, blue: 31 / 255, alpha: 1.0)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMove(to view: SKView) {
        super.didMove(to: view)
        physicsWorld.gravity = .zero
        physicsWorld.contactDelegate = self

        setupLayers()
        startNewMission()
    }

    private func setupLayers() {
        removeAllChildren()
        worldNode.removeAllChildren()
        groundLayer.removeAllChildren()
        tileLayer.removeAllChildren()
        entityLayer.removeAllChildren()
        fxLayer.removeAllChildren()

        addChild(worldNode)
        worldNode.addChild(groundLayer)
        worldNode.addChild(tileLayer)
        worldNode.addChild(entityLayer)
        worldNode.addChild(fxLayer)

        // World boundary physics edge
        let borderBody = SKPhysicsBody(edgeLoopFrom: CGRect(origin: .zero, size: size))
        borderBody.categoryBitMask = PhysicsCategory.worldBorder
        borderBody.collisionBitMask = PhysicsCategory.none
        borderBody.contactTestBitMask = PhysicsCategory.playerBullet | PhysicsCategory.enemyBullet
        self.physicsBody = borderBody
    }

    // MARK: - Public Controls (Called from SwiftUI/UIKit Controller)

    func setMoveDirection(_ direction: Direction?) {
        inputDirection = direction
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

        EffectsFactory.spawnBombShockwave(at: player.position, sceneSize: size, in: fxLayer)
        shakeScreen(intensity: 14, duration: 0.45)

        // 1. Instantly purge all hostile projectiles
        entityLayer.enumerateChildNodes(withName: "enemy_bullet") { node, _ in
            EffectsFactory.spawnSparks(at: node.position, in: self.fxLayer)
            node.removeFromParent()
        }

        // 2. Obliterate all regular enemy tanks on the battlefield
        let enemiesSnapshot = enemies
        for enemy in enemiesSnapshot {
            destroyEnemy(enemy, allowDrop: true)
        }

        // 3. Heavy shockwave blast damage to Boss if active
        if let boss = bossNode, !boss.isEntering {
            let blastDamage = 160
            EffectsFactory.spawnExplosion(at: boss.position, in: fxLayer, scale: 1.5)
            EffectsFactory.spawnFloatingText("-\(blastDamage) BLAST", at: CGPoint(x: boss.position.x, y: boss.position.y + 42), color: .orange, in: fxLayer)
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
        // Reload Stage JSON so hot-swapped map edits apply immediately on restart
        stageData = MapLoader.shared.loadStage(named: "stage_1_1")
        startNewMission()
    }

    // MARK: - Mission Initialization

    private func startNewMission() {
        groundLayer.removeAllChildren()
        tileLayer.removeAllChildren()
        entityLayer.removeAllChildren()
        fxLayer.removeAllChildren()

        worldNode.position = .zero
        worldNode.speed = 1.0
        worldNode.isPaused = false
        physicsWorld.speed = 1.0

        destructibleTiles.removeAll()
        bushTiles.removeAll()
        enemies.removeAll()
        pickups.removeAll()
        bossNode = nil
        hqNode = nil

        lastUpdateTime = 0
        matchElapsed = 0
        bossCountdownRemaining = stageData.bossTriggerSeconds
        enemySpawnTimer = 0.85
        radarSyncTimer = 0
        bossTriggered = false
        bossSpawned = false
        isMatchEnded = false
        isBattlePaused = false
        inputDirection = nil
        isFiringHeld = false

        currentScore = 0
        currentBombs = stageData.playerConfig.initialBombs
        enemiesDestroyedCount = 0

        buildTerrainMap()
        buildBossArmoredGate()
        spawnPlayerTank()

        // Spawn two opening scouts immediately for instant action
        spawnEnemy(at: stageData.enemySpawns.first ?? GridCoord(col: 1, row: 0), forcedType: .scout)
        if stageData.enemySpawns.count > 2 {
            spawnEnemy(at: stageData.enemySpawns[2], forcedType: .scout)
        }

        let stageSnapshot = stageData
        Task { @MainActor in
            self.hudState?.reset(from: stageSnapshot)
        }
        syncRadarToHUD()
    }

    private func buildTerrainMap() {
        let rows = stageData.gridRows
        let cols = stageData.gridColumns
        blockingGrid = Array(repeating: Array(repeating: false, count: cols), count: rows)

        let groundTex = AssetManager.shared.tileTexture(named: "tile_ground")

        for r in 0..<rows {
            for c in 0..<cols {
                let pt = worldPoint(forCol: c, row: r)

                let ground = SKSpriteNode(texture: groundTex, size: CGSize(width: tileSize, height: tileSize))
                ground.position = pt
                ground.zPosition = 0
                groundLayer.addChild(ground)

                let rawCode = stageData.grid[r][c]
                let type = TileType(rawValue: rawCode) ?? .ground
                let coord = GridCoord(col: c, row: r)

                switch type {
                case .ground:
                    break
                case .brick, .sandbag:
                    let tile = DestructibleTileNode(type: type, coord: coord, tileSize: tileSize)
                    tile.position = pt
                    tileLayer.addChild(tile)
                    destructibleTiles[tileKey(col: c, row: r)] = tile
                    blockingGrid[r][c] = true
                case .steel:
                    let steel = SteelTileNode(coord: coord, tileSize: tileSize)
                    steel.position = pt
                    tileLayer.addChild(steel)
                    blockingGrid[r][c] = true
                case .water:
                    let water = WaterTileNode(coord: coord, tileSize: tileSize)
                    water.position = pt
                    tileLayer.addChild(water)
                    blockingGrid[r][c] = true
                case .bush:
                    let bush = BushTileNode(coord: coord, tileSize: tileSize)
                    bush.position = pt
                    tileLayer.addChild(bush)
                    bushTiles.append(bush)
                case .hqEagle:
                    let hq = HQTileNode(coord: coord, tileSize: tileSize)
                    hq.position = pt
                    tileLayer.addChild(hq)
                    self.hqNode = hq
                    blockingGrid[r][c] = true
                }
            }
        }
    }

    private func buildBossArmoredGate() {
        let gateY = size.height - 6
        let gateCenterX = worldPoint(forCol: stageData.bossSpawn.col, row: 0).x
        let halfW = tileSize * 1.45

        let leftLeaf = SKShapeNode(rectOf: CGSize(width: halfW, height: 12), cornerRadius: 2)
        leftLeaf.fillColor = UIColor(red: 46 / 255, green: 52 / 255, blue: 56 / 255, alpha: 1.0)
        leftLeaf.strokeColor = UIColor(red: 230 / 255, green: 81 / 255, blue: 0 / 255, alpha: 0.9)
        leftLeaf.lineWidth = 2.0
        leftLeaf.position = CGPoint(x: gateCenterX - halfW * 0.5, y: gateY)
        leftLeaf.zPosition = 48
        tileLayer.addChild(leftLeaf)
        self.bossGateLeft = leftLeaf

        let rightLeaf = SKShapeNode(rectOf: CGSize(width: halfW, height: 12), cornerRadius: 2)
        rightLeaf.fillColor = UIColor(red: 46 / 255, green: 52 / 255, blue: 56 / 255, alpha: 1.0)
        rightLeaf.strokeColor = UIColor(red: 230 / 255, green: 81 / 255, blue: 0 / 255, alpha: 0.9)
        rightLeaf.lineWidth = 2.0
        rightLeaf.position = CGPoint(x: gateCenterX + halfW * 0.5, y: gateY)
        rightLeaf.zPosition = 48
        tileLayer.addChild(rightLeaf)
        self.bossGateRight = rightLeaf
    }

    private func spawnPlayerTank() {
        let cfg = stageData.playerConfig
        let tank = TankNode(
            isPlayer: true,
            archetype: nil,
            assetName: cfg.vehicleAsset,
            size: CGSize(width: tileSize * 0.94, height: tileSize * 0.94),
            health: cfg.initialArmor,
            maxHealth: cfg.initialArmor,
            moveSpeed: CGFloat(cfg.moveSpeedTilesPerSec) * tileSize,
            fireCooldown: cfg.fireCooldown,
            bulletSpeed: CGFloat(cfg.bulletSpeedTilesPerSec) * tileSize,
            bulletDamage: cfg.bulletDamage,
            scoreValue: 0
        )
        tank.position = worldPoint(forCol: stageData.playerSpawn.col, row: stageData.playerSpawn.row)
        tank.facing = .up
        tank.invulnerableTimer = 1.5
        entityLayer.addChild(tank)
        self.playerTank = tank
        EffectsFactory.spawnTeleportFlash(at: tank.position, in: fxLayer)
    }

    // MARK: - Coordinate Helpers

    /// Converts top-down JSON row (0 = North/top) & col (0 = West/left) into SpriteKit center point.
    private func worldPoint(forCol col: Int, row: Int) -> CGPoint {
        let x = (CGFloat(col) + 0.5) * tileSize
        let y = (CGFloat(stageData.gridRows - 1 - row) + 0.5) * tileSize
        return CGPoint(x: x, y: y)
    }

    private func gridCoord(for point: CGPoint) -> GridCoord {
        let col = Int(floor(point.x / tileSize))
        let rowFromBottom = Int(floor(point.y / tileSize))
        let row = (stageData.gridRows - 1) - rowFromBottom
        return GridCoord(col: col, row: row)
    }

    private func tileKey(col: Int, row: Int) -> String {
        "\(col)_\(row)"
    }

    private func isTileBlocked(col: Int, row: Int) -> Bool {
        if col < 0 || col >= stageData.gridColumns || row < 0 || row >= stageData.gridRows {
            return true
        }
        return blockingGrid[row][col]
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
        updateBushOpacity()
        cleanupOutOfBoundsProjectiles()

        radarSyncTimer += dt
        if radarSyncTimer >= 0.08 {
            radarSyncTimer = 0
            syncRadarToHUD()
        }
    }

    // MARK: - Player Movement with Corner Sliding & Rapid Dual-Barrel Fire

    private func updatePlayer(dt: TimeInterval) {
        guard let player = playerTank else { return }
        player.fireTimer = max(0, player.fireTimer - dt)
        player.invulnerableTimer = max(0, player.invulnerableTimer - dt)

        if let dir = inputDirection {
            player.facing = dir
            moveTankWithCornerSlide(player, direction: dir, dt: dt)
        }

        if isFiringHeld && player.fireTimer <= 0 {
            attemptPlayerFire()
        }
    }

    private func attemptPlayerFire() {
        guard let player = playerTank, player.fireTimer <= 0 else { return }
        player.fireTimer = player.fireCooldown

        let muzzle = player.nextMuzzleWorldPosition()
        let v = player.facing.vector
        let velocity = CGVector(dx: v.dx * player.bulletSpeed, dy: v.dy * player.bulletSpeed)

        let bullet = ProjectileNode(
            isPlayerOwned: true,
            isHeavyShell: false,
            damage: player.bulletDamage,
            velocity: velocity,
            startPosition: muzzle
        )
        entityLayer.addChild(bullet)

        EffectsFactory.spawnMuzzleFlash(at: muzzle, rotation: player.zRotation, in: fxLayer, scale: 0.9)
        player.playRecoil()
        SoundEngine.shared.play(.playerFire, volume: 0.72)
        Task { @MainActor in
            HapticManager.shared.fire()
        }
    }

    /// Moves a tank smoothly while applying Corner Sliding so edges never snag on 90° brick corners.
    @discardableResult
    private func moveTankWithCornerSlide(_ tank: TankNode, direction: Direction, dt: TimeInterval) -> Bool {
        let step = tank.moveSpeed * CGFloat(dt)
        let vec = direction.vector
        let halfW = tank.size.width * 0.37
        let halfH = tank.size.height * 0.37

        let proposed = CGPoint(x: tank.position.x + vec.dx * step, y: tank.position.y + vec.dy * step)

        if canTankOccupy(center: proposed, halfW: halfW, halfH: halfH, ignoreTank: tank) {
            tank.position = proposed
            return true
        }

        // Corner Sliding: only active for Player (or gentle align for enemies)
        let slideTolerance = tileSize * 0.38
        if direction == .up || direction == .down {
            // Check nearest open column center left/right within tolerance
            let currentCol = Int(floor(tank.position.x / tileSize))
            let colCenter = (CGFloat(currentCol) + 0.5) * tileSize
            let candidates = [colCenter, colCenter - tileSize, colCenter + tileSize]
            for targetX in candidates {
                let delta = targetX - tank.position.x
                if abs(delta) > 0.5 && abs(delta) <= slideTolerance {
                    let testForward = CGPoint(x: targetX, y: proposed.y)
                    if canTankOccupy(center: testForward, halfW: halfW, halfH: halfH, ignoreTank: tank) {
                        let nudge = (delta > 0 ? 1.0 : -1.0) * min(abs(delta), step * 1.15)
                        let nudgedPos = CGPoint(x: tank.position.x + nudge, y: tank.position.y)
                        if canTankOccupy(center: nudgedPos, halfW: halfW, halfH: halfH, ignoreTank: tank) {
                            tank.position = nudgedPos
                            return true
                        }
                    }
                }
            }
        } else {
            // Moving left/right: nudge vertically toward nearest open row center
            let currentRowBottom = Int(floor(tank.position.y / tileSize))
            let rowCenter = (CGFloat(currentRowBottom) + 0.5) * tileSize
            let candidates = [rowCenter, rowCenter - tileSize, rowCenter + tileSize]
            for targetY in candidates {
                let delta = targetY - tank.position.y
                if abs(delta) > 0.5 && abs(delta) <= slideTolerance {
                    let testForward = CGPoint(x: proposed.x, y: targetY)
                    if canTankOccupy(center: testForward, halfW: halfW, halfH: halfH, ignoreTank: tank) {
                        let nudge = (delta > 0 ? 1.0 : -1.0) * min(abs(delta), step * 1.15)
                        let nudgedPos = CGPoint(x: tank.position.x, y: tank.position.y + nudge)
                        if canTankOccupy(center: nudgedPos, halfW: halfW, halfH: halfH, ignoreTank: tank) {
                            tank.position = nudgedPos
                            return true
                        }
                    }
                }
            }
        }
        return false
    }

    private func canTankOccupy(center: CGPoint, halfW: CGFloat, halfH: CGFloat, ignoreTank: TankNode) -> Bool {
        // World bounds
        if center.x - halfW < 2 || center.x + halfW > size.width - 2 ||
            center.y - halfH < 2 || center.y + halfH > size.height - 2 {
            return false
        }

        // Check all 4 corners against blocking grid
        let corners = [
            CGPoint(x: center.x - halfW, y: center.y - halfH),
            CGPoint(x: center.x + halfW, y: center.y - halfH),
            CGPoint(x: center.x - halfW, y: center.y + halfH),
            CGPoint(x: center.x + halfW, y: center.y + halfH)
        ]
        for pt in corners {
            let gc = gridCoord(for: pt)
            if isTileBlocked(col: gc.col, row: gc.row) {
                return false
            }
        }

        // Prevent tanks overlapping each other
        let rect = CGRect(x: center.x - halfW, y: center.y - halfH, width: halfW * 2, height: halfH * 2)
        if let player = playerTank, player !== ignoreTank {
            let pRect = player.frame.insetBy(dx: 8, dy: 8)
            if rect.intersects(pRect) { return false }
        }
        for enemy in enemies where enemy !== ignoreTank {
            let eRect = enemy.frame.insetBy(dx: 8, dy: 8)
            if rect.intersects(eRect) { return false }
        }
        if let boss = bossNode {
            let bRect = boss.frame.insetBy(dx: 14, dy: 14)
            if rect.intersects(bRect) { return false }
        }

        return true
    }

    // MARK: - Phase 1 Wave Spawning & Phase 2 45-Second Boss Trigger

    private func updateWaveAndBossCountdown(dt: TimeInterval) {
        if !bossTriggered {
            bossCountdownRemaining = max(0, bossCountdownRemaining - dt)

            if bossCountdownRemaining <= 0 {
                triggerBossIncomingSequence()
                return
            }

            // Spawn regular scout & medium waves
            enemySpawnTimer -= dt
            if enemySpawnTimer <= 0 && enemies.count < stageData.waveConfig.maxConcurrentEnemies {
                if let spawn = selectAvailableEnemySpawn() {
                    let isScout = Double.random(in: 0...1) < stageData.waveConfig.scoutRatio
                    spawnEnemy(at: spawn, forcedType: isScout ? .scout : .medium)
                }
                let progress = 1.0 - (bossCountdownRemaining / max(1.0, stageData.bossTriggerSeconds))
                let interval = stageData.waveConfig.spawnIntervalSeconds -
                    (stageData.waveConfig.spawnIntervalSeconds - stageData.waveConfig.minSpawnIntervalSeconds) * progress
                enemySpawnTimer = max(stageData.waveConfig.minSpawnIntervalSeconds, interval)
            }
        }
    }

    private func selectAvailableEnemySpawn() -> GridCoord? {
        let shuffled = stageData.enemySpawns.shuffled()
        for coord in shuffled {
            let pt = worldPoint(forCol: coord.col, row: coord.row)
            let occupied = enemies.contains { hypot($0.position.x - pt.x, $0.position.y - pt.y) < tileSize * 1.1 }
            if !occupied { return coord }
        }
        return nil
    }

    private func spawnEnemy(at coord: GridCoord, forcedType: EnemyArchetype) {
        let cfg = (forcedType == .scout) ? stageData.waveConfig.enemies.scout : stageData.waveConfig.enemies.medium
        let sizeFactor: CGFloat = (forcedType == .scout) ? 0.88 : 0.96

        let enemy = TankNode(
            isPlayer: false,
            archetype: forcedType,
            assetName: cfg.asset,
            size: CGSize(width: tileSize * sizeFactor, height: tileSize * sizeFactor),
            health: cfg.maxHealth,
            maxHealth: cfg.maxHealth,
            moveSpeed: CGFloat(cfg.moveSpeedTilesPerSec) * tileSize,
            fireCooldown: cfg.fireCooldown,
            bulletSpeed: CGFloat(cfg.bulletSpeedTilesPerSec) * tileSize,
            bulletDamage: cfg.bulletDamage,
            scoreValue: cfg.scoreValue
        )
        enemy.position = worldPoint(forCol: coord.col, row: coord.row)
        enemy.facing = .down
        enemy.fireTimer = Double.random(in: 0.7...1.5)
        enemy.aiTurnTimer = Double.random(in: 1.2...2.6)
        entityLayer.addChild(enemy)
        enemies.append(enemy)

        EffectsFactory.spawnTeleportFlash(at: enemy.position, in: fxLayer)
    }

    // MARK: - Enemy Tactical AI

    private func updateEnemies(dt: TimeInterval) {
        for enemy in enemies {
            enemy.fireTimer -= dt
            enemy.aiTurnTimer -= dt

            let moved = moveTankWithCornerSlide(enemy, direction: enemy.facing, dt: dt)
            enemy.updateHealthBarOrientation()

            if !moved || enemy.aiTurnTimer <= 0 {
                enemy.facing = pickSmartEnemyDirection(for: enemy)
                enemy.aiTurnTimer = Double.random(in: 1.3...2.9)
            }

            if enemy.fireTimer <= 0 {
                fireEnemyBullet(from: enemy)
                enemy.fireTimer = enemy.fireCooldown * Double.random(in: 0.82...1.22)
            }
        }
    }

    private func pickSmartEnemyDirection(for enemy: TankNode) -> Direction {
        var weighted: [Direction] = [.down, .down, .left, .right]
        if let player = playerTank {
            let dx = player.position.x - enemy.position.x
            let dy = player.position.y - enemy.position.y
            if abs(dx) > abs(dy) {
                weighted.append(dx > 0 ? .right : .left)
                weighted.append(dx > 0 ? .right : .left)
            } else {
                weighted.append(dy > 0 ? .up : .down)
                weighted.append(dy > 0 ? .up : .down)
            }
        }
        if let hq = hqNode, Double.random(in: 0...1) < 0.35 {
            let dx = hq.position.x - enemy.position.x
            weighted.append(dx > 0 ? .right : .left)
            weighted.append(.down)
        }
        return weighted.randomElement() ?? .down
    }

    private func fireEnemyBullet(from enemy: TankNode) {
        let muzzle = enemy.nextMuzzleWorldPosition()
        let v = enemy.facing.vector
        let velocity = CGVector(dx: v.dx * enemy.bulletSpeed, dy: v.dy * enemy.bulletSpeed)

        let bullet = ProjectileNode(
            isPlayerOwned: false,
            isHeavyShell: false,
            damage: enemy.bulletDamage,
            velocity: velocity,
            startPosition: muzzle
        )
        entityLayer.addChild(bullet)
        EffectsFactory.spawnMuzzleFlash(at: muzzle, rotation: enemy.zRotation, in: fxLayer, scale: 0.72)
        SoundEngine.shared.play(.enemyFire, volume: 0.42)
    }

    // MARK: - Phase 2: IRON BEHEMOTH Boss Sequence & Combat Patterns

    private func triggerBossIncomingSequence() {
        bossTriggered = true
        SoundEngine.shared.play(.bossWarning, volume: 0.95)
        shakeScreen(intensity: 7, duration: 0.65)

        Task { @MainActor in
            HapticManager.shared.bossWarning()
            self.hudState?.bossCountdown = 0
            self.hudState?.isBossWarningActive = true
        }

        // Open top Armored Gate leaves dramatically
        bossGateLeft?.run(SKAction.moveBy(x: -tileSize * 1.3, y: 0, duration: 1.0))
        bossGateRight?.run(SKAction.moveBy(x: tileSize * 1.3, y: 0, duration: 1.0))

        // Second klaxon pulse & spawn Boss after 2.3s warning banner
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

        // Clear central entrance bricks/sandbags right at Boss entry lane if still standing
        let spawnCol = stageData.bossSpawn.col
        for r in 0...2 {
            for c in max(0, spawnCol - 1)...min(stageData.gridColumns - 1, spawnCol + 1) {
                let key = tileKey(col: c, row: r)
                if let tile = destructibleTiles.removeValue(forKey: key) {
                    blockingGrid[r][c] = false
                    EffectsFactory.spawnExplosion(at: tile.position, in: fxLayer, scale: 0.8)
                    tile.removeFromParent()
                }
            }
        }

        let boss = BossNode(config: stageData.bossConfig, tileSize: tileSize)
        let targetPos = worldPoint(forCol: spawnCol, row: 2)
        boss.position = CGPoint(x: targetPos.x, y: size.height + boss.size.height * 0.45)
        entityLayer.addChild(boss)
        self.bossNode = boss

        Task { @MainActor in
            self.hudState?.isBossWarningActive = false
            self.hudState?.isBossActive = true
            self.hudState?.bossHealth = boss.health
            self.hudState?.bossMaxHealth = boss.maxHealth
        }

        // Roll majestically into upper arena
        let entryMove = SKAction.move(to: targetPos, duration: 1.55)
        entryMove.timingMode = .easeOut
        boss.run(SKAction.sequence([
            entryMove,
            SKAction.run { [weak boss, weak self] in
                boss?.isEntering = false
                self?.shakeScreen(intensity: 8, duration: 0.3)
            }
        ]))
    }

    private func updateBoss(dt: TimeInterval) {
        guard let boss = bossNode, !boss.isEntering else { return }

        // Horizontal armored patrol across upper battlefield
        let patrolSpeed = CGFloat(boss.config.moveSpeedTilesPerSec) * tileSize
        let minX = tileSize * 2.1
        let maxX = size.width - tileSize * 2.1

        if !boss.isChargingHeavy {
            boss.position.x += boss.patrolDirection * patrolSpeed * CGFloat(dt)
            if boss.position.x <= minX {
                boss.position.x = minX
                boss.patrolDirection = 1.0
            } else if boss.position.x >= maxX {
                boss.position.x = maxX
                boss.patrolDirection = -1.0
            }
        }

        // Progressive Boss damage VFX (sparks < 65%, dark smoke + sparks < 35%)
        let hpFrac = boss.healthFraction
        if hpFrac < 0.65 {
            boss.damageSmokeTimer -= dt
            let smokeInterval: TimeInterval = hpFrac < 0.35 ? 0.14 : 0.32
            if boss.damageSmokeTimer <= 0 {
                boss.damageSmokeTimer = smokeInterval
                let rx = boss.position.x + CGFloat.random(in: -boss.size.width * 0.32...boss.size.width * 0.32)
                let ry = boss.position.y + CGFloat.random(in: -boss.size.height * 0.28...boss.size.height * 0.28)
                EffectsFactory.spawnSparks(at: CGPoint(x: rx, y: ry), in: fxLayer)
                if hpFrac < 0.35 {
                    EffectsFactory.spawnDamageSmoke(at: CGPoint(x: rx, y: ry), in: fxLayer)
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
            let target = playerTank?.position ?? CGPoint(x: size.width * 0.5, y: tileSize * 2)
            boss.beginHeavyCharge(targetPoint: target, in: fxLayer)
            SoundEngine.shared.play(.bossCharge, volume: 0.85)
            boss.heavyTimer = boss.config.heavyCooldown
            return
        }

        // Attack Mode 1: 3-Way Fan Spread Autocannons
        if boss.spreadTimer <= 0 {
            fireBossFanSpread(boss)
            boss.spreadTimer = boss.config.spreadCooldown
        }
    }

    private func fireBossFanSpread(_ boss: BossNode) {
        let baseSpeed = tileSize * 6.8
        let target = playerTank?.position ?? CGPoint(x: boss.position.x, y: 0)
        let origin = boss.mainCannonMuzzleWorldPos
        let aimAngle = atan2(target.y - origin.y, target.x - origin.x)
        let clampedAim = max(-.pi * 0.85, min(-.pi * 0.15, aimAngle))

        let offsets: [(CGPoint, CGFloat)] = [
            (boss.leftCannonMuzzleWorldPos, clampedAim - 0.34),
            (boss.mainCannonMuzzleWorldPos, clampedAim),
            (boss.rightCannonMuzzleWorldPos, clampedAim + 0.34)
        ]

        for (muzzle, angle) in offsets {
            let velocity = CGVector(dx: cos(angle) * baseSpeed, dy: sin(angle) * baseSpeed)
            let shell = ProjectileNode(
                isPlayerOwned: false,
                isHeavyShell: false,
                damage: boss.config.spreadBulletDamage,
                velocity: velocity,
                startPosition: muzzle
            )
            entityLayer.addChild(shell)
            EffectsFactory.spawnMuzzleFlash(at: muzzle, rotation: angle - .pi / 2, in: fxLayer, scale: 1.0)
        }
        SoundEngine.shared.play(.enemyFire, volume: 0.78)
    }

    private func fireBossHeavyCannon(_ boss: BossNode) {
        boss.endHeavyCharge()
        let origin = boss.mainCannonMuzzleWorldPos
        let target = playerTank?.position ?? CGPoint(x: boss.position.x, y: 0)
        let dx = target.x - origin.x
        let dy = target.y - origin.y
        let len = max(1, hypot(dx, dy))
        let heavySpeed = tileSize * 8.6
        let velocity = CGVector(dx: (dx / len) * heavySpeed, dy: (dy / len) * heavySpeed)

        let heavyShell = ProjectileNode(
            isPlayerOwned: false,
            isHeavyShell: true,
            damage: boss.config.heavyBulletDamage,
            velocity: velocity,
            startPosition: origin
        )
        entityLayer.addChild(heavyShell)

        EffectsFactory.spawnMuzzleFlash(at: origin, rotation: .pi, in: fxLayer, scale: 1.8)
        shakeScreen(intensity: 6, duration: 0.22)
        SoundEngine.shared.play(.explosionSmall, volume: 0.88)
    }

    // MARK: - Physics Contact Handling

    func didBegin(_ contact: SKPhysicsContact) {
        guard !isMatchEnded else { return }

        let a = contact.bodyA
        let b = contact.bodyB

        let sorted: (SKPhysicsBody, SKPhysicsBody) = a.categoryBitMask < b.categoryBitMask ? (a, b) : (b, a)
        let maskA = sorted.0.categoryBitMask
        let maskB = sorted.1.categoryBitMask

        // Player collects Pickup Crate
        if maskA == PhysicsCategory.player && maskB == PhysicsCategory.pickup {
            if let pickup = sorted.1.node as? PickupNode {
                handlePickupCollection(pickup)
            }
            return
        }

        // Player Bullet vs Enemy Bullet cancellation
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

        // Player Bullet collisions
        if maskA == PhysicsCategory.playerBullet {
            if let bullet = sorted.0.node as? ProjectileNode {
                handleBulletImpact(bullet, targetBody: sorted.1, point: contact.contactPoint)
            }
            return
        }
        if maskB == PhysicsCategory.playerBullet {
            if let bullet = sorted.1.node as? ProjectileNode {
                handleBulletImpact(bullet, targetBody: sorted.0, point: contact.contactPoint)
            }
            return
        }

        // Enemy Bullet collisions
        if maskA == PhysicsCategory.enemyBullet {
            if let bullet = sorted.0.node as? ProjectileNode {
                handleBulletImpact(bullet, targetBody: sorted.1, point: contact.contactPoint)
            }
            return
        }
        if maskB == PhysicsCategory.enemyBullet {
            if let bullet = sorted.1.node as? ProjectileNode {
                handleBulletImpact(bullet, targetBody: sorted.0, point: contact.contactPoint)
            }
            return
        }
    }

    private func handleBulletImpact(_ bullet: ProjectileNode, targetBody: SKPhysicsBody, point: CGPoint) {
        guard bullet.consumeHit() else { return }
        let targetMask = targetBody.categoryBitMask

        switch targetMask {
        case PhysicsCategory.worldBorder:
            EffectsFactory.spawnSparks(at: point, in: fxLayer)
            bullet.removeFromParent()

        case PhysicsCategory.steel:
            EffectsFactory.spawnSparks(at: point, in: fxLayer, color: .white)
            SoundEngine.shared.play(.ricochet, volume: bullet.isPlayerOwned ? 0.65 : 0.35)
            bullet.removeFromParent()

        case PhysicsCategory.brick, PhysicsCategory.sandbag:
            if let tile = targetBody.node as? DestructibleTileNode {
                let dmg = bullet.isHeavyShell ? 3 : 1
                let destroyed = tile.applyDamage(dmg)
                SoundEngine.shared.play(.brickHit, volume: 0.55)
                if destroyed {
                    blockingGrid[tile.gridCoord.row][tile.gridCoord.col] = false
                    destructibleTiles.removeValue(forKey: tileKey(col: tile.gridCoord.col, row: tile.gridCoord.row))
                    EffectsFactory.spawnExplosion(at: tile.position, in: fxLayer, scale: 0.68)
                    tile.removeFromParent()
                } else {
                    EffectsFactory.spawnSparks(at: point, in: fxLayer, color: UIColor(red: 0.85, green: 0.48, blue: 0.28, alpha: 1.0))
                }
            }
            bullet.removeFromParent()

        case PhysicsCategory.enemy:
            guard bullet.isPlayerOwned, let enemy = targetBody.node as? TankNode else {
                bullet.removeFromParent()
                return
            }
            bullet.removeFromParent()
            EffectsFactory.spawnSparks(at: point, in: fxLayer)
            let destroyed = enemy.takeDamage(bullet.damage)
            if destroyed {
                destroyEnemy(enemy, allowDrop: true)
            } else {
                SoundEngine.shared.play(.brickHit, volume: 0.5)
            }

        case PhysicsCategory.boss:
            guard bullet.isPlayerOwned, let boss = targetBody.node as? BossNode else {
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
            let remainingHP = boss.health
            Task { @MainActor in
                self.hudState?.bossHealth = remainingHP
            }
            if defeated {
                triggerBossDefeatedSequence(boss)
            } else {
                SoundEngine.shared.play(.brickHit, volume: 0.48)
            }

        case PhysicsCategory.player:
            guard !bullet.isPlayerOwned, let player = targetBody.node as? TankNode else {
                bullet.removeFromParent()
                return
            }
            bullet.removeFromParent()
            let destroyed = player.takeDamage(bullet.damage)
            EffectsFactory.spawnExplosion(at: point, in: fxLayer, scale: bullet.isHeavyShell ? 1.15 : 0.65)
            shakeScreen(intensity: bullet.isHeavyShell ? 9 : 4.5, duration: 0.18)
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
                // Friendly fire bounces off Command HQ armor plating
                EffectsFactory.spawnSparks(at: point, in: fxLayer, color: .yellow)
                SoundEngine.shared.play(.ricochet, volume: 0.45)
            }

        default:
            bullet.removeFromParent()
        }
    }

    // MARK: - Enemy Destruction & Supply Drops

    private func destroyEnemy(_ enemy: TankNode, allowDrop: Bool) {
        guard let idx = enemies.firstIndex(where: { $0 === enemy }) else { return }
        enemies.remove(at: idx)

        let pos = enemy.position
        let pts = enemy.scoreValue
        enemy.removeFromParent()

        currentScore += pts
        enemiesDestroyedCount += 1

        EffectsFactory.spawnExplosion(at: pos, in: fxLayer, scale: 1.05)
        EffectsFactory.spawnFloatingText("+\(pts)", at: CGPoint(x: pos.x, y: pos.y + 12), color: UIColor(red: 1.0, green: 0.88, blue: 0.45, alpha: 1.0), in: fxLayer)
        SoundEngine.shared.play(.explosionSmall, volume: 0.8)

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
            let pickup = PickupNode(type: type, position: point, tileSize: tileSize)
            entityLayer.addChild(pickup)
            pickups.append(pickup)
        }
    }

    private func handlePickupCollection(_ pickup: PickupNode) {
        guard pickup.claim(), let player = playerTank else { return }
        pickups.removeAll { $0 === pickup }
        let pos = pickup.position
        pickup.removeFromParent()

        SoundEngine.shared.play(.pickup, volume: 0.85)

        switch pickup.pickupType {
        case .hpKit:
            let cap = stageData.playerConfig.maxArmorCap
            let newMax = min(cap, player.maxHealth + stageData.waveConfig.hpKitMaxBonus)
            player.maxHealth = newMax
            player.health = min(player.maxHealth, player.health + stageData.waveConfig.hpKitHealAmount)

            let hpNow = player.health
            let maxNow = player.maxHealth
            EffectsFactory.spawnFloatingText("+\(stageData.waveConfig.hpKitHealAmount) ARMOR MAX", at: pos, color: UIColor(red: 0.35, green: 0.95, blue: 0.50, alpha: 1.0), in: fxLayer)
            Task { @MainActor in
                HapticManager.shared.pickup()
                self.hudState?.maxArmor = maxNow
                self.hudState?.armor = hpNow
            }

        case .bombCrate:
            let maxBombs = stageData.playerConfig.maxBombs
            if currentBombs < maxBombs {
                currentBombs += 1
                EffectsFactory.spawnFloatingText("+1 BOMB", at: pos, color: UIColor(red: 1.0, green: 0.58, blue: 0.15, alpha: 1.0), in: fxLayer)
            } else {
                currentScore += 200
                EffectsFactory.spawnFloatingText("MAX BOMBS +200", at: pos, color: UIColor(red: 1.0, green: 0.84, blue: 0.30, alpha: 1.0), in: fxLayer)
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

    private func triggerBossDefeatedSequence(_ boss: BossNode) {
        guard !isMatchEnded else { return }
        isMatchEnded = true
        boss.endHeavyCharge()
        boss.physicsBody?.categoryBitMask = PhysicsCategory.none

        // Clear remaining enemy projectiles
        entityLayer.enumerateChildNodes(withName: "enemy_bullet") { node, _ in
            node.removeFromParent()
        }

        currentScore += boss.config.scoreValue
        enemiesDestroyedCount += 1

        // Slow-motion cinematic chain explosion
        worldNode.speed = 0.42
        shakeScreen(intensity: 14, duration: 1.1)
        SoundEngine.shared.play(.explosionLarge, volume: 1.0)
        Task { @MainActor in
            HapticManager.shared.bossExplosion()
        }

        let bossPos = boss.position
        let bossW = boss.size.width
        let bossH = boss.size.height

        var chainActions: [SKAction] = []
        for i in 0..<6 {
            let ox = CGFloat.random(in: -bossW * 0.38...bossW * 0.38)
            let oy = CGFloat.random(in: -bossH * 0.35...bossH * 0.35)
            chainActions.append(SKAction.run { [weak self] in
                guard let self else { return }
                EffectsFactory.spawnExplosion(at: CGPoint(x: bossPos.x + ox, y: bossPos.y + oy), in: self.fxLayer, scale: CGFloat.random(in: 1.1...1.7))
                if i % 2 == 0 {
                    SoundEngine.shared.play(.explosionSmall, volume: 0.85)
                }
            })
            chainActions.append(SKAction.wait(forDuration: 0.14))
        }

        chainActions.append(SKAction.run { [weak self, weak boss] in
            guard let self else { return }
            EffectsFactory.spawnExplosion(at: bossPos, in: self.fxLayer, scale: 2.6)
            EffectsFactory.spawnBombShockwave(at: bossPos, sceneSize: self.size, in: self.fxLayer)
            boss?.removeFromParent()
            self.bossNode = nil
            self.worldNode.speed = 1.0
            SoundEngine.shared.play(.victory, volume: 0.9)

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

        run(SKAction.sequence(chainActions))
    }

    private func triggerDefeat(reason: String, explosionPoint: CGPoint) {
        guard !isMatchEnded else { return }
        isMatchEnded = true

        bossNode?.endHeavyCharge()
        EffectsFactory.spawnExplosion(at: explosionPoint, in: fxLayer, scale: 2.0)
        shakeScreen(intensity: 12, duration: 0.55)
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

    // MARK: - Bush Camouflage, Screen Shake, Cleanup & Radar Sync

    private func updateBushOpacity() {
        var vehiclePositions: [CGPoint] = []
        if let p = playerTank { vehiclePositions.append(p.position) }
        for e in enemies { vehiclePositions.append(e.position) }

        let threshold = tileSize * 0.72
        for bush in bushTiles {
            let covered = vehiclePositions.contains {
                abs($0.x - bush.position.x) < threshold && abs($0.y - bush.position.y) < threshold
            }
            bush.setVehicleUnderneath(covered)
        }
    }

    private func cleanupOutOfBoundsProjectiles() {
        let margin: CGFloat = 40
        for name in ["player_bullet", "enemy_bullet"] {
            entityLayer.enumerateChildNodes(withName: name) { node, _ in
                if node.position.x < -margin || node.position.x > self.size.width + margin ||
                    node.position.y < -margin || node.position.y > self.size.height + margin {
                    node.removeFromParent()
                }
            }
        }
    }

    private func shakeScreen(intensity: CGFloat, duration: TimeInterval) {
        worldNode.removeAction(forKey: "screenShake")
        let steps = max(4, Int(duration / 0.032))
        var actions: [SKAction] = []
        for i in 0..<steps {
            let decay = 1.0 - (CGFloat(i) / CGFloat(steps))
            let dx = CGFloat.random(in: -intensity...intensity) * decay
            let dy = CGFloat.random(in: -intensity...intensity) * decay
            actions.append(SKAction.move(to: CGPoint(x: dx, y: dy), duration: 0.03))
        }
        actions.append(SKAction.move(to: .zero, duration: 0.03))
        worldNode.run(SKAction.sequence(actions), withKey: "screenShake")
    }

    private func syncRadarToHUD() {
        var blips: [RadarBlip] = []
        let w = max(1, size.width)
        let h = max(1, size.height)

        func norm(_ pt: CGPoint) -> (CGFloat, CGFloat) {
            (
                min(1, max(0, pt.x / w)),
                min(1, max(0, 1.0 - (pt.y / h))) // 0 = top, 1 = bottom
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
