import SpriteKit

// MARK: - 16-Direction 2.5D Isometric Tank Node (Player Dual-Layer Hull+Turret & Enemy Tanks)

final class IsoTankNode: SKNode {
    let isPlayer: Bool
    let archetype: EnemyArchetype?
    let scoreValue: Int
    let moveSpeed: CGFloat
    let fireCooldown: TimeInterval
    let bulletSpeed: CGFloat
    let bulletDamage: Int
    let visualSize: CGSize

    private let hullSprite: SKSpriteNode
    private let turretSprite: SKSpriteNode?
    private let hullTextures: [SKTexture]
    private let turretTextures: [SKTexture]?

    /// Standard math angles in radians (0 = East, +pi/2 = North, -pi/2 = South).
    var hullAngle: CGFloat = .pi / 2 {
        didSet { updateHullFrame() }
    }
    var turretAngle: CGFloat = .pi / 2 {
        didSet { updateTurretFrame() }
    }

    var health: Int
    var maxHealth: Int
    var fireTimer: TimeInterval = 0
    var aiDecisionTimer: TimeInterval = 0
    var aiMoveAngle: CGFloat = -.pi / 2
    var useLeftBarrel: Bool = true
    var invulnerableTimer: TimeInterval = 0
    var treadDistanceAccum: CGFloat = 0

    private var lastHullIndex: Int = -1
    private var lastTurretIndex: Int = -1
    private var healthBarBG: SKShapeNode?
    private var healthBarFill: SKShapeNode?
    private let barWidth: CGFloat = 44

