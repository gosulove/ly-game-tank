import SpriteKit

// MARK: - Tank Node (Player & Regular Enemies)

final class TankNode: SKSpriteNode {
    let isPlayer: Bool
    let archetype: EnemyArchetype?
    let scoreValue: Int
    let moveSpeed: CGFloat
    let fireCooldown: TimeInterval
    let bulletSpeed: CGFloat
    let bulletDamage: Int

    var facing: Direction = .up {
        didSet {
            zRotation = facing.zRotation
        }
    }

    var health: Int
    var maxHealth: Int
    var fireTimer: TimeInterval = 0
    var aiTurnTimer: TimeInterval = 0
    var useLeftBarrel: Bool = true
    var invulnerableTimer: TimeInterval = 0

    private var healthBarBG: SKShapeNode?
    private var healthBarFill: SKShapeNode?
    private let barWidth: CGFloat

    init(
        isPlayer: Bool,
        archetype: EnemyArchetype?,
        assetName: String,
        size: CGSize,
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
        self.health = health
        self.maxHealth = maxHealth
        self.moveSpeed = moveSpeed
        self.fireCooldown = fireCooldown
        self.bulletSpeed = bulletSpeed
        self.bulletDamage = bulletDamage
        self.scoreValue = scoreValue
        self.barWidth = size.width * 0.78

        let texture = AssetManager.shared.vehicleTexture(named: assetName, fallbackSize: CGSize(width: 64, height: 64))
        super.init(texture: texture, color: .clear, size: size)

        self.zPosition = isPlayer ? 32 : 30
        self.name = isPlayer ? "player_tank" : "enemy_tank"

        let hitSize = CGSize(width: size.width * 0.76, height: size.height * 0.76)
        let body = SKPhysicsBody(rectangleOf: hitSize)
        body.isDynamic = true
        body.affectedByGravity = false
        body.allowsRotation = false
        body.linearDamping = 0
        body.categoryBitMask = isPlayer ? PhysicsCategory.player : PhysicsCategory.enemy
        body.collisionBitMask = PhysicsCategory.none
        body.contactTestBitMask = isPlayer
            ? (PhysicsCategory.enemyBullet | PhysicsCategory.pickup | PhysicsCategory.enemy | PhysicsCategory.boss)
            : (PhysicsCategory.playerBullet)
        self.physicsBody = body

        if !isPlayer {
            setupHealthBar()
        }
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupHealthBar() {
        let bg = SKShapeNode(rectOf: CGSize(width: barWidth, height: 4.5), cornerRadius: 2)
        bg.fillColor = UIColor(white: 0.08, alpha: 0.8)
        bg.strokeColor = UIColor(white: 0.35, alpha: 0.7)
        bg.lineWidth = 0.8
        bg.zPosition = 60
        bg.isHidden = true
        addChild(bg)
        self.healthBarBG = bg

        let fill = SKShapeNode(rectOf: CGSize(width: barWidth - 1.5, height: 3.0), cornerRadius: 1.5)
        fill.fillColor = UIColor(red: 0.90, green: 0.32, blue: 0.0, alpha: 1.0)
        fill.strokeColor = .clear
        bg.addChild(fill)
        self.healthBarFill = fill
    }

    func updateHealthBarOrientation() {
        guard let bg = healthBarBG else { return }
        bg.zRotation = -zRotation
        let offset = size.height * 0.58
        // Keep health bar visually above tank regardless of tank zRotation
        let angle = -zRotation + .pi / 2
        bg.position = CGPoint(x: cos(angle) * offset, y: sin(angle) * offset)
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
            fill.position.x = -(barWidth - 1.5) * (1.0 - ratio) * 0.5
        }

        run(SKAction.sequence([
            SKAction.colorize(with: UIColor(red: 1.0, green: 0.45, blue: 0.15, alpha: 1.0), colorBlendFactor: 0.72, duration: 0.045),
            SKAction.colorize(withColorBlendFactor: 0.0, duration: 0.09)
        ]), withKey: "hitFlash")

        return health <= 0
    }

    /// Calculates world-space muzzle tip position, alternating dual 30mm barrels for Option 02 Desert Light Assault Tank.
    func nextMuzzleWorldPosition() -> CGPoint {
        let forwardDist = size.height * 0.48
        let sideOffset: CGFloat
        if isPlayer {
            sideOffset = (useLeftBarrel ? -1.0 : 1.0) * (size.width * 0.085)
            useLeftBarrel.toggle()
        } else {
            sideOffset = 0
        }
        let localPoint = CGPoint(x: sideOffset, y: forwardDist)
        let cosA = cos(zRotation)
        let sinA = sin(zRotation)
        let worldX = position.x + localPoint.x * cosA - localPoint.y * sinA
        let worldY = position.y + localPoint.x * sinA + localPoint.y * cosA
        return CGPoint(x: worldX, y: worldY)
    }