    init(
        isPlayer: Bool,
        archetype: EnemyArchetype?,
        assetPrefix: String,
        size: CGSize,
        collisionRadius: CGFloat,
        health: Int,
        maxHealth: Int,
        moveSpeed: CGFloat,
        fireCooldown: TimeInterval,
        bulletSpeed: CGFloat,
        bulletDamage: Int,
        scoreValue: Int
    ) {
        self.isPlayer = isPlayer
        self.archetype = archetype
        self.visualSize = size
        self.health = health
        self.maxHealth = maxHealth
        self.moveSpeed = moveSpeed
        self.fireCooldown = fireCooldown
        self.bulletSpeed = bulletSpeed
        self.bulletDamage = bulletDamage
        self.scoreValue = scoreValue

        if isPlayer {
            self.hullTextures = AssetManager.shared.directionalVehicleTextures(prefix: "\(assetPrefix)_hull", fallbackSize: size)
            self.turretTextures = AssetManager.shared.directionalVehicleTextures(prefix: "\(assetPrefix)_turret", fallbackSize: size)
            self.hullSprite = SKSpriteNode(texture: hullTextures[0], size: size)
            self.turretSprite = SKSpriteNode(texture: turretTextures?[0], size: size)
        } else {
            self.hullTextures = AssetManager.shared.directionalVehicleTextures(prefix: assetPrefix, fallbackSize: size)
            self.turretTextures = nil
            self.hullSprite = SKSpriteNode(texture: hullTextures[0], size: size)
            self.turretSprite = nil
        }

        super.init()
        self.name = isPlayer ? "player_tank" : "enemy_tank"

        hullSprite.zPosition = 0
        addChild(hullSprite)
        if let turret = turretSprite {
            turret.zPosition = 2
            addChild(turret)
        }

        // Continuous circular rigid body for ultra-smooth 360° edge-gliding collisions
        let body = SKPhysicsBody(circleOfRadius: collisionRadius, center: CGPoint(x: 0, y: -6))
        body.isDynamic = true
        body.affectedByGravity = false
        body.allowsRotation = false
        body.friction = 0
        body.restitution = 0
        body.linearDamping = 0
        body.mass = isPlayer ? 2.5 : 2.0
        body.categoryBitMask = isPlayer ? PhysicsCategory.player : PhysicsCategory.enemy
        body.collisionBitMask = PhysicsCategory.tankPhysicalObstacles | (isPlayer ? (PhysicsCategory.enemy | PhysicsCategory.boss) : (PhysicsCategory.player | PhysicsCategory.enemy | PhysicsCategory.boss))
        body.contactTestBitMask = isPlayer
            ? (PhysicsCategory.enemyBullet | PhysicsCategory.pickup)
            : (PhysicsCategory.playerBullet)
        self.physicsBody = body

        if !isPlayer {
            setupHealthBar()
        }
        updateHullFrame()
        updateTurretFrame()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupHealthBar() {
        let bg = SKShapeNode(rectOf: CGSize(width: barWidth, height: 5), cornerRadius: 2)
        bg.fillColor = UIColor(white: 0.06, alpha: 0.85)
        bg.strokeColor = UIColor(white: 0.45, alpha: 0.75)
        bg.lineWidth = 0.8
        bg.position = CGPoint(x: 0, y: visualSize.height * 0.44)
        bg.zPosition = 20
        bg.isHidden = true
        addChild(bg)
        self.healthBarBG = bg

        let fill = SKShapeNode(rectOf: CGSize(width: barWidth - 2, height: 3.2), cornerRadius: 1.5)
        fill.fillColor = UIColor(red: 0.92, green: 0.28, blue: 0.08, alpha: 1.0)
        fill.strokeColor = .clear
        bg.addChild(fill)
        self.healthBarFill = fill
    }

    private func updateHullFrame() {
        let idx = IsoAngleMath.directionIndex16(mathAngle: hullAngle)
        if idx != lastHullIndex, idx >= 0, idx < hullTextures.count {
            lastHullIndex = idx
            hullSprite.texture = hullTextures[idx]
        }
    }

    private func updateTurretFrame() {
        guard let turret = turretSprite, let textures = turretTextures else { return }
        let idx = IsoAngleMath.directionIndex16(mathAngle: turretAngle)
        if idx != lastTurretIndex, idx >= 0, idx < textures.count {
            lastTurretIndex = idx
            turret.texture = textures[idx]
        }
    }

    /// Returns true if tank was destroyed.
    @discardableResult
    func takeDamage(_ amount: Int) -> Bool {
        if isPlayer && invulnerableTimer > 0 { return false }
        health = max(0, health - amount)

        if !isPlayer, let bg = healthBarBG, let fill = healthBarFill {
            bg.isHidden = false
            let ratio = max(0, CGFloat(health) / CGFloat(max(1, maxHealth)))
            fill.xScale = max(0.01, ratio)
            fill.position.x = -(barWidth - 2) * (1.0 - ratio) * 0.5
        }

        let flash = SKAction.sequence([
            SKAction.colorize(with: UIColor(red: 1.0, green: 0.45, blue: 0.12, alpha: 1.0), colorBlendFactor: 0.75, duration: 0.04),
            SKAction.colorize(withColorBlendFactor: 0.0, duration: 0.09)
        ])
        hullSprite.run(flash, withKey: "hitFlash")
        turretSprite?.run(flash, withKey: "hitFlash")

        return health <= 0
    }

    /// Exact 2.5D foreshortened muzzle world tip matching the 16-direction isometric barrel geometry.
    func nextMuzzleWorldPosition() -> CGPoint {
        let aim = isPlayer ? turretAngle : hullAngle
        let forwardDist = visualSize.width * 0.36
        let sideOffset: CGFloat
        if isPlayer {
            sideOffset = (useLeftBarrel ? -1.0 : 1.0) * 5.0
            useLeftBarrel.toggle()
        } else {
            sideOffset = 0
        }

        let fwdX = cos(aim) * forwardDist
        let fwdY = sin(aim) * forwardDist * 0.64
        let perpX = -sin(aim) * sideOffset
        let perpY = cos(aim) * sideOffset * 0.64
        let elevationLift: CGFloat = 11.0

        return CGPoint(x: position.x + fwdX + perpX, y: position.y + fwdY + perpY + elevationLift)
    }

    func shellEjectionPosition() -> CGPoint {
        let aim = turretAngle
        let rightX = sin(aim) * 10.0
        let rightY = -cos(aim) * 6.5
        return CGPoint(x: position.x + rightX, y: position.y + rightY + 14.0)
    }

    func playTurretRecoil() {
        let aim = isPlayer ? turretAngle : hullAngle
        let kick = CGVector(dx: -cos(aim) * 3.2, dy: -sin(aim) * 2.2)
        let target = turretSprite ?? hullSprite
        target.removeAction(forKey: "recoil")
        target.position = .zero
        target.run(SKAction.sequence([
            SKAction.move(by: kick, duration: 0.03),
            SKAction.move(to: .zero, duration: 0.06)
        ]), withKey: "recoil")
    }
}

// MARK: - 16-Direction 2.5D Isometric Boss Node (IRON BEHEMOTH)

final class IsoBossNode: SKNode {
    let config: BossStageConfig
    let visualSize = CGSize(width: 176, height: 176)

    private let sprite: SKSpriteNode
    private let textures: [SKTexture]
    private var lastDirIndex: Int = -1

    var headingAngle: CGFloat = -.pi / 2 {
        didSet { updateFrame() }
    }

    var health: Int
    let maxHealth: Int

    var isEntering: Bool = true
    var patrolDirection: CGFloat = 1.0
    var spreadTimer: TimeInterval = 1.6
    var heavyTimer: TimeInterval = 4.2
    var isChargingHeavy: Bool = false
    var heavyChargeElapsed: TimeInterval = 0
    var damageSmokeTimer: TimeInterval = 0
    var treadDistanceAccum: CGFloat = 0

    private var chargeOrb: SKShapeNode?
    private var aimSightLine: SKShapeNode?

    var healthFraction: CGFloat {
        CGFloat(health) / CGFloat(max(1, maxHealth))
    }

    init(config: BossStageConfig) {
        self.config = config
        self.health = config.maxHealth
        self.maxHealth = config.maxHealth

        self.textures = AssetManager.shared.directionalVehicleTextures(prefix: config.asset, fallbackSize: CGSize(width: 172, height: 172))
        self.sprite = SKSpriteNode(texture: textures[8], size: visualSize) // index 8 = South
        super.init()

        self.name = "boss_iron_behemoth"
        sprite.zPosition = 0
        addChild(sprite)

        let body = SKPhysicsBody(circleOfRadius: 54, center: CGPoint(x: 0, y: -12))
        body.isDynamic = true
        body.affectedByGravity = false
        body.allowsRotation = false
        body.friction = 0
        body.restitution = 0
        body.mass = 40.0
        body.categoryBitMask = PhysicsCategory.boss
        body.collisionBitMask = PhysicsCategory.player | PhysicsCategory.enemy | PhysicsCategory.worldBorder
        body.contactTestBitMask = PhysicsCategory.playerBullet
        self.physicsBody = body

        updateFrame()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func updateFrame() {
        let idx = IsoAngleMath.directionIndex16(mathAngle: headingAngle)
        if idx != lastDirIndex, idx >= 0, idx < textures.count {
            lastDirIndex = idx
            sprite.texture = textures[idx]
        }
    }

    @discardableResult
    func takeDamage(_ amount: Int) -> Bool {
        health = max(0, health - amount)
        sprite.run(SKAction.sequence([
            SKAction.colorize(with: UIColor(red: 1.0, green: 0.50, blue: 0.10, alpha: 1.0), colorBlendFactor: 0.58, duration: 0.04),
            SKAction.colorize(withColorBlendFactor: 0.0, duration: 0.08)
        ]), withKey: "bossFlash")
        return health <= 0
    }

    var mainCannonMuzzleWorldPos: CGPoint {
        let dx = cos(headingAngle) * 64.0
        let dy = sin(headingAngle) * 44.0
        return CGPoint(x: position.x + dx, y: position.y + dy + 16.0)
    }

    var leftCannonMuzzleWorldPos: CGPoint {
        let dx = cos(headingAngle) * 48.0 - sin(headingAngle) * 26.0
        let dy = sin(headingAngle) * 32.0 + cos(headingAngle) * 16.0
        return CGPoint(x: position.x + dx, y: position.y + dy + 14.0)
    }

    var rightCannonMuzzleWorldPos: CGPoint {
        let dx = cos(headingAngle) * 48.0 + sin(headingAngle) * 26.0
        let dy = sin(headingAngle) * 32.0 - cos(headingAngle) * 16.0
        return CGPoint(x: position.x + dx, y: position.y + dy + 14.0)
    }

    func beginHeavyCharge(targetPoint: CGPoint, in fxLayer: SKNode) {
        isChargingHeavy = true
        heavyChargeElapsed = 0

        let orb = SKShapeNode(circleOfRadius: 7)
        orb.fillColor = UIColor(red: 1.0, green: 0.78, blue: 0.18, alpha: 0.96)
        orb.strokeColor = UIColor(red: 0.92, green: 0.32, blue: 0.0, alpha: 1.0)
        orb.lineWidth = 3
        orb.glowWidth = 10
        orb.zPosition = 3600
        orb.position = mainCannonMuzzleWorldPos
        fxLayer.addChild(orb)
        orb.run(SKAction.scale(to: 2.5, duration: config.heavyChargeDuration))
        self.chargeOrb = orb

        let line = SKShapeNode()
        line.strokeColor = UIColor(red: 1.0, green: 0.28, blue: 0.05, alpha: 0.58)
        line.lineWidth = 2.8
        line.zPosition = 3550
        fxLayer.addChild(line)
        self.aimSightLine = line
        updateHeavyAimLine(targetPoint: targetPoint)
    }

    func updateHeavyAimLine(targetPoint: CGPoint) {
        let start = mainCannonMuzzleWorldPos
        chargeOrb?.position = start
        guard let line = aimSightLine else { return }
        let path = CGMutablePath()
        let dx = targetPoint.x - start.x
        let dy = targetPoint.y - start.y
        let len = max(1, hypot(dx, dy))
        let end = CGPoint(x: start.x + (dx / len) * 760, y: start.y + (dy / len) * 760)
        path.move(to: start)
        path.addLine(to: end)
        line.path = path
    }

    func endHeavyCharge() {
        isChargingHeavy = false
        heavyChargeElapsed = 0
        chargeOrb?.removeFromParent()
        chargeOrb = nil
        aimSightLine?.removeFromParent()
        aimSightLine = nil
    }
}

// MARK: - Projectile Node (Flies Over Water Canal)

final class ProjectileNode: SKNode {
    let isPlayerOwned: Bool
    let isHeavyShell: Bool
    let damage: Int
    private var hasHit: Bool = false