    func playRecoil() {
        let dir = facing.vector
        let kick = CGVector(dx: -dir.dx * 2.2, dy: -dir.dy * 2.2)
        run(SKAction.sequence([
            SKAction.move(by: kick, duration: 0.03),
            SKAction.move(by: CGVector(dx: -kick.dx, dy: -kick.dy), duration: 0.05)
        ]))
    }
}

// MARK: - Boss Node (IRON BEHEMOTH)

final class BossNode: SKSpriteNode {
    let config: BossStageConfig
    let tileSize: CGFloat
    var health: Int
    let maxHealth: Int

    var isEntering: Bool = true
    var patrolDirection: CGFloat = 1.0
    var spreadTimer: TimeInterval = 1.6
    var heavyTimer: TimeInterval = 4.2
    var isChargingHeavy: Bool = false
    var heavyChargeElapsed: TimeInterval = 0
    var damageSmokeTimer: TimeInterval = 0

    private var chargeOrb: SKShapeNode?
    private var aimSightLine: SKShapeNode?

    var healthFraction: CGFloat {
        CGFloat(health) / CGFloat(max(1, maxHealth))
    }

    init(config: BossStageConfig, tileSize: CGFloat) {
        self.config = config
        self.tileSize = tileSize
        self.health = config.maxHealth
        self.maxHealth = config.maxHealth

        let texture = AssetManager.shared.vehicleTexture(named: config.asset, fallbackSize: CGSize(width: 128, height: 128))
        let bossSize = CGSize(width: tileSize * 2.35, height: tileSize * 2.35)
        super.init(texture: texture, color: .clear, size: bossSize)

        self.zPosition = 36
        self.zRotation = .pi // Faces South toward player & Command HQ
        self.name = "boss_iron_behemoth"

        let hitSize = CGSize(width: bossSize.width * 0.80, height: bossSize.height * 0.76)
        let body = SKPhysicsBody(rectangleOf: hitSize)
        body.isDynamic = true
        body.affectedByGravity = false
        body.allowsRotation = false
        body.categoryBitMask = PhysicsCategory.boss
        body.collisionBitMask = PhysicsCategory.none
        body.contactTestBitMask = PhysicsCategory.playerBullet | PhysicsCategory.player
        self.physicsBody = body
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @discardableResult
    func takeDamage(_ amount: Int) -> Bool {
        health = max(0, health - amount)
        run(SKAction.sequence([
            SKAction.colorize(with: UIColor(red: 1.0, green: 0.52, blue: 0.12, alpha: 1.0), colorBlendFactor: 0.55, duration: 0.04),
            SKAction.colorize(withColorBlendFactor: 0.0, duration: 0.08)
        ]), withKey: "bossFlash")
        return health <= 0
    }

    var mainCannonMuzzleWorldPos: CGPoint {
        CGPoint(x: position.x, y: position.y - size.height * 0.48)
    }

    var leftCannonMuzzleWorldPos: CGPoint {
        CGPoint(x: position.x - size.width * 0.22, y: position.y - size.height * 0.42)
    }

    var rightCannonMuzzleWorldPos: CGPoint {
        CGPoint(x: position.x + size.width * 0.22, y: position.y - size.height * 0.42)
    }

    func beginHeavyCharge(targetPoint: CGPoint, in parentNode: SKNode) {
        isChargingHeavy = true
        heavyChargeElapsed = 0

        let orb = SKShapeNode(circleOfRadius: 6)
        orb.fillColor = UIColor(red: 1.0, green: 0.75, blue: 0.15, alpha: 0.95)
        orb.strokeColor = UIColor(red: 0.90, green: 0.32, blue: 0.0, alpha: 1.0)
        orb.lineWidth = 3
        orb.glowWidth = 8
        orb.position = CGPoint(x: 0, y: size.height * 0.48) // Local +Y is South since zRotation == .pi
        orb.zPosition = 45
        addChild(orb)
        orb.run(SKAction.scale(to: 2.6, duration: config.heavyChargeDuration))
        self.chargeOrb = orb

        let line = SKShapeNode()
        line.strokeColor = UIColor(red: 1.0, green: 0.32, blue: 0.05, alpha: 0.55)
        line.lineWidth = 2.5
        line.zPosition = 28
        parentNode.addChild(line)
        self.aimSightLine = line
        updateHeavyAimLine(targetPoint: targetPoint)
    }

    func updateHeavyAimLine(targetPoint: CGPoint) {
        guard let line = aimSightLine else { return }
        let path = CGMutablePath()
        let start = mainCannonMuzzleWorldPos
        let dx = targetPoint.x - start.x
        let dy = targetPoint.y - start.y
        let len = max(1, hypot(dx, dy))
        let end = CGPoint(x: start.x + (dx / len) * 680, y: start.y + (dy / len) * 680)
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

// MARK: - Projectile Node

final class ProjectileNode: SKNode {
    let isPlayerOwned: Bool
    let isHeavyShell: Bool
    let damage: Int
    let velocityVector: CGVector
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
        self.velocityVector = velocity
        super.init()

        self.position = startPosition
        self.zPosition = 42
        self.name = isPlayerOwned ? "player_bullet" : "enemy_bullet"

        let angle = atan2(velocity.dy, velocity.dx) - .pi / 2
        self.zRotation = angle

        let radius: CGFloat = isHeavyShell ? 10.0 : (isPlayerOwned ? 4.2 : 4.6)

        if isHeavyShell {
            let outer = SKShapeNode(circleOfRadius: radius)
            outer.fillColor = UIColor(red: 0.90, green: 0.32, blue: 0.0, alpha: 1.0)
            outer.strokeColor = UIColor(red: 1.0, green: 0.85, blue: 0.25, alpha: 1.0)
            outer.lineWidth = 2.5
            outer.glowWidth = 6
            addChild(outer)

            let core = SKShapeNode(circleOfRadius: radius * 0.48)
            core.fillColor = .white
            core.strokeColor = .clear
            addChild(core)
        } else {
            let shell = SKShapeNode(rectOf: CGSize(width: radius * 1.1, height: radius * 3.1), cornerRadius: radius * 0.55)
            shell.fillColor = isPlayerOwned
                ? UIColor(red: 1.0, green: 0.84, blue: 0.32, alpha: 1.0)
                : UIColor(red: 1.0, green: 0.36, blue: 0.12, alpha: 1.0)
            shell.strokeColor = isPlayerOwned
                ? UIColor(red: 0.90, green: 0.35, blue: 0.0, alpha: 1.0)
                : UIColor(red: 1.0, green: 0.80, blue: 0.35, alpha: 1.0)
            shell.lineWidth = 1.2
            shell.glowWidth = 2.5
            addChild(shell)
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

// MARK: - Supply Pickup Crate Node

final class PickupNode: SKSpriteNode {
    let pickupType: PickupType
    private var collected = false

    init(type: PickupType, position: CGPoint, tileSize: CGFloat) {
        self.pickupType = type
        let texture = AssetManager.shared.vehicleTexture(named: type.assetName, fallbackSize: CGSize(width: 48, height: 48))
        let sz = CGSize(width: tileSize * 0.78, height: tileSize * 0.78)
        super.init(texture: texture, color: .clear, size: sz)

        self.position = position
        self.zPosition = 26
        self.name = "pickup_crate"

        // Tactical glow halo
        let ring = SKShapeNode(circleOfRadius: sz.width * 0.56)
        ring.fillColor = .clear
        ring.strokeColor = (type == .hpKit)
            ? UIColor(red: 0.25, green: 0.85, blue: 0.42, alpha: 0.75)
            : UIColor(red: 0.96, green: 0.42, blue: 0.05, alpha: 0.82)
        ring.lineWidth = 2.0
        ring.zPosition = -1
        addChild(ring)

        ring.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.group([SKAction.scale(to: 1.22, duration: 0.65), SKAction.fadeAlpha(to: 0.25, duration: 0.65)]),
            SKAction.group([SKAction.scale(to: 0.95, duration: 0.65), SKAction.fadeAlpha(to: 0.85, duration: 0.65)])
        ])))

        // Gentle bobbing & auto-expire
        run(SKAction.repeatForever(SKAction.sequence([
            SKAction.moveBy(x: 0, y: 3.5, duration: 0.55),
            SKAction.moveBy(x: 0, y: -3.5, duration: 0.55)
        ])))
        run(SKAction.sequence([
            SKAction.wait(forDuration: 11.0),
            SKAction.repeat(SKAction.sequence([
                SKAction.fadeAlpha(to: 0.3, duration: 0.18),
                SKAction.fadeAlpha(to: 1.0, duration: 0.18)
            ]), count: 8),
            SKAction.removeFromParent()
        ]))

        let body = SKPhysicsBody(rectangleOf: sz)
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