    init(
        isPlayerOwned: Bool,
        isHeavyShell: Bool = false,
        damage: Int,
        velocity: CGVector,
        startPosition: CGPoint
    ) {
        self.isPlayerOwned = isPlayerOwned
        self.isHeavyShell = isHeavyShell
        self.damage = damage
        super.init()

        self.position = startPosition
        self.zPosition = IsoAngleMath.dynamicZ(forY: startPosition.y, bias: 60)
        self.name = isPlayerOwned ? "player_bullet" : "enemy_bullet"
        self.zRotation = atan2(velocity.dy, velocity.dx) - .pi / 2

        let radius: CGFloat = isHeavyShell ? 11.0 : (isPlayerOwned ? 4.4 : 4.8)

        if isHeavyShell {
            let outer = SKShapeNode(circleOfRadius: radius)
            outer.fillColor = UIColor(red: 0.92, green: 0.32, blue: 0.0, alpha: 1.0)
            outer.strokeColor = UIColor(red: 1.0, green: 0.86, blue: 0.25, alpha: 1.0)
            outer.lineWidth = 2.8
            outer.glowWidth = 8
            addChild(outer)

            let core = SKShapeNode(circleOfRadius: radius * 0.48)
            core.fillColor = .white
            core.strokeColor = .clear
            addChild(core)
        } else {
            let tracer = SKShapeNode(rectOf: CGSize(width: radius * 1.1, height: radius * 3.4), cornerRadius: radius * 0.55)
            tracer.fillColor = isPlayerOwned
                ? UIColor(red: 1.0, green: 0.88, blue: 0.36, alpha: 1.0)
                : UIColor(red: 1.0, green: 0.34, blue: 0.14, alpha: 1.0)
            tracer.strokeColor = isPlayerOwned
                ? UIColor(red: 0.95, green: 0.38, blue: 0.0, alpha: 1.0)
                : UIColor(red: 1.0, green: 0.82, blue: 0.38, alpha: 1.0)
            tracer.lineWidth = 1.2
            tracer.glowWidth = 3.0
            addChild(tracer)
        }

        let body = SKPhysicsBody(circleOfRadius: radius)
        body.isDynamic = true
        body.affectedByGravity = false
        body.allowsRotation = false
        body.linearDamping = 0
        body.friction = 0
        body.velocity = velocity
        body.usesPreciseCollisionDetection = true
        body.categoryBitMask = isPlayerOwned ? PhysicsCategory.playerBullet : PhysicsCategory.enemyBullet
        body.collisionBitMask = PhysicsCategory.none
        // Note: PhysicsCategory.water is deliberately excluded so shells fly cleanly over the canal!
        if isPlayerOwned {
            body.contactTestBitMask = PhysicsCategory.enemy | PhysicsCategory.boss | PhysicsCategory.brick | PhysicsCategory.steel | PhysicsCategory.sandbag | PhysicsCategory.hq | PhysicsCategory.worldBorder | PhysicsCategory.enemyBullet
        } else {
            body.contactTestBitMask = PhysicsCategory.player | PhysicsCategory.brick | PhysicsCategory.steel | PhysicsCategory.sandbag | PhysicsCategory.hq | PhysicsCategory.worldBorder
        }
        self.physicsBody = body
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func consumeHit() -> Bool {
        if hasHit { return false }
        hasHit = true
        return true
    }
}

// MARK: - Glowing 2.5D Isometric Supply Crate Pickup

final class PickupNode: SKSpriteNode {
    let pickupType: PickupType
    private var collected = false

    init(type: PickupType, position: CGPoint) {
        self.pickupType = type
        let size = CGSize(width: 52, height: 52)
        let texture = AssetManager.shared.vehicleTexture(named: type.assetName, fallbackSize: size)
        super.init(texture: texture, color: .clear, size: size)

        self.position = position
        self.zPosition = IsoAngleMath.dynamicZ(forY: position.y)
        self.name = "pickup_crate"

        // Foreshortened isometric ground glow halo
        let halo = SKShapeNode(ellipseOf: CGSize(width: 54, height: 34))
        halo.position = CGPoint(x: 0, y: -12)
        halo.fillColor = (type == .hpKit)
            ? UIColor(red: 0.22, green: 0.88, blue: 0.42, alpha: 0.24)
            : UIColor(red: 0.96, green: 0.42, blue: 0.05, alpha: 0.26)
        halo.strokeColor = (type == .hpKit)
            ? UIColor(red: 0.30, green: 0.95, blue: 0.50, alpha: 0.85)
            : UIColor(red: 1.0, green: 0.56, blue: 0.12, alpha: 0.90)
        halo.lineWidth = 2.0
        halo.glowWidth = 4
        halo.zPosition = -1
        addChild(halo)

        halo.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.group([SKAction.scale(to: 1.24, duration: 0.65), SKAction.fadeAlpha(to: 0.35, duration: 0.65)]),
            SKAction.group([SKAction.scale(to: 0.94, duration: 0.65), SKAction.fadeAlpha(to: 0.95, duration: 0.65)])
        ])))

        run(SKAction.repeatForever(SKAction.sequence([
            SKAction.moveBy(x: 0, y: 4.5, duration: 0.55),
            SKAction.moveBy(x: 0, y: -4.5, duration: 0.55)
        ])))
        run(SKAction.sequence([
            SKAction.wait(forDuration: 13.0),
            SKAction.repeat(SKAction.sequence([
                SKAction.fadeAlpha(to: 0.28, duration: 0.18),
                SKAction.fadeAlpha(to: 1.0, duration: 0.18)
            ]), count: 8),
            SKAction.removeFromParent()
        ]))

        let body = SKPhysicsBody(circleOfRadius: 24)
        body.isDynamic = false
        body.categoryBitMask = PhysicsCategory.pickup
        body.collisionBitMask = PhysicsCategory.none
        body.contactTestBitMask = PhysicsCategory.player
        self.physicsBody = body
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func claim() -> Bool {
        if collected { return false }
        collected = true
        return true
    }
}
