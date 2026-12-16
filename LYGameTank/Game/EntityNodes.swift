import SpriteKit
import UIKit

// MARK: - 8-Direction Realistic 2.5D Isometric Tank Node (Exact Muzzle Alignment & Zero Upside-Down Rotation)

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
    private let player8Textures: [Direction8: SKTexture]
    private let enemy16Textures: [SKTexture]

    private(set) var currentDirection8: Direction8 = .nw

    var hullAngle: CGFloat = .pi * 0.83 {
        didSet { updateHullFrame() }
    }
    var turretAngle: CGFloat = .pi * 0.83

    var health: Int
    var maxHealth: Int
    var fireTimer: TimeInterval = 0
    var aiDecisionTimer: TimeInterval = 0
    var aiMoveAngle: CGFloat = -.pi / 6
    var useLeftBarrel: Bool = true
    var invulnerableTimer: TimeInterval = 0
    var isInvincible: Bool = false
    var treadDistanceAccum: CGFloat = 0

    // Stage 1-2 Polar combat state (Jammer EW buff, Flame burn DoT, Buggy/Flak multi-shot bursts)
    var isJammerBuffed: Bool = false
    var burnTicksRemaining: Int = 0
    var burnTickTimer: TimeInterval = 0
    var burstShotsRemaining: Int = 0
    var burstShotTimer: TimeInterval = 0
    var burstAimAngle: CGFloat = 0

    private var lastEnemyDirIndex: Int = -1
    private var lastPlayerDir8: Direction8?
    private var healthBarBG: SKShapeNode?
    private var healthBarFill: SKShapeNode?
    private var jammerAuraNode: SKSpriteNode?
    private let barWidth: CGFloat = 58

    /// Cached 160pt radius translucent cyan-blue EW jamming aura texture for `enemy_jammer_truck`.
    private static let jammerAuraTexture: SKTexture = {
        let size = CGSize(width: 320, height: 220)
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
            let colors = [
                UIColor(red: 0.14, green: 0.72, blue: 1.0, alpha: 0.24).cgColor,
                UIColor(red: 0.18, green: 0.78, blue: 1.0, alpha: 0.14).cgColor,
                UIColor(red: 0.24, green: 0.86, blue: 1.0, alpha: 0.0).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 0.75, 1.0]) {
                cg.saveGState()
                cg.translateBy(x: center.x, y: center.y)
                cg.scaleBy(x: 1.0, y: 0.68)
                cg.drawRadialGradient(grad, startCenter: .zero, startRadius: 10, endCenter: .zero, endRadius: 154, options: [])
                cg.restoreGState()
            }
            let ringRect = CGRect(x: 8, y: 12, width: size.width - 16, height: size.height - 24)
            cg.setStrokeColor(UIColor(red: 0.34, green: 0.90, blue: 1.0, alpha: 0.68).cgColor)
            cg.setLineWidth(3.0)
            cg.setLineDash(phase: 0, lengths: [14, 10])
            cg.strokeEllipse(in: ringRect)
        }
        let tex = SKTexture(image: img)
        tex.filteringMode = .linear
        return tex
    }()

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
            let dict = AssetManager.shared.player8DirectionTextures(fallbackSize: size)
            self.player8Textures = dict
            self.enemy16Textures = []
            self.hullSprite = SKSpriteNode(texture: dict[.nw], size: size)
        } else {
            self.player8Textures = [:]
            let list = AssetManager.shared.directionalVehicleTextures(prefix: assetPrefix, fallbackSize: size)
            self.enemy16Textures = list
            self.hullSprite = SKSpriteNode(texture: list.first, size: size)
        }

        super.init()
        self.name = isPlayer ? "player_tank" : "enemy_tank"

        // Strictly preserve 2.5D upright perspective (zRotation always 0)
        hullSprite.zRotation = 0
        hullSprite.zPosition = 0
        addChild(hullSprite)

        // Electronic Warfare Jamming Aura (160pt radius) for Stage 1-2 Jammer Truck
        if archetype == .jammerTruck {
            let aura = SKSpriteNode(texture: Self.jammerAuraTexture, size: CGSize(width: 320, height: 220))
            aura.position = CGPoint(x: 0, y: -16)
            aura.zPosition = -2
            aura.alpha = 0.84
            addChild(aura)
            aura.run(SKAction.repeatForever(SKAction.sequence([
                SKAction.group([SKAction.scale(to: 1.06, duration: 0.72), SKAction.fadeAlpha(to: 0.96, duration: 0.72)]),
                SKAction.group([SKAction.scale(to: 0.96, duration: 0.72), SKAction.fadeAlpha(to: 0.64, duration: 0.72)])
            ])))
            self.jammerAuraNode = aura
        }

        // Smooth continuous circular rigid body tuned for 1.6x vehicles gliding cleanly past obstacles
        let body = SKPhysicsBody(circleOfRadius: collisionRadius, center: CGPoint(x: 0, y: -10))
        body.isDynamic = true
        body.affectedByGravity = false
        body.allowsRotation = false
        body.friction = 0
        body.restitution = 0
        body.linearDamping = 0
        body.mass = isPlayer ? 3.2 : 2.6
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
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupHealthBar() {
        let bg = SKShapeNode(rectOf: CGSize(width: barWidth, height: 6.5), cornerRadius: 2.5)
        bg.fillColor = UIColor(white: 0.06, alpha: 0.88)
        bg.strokeColor = UIColor(white: 0.45, alpha: 0.80)
        bg.lineWidth = 1.0
        bg.position = CGPoint(x: 0, y: visualSize.height * 0.42)
        bg.zPosition = 20
        bg.isHidden = true
        addChild(bg)
        self.healthBarBG = bg

        let fill = SKShapeNode(rectOf: CGSize(width: barWidth - 2.5, height: 4.0), cornerRadius: 1.5)
        fill.fillColor = (archetype == .jammerTruck)
            ? UIColor(red: 0.24, green: 0.84, blue: 1.0, alpha: 1.0)
            : UIColor(red: 0.94, green: 0.28, blue: 0.06, alpha: 1.0)
        fill.strokeColor = .clear
        fill.zPosition = 1
        bg.addChild(fill)
        self.healthBarFill = fill
    }

    private func updateHullFrame() {
        updateVisualSprite(forAngle: hullAngle)
    }

    func setVisualFacingAngle(_ angle: CGFloat) {
        updateVisualSprite(forAngle: angle)
    }

    private func updateVisualSprite(forAngle angle: CGFloat) {
        let dir8 = Direction8.from(mathAngle: angle)
        currentDirection8 = dir8
        hullSprite.zRotation = 0

        if isPlayer {
            if lastPlayerDir8 != dir8, let tex = player8Textures[dir8] {
                lastPlayerDir8 = dir8
                hullSprite.texture = tex
            }
        } else {
            let idx = IsoAngleMath.directionIndex16(mathAngle: angle)
            if idx != lastEnemyDirIndex, idx >= 0, idx < enemy16Textures.count {
                lastEnemyDirIndex = idx
                hullSprite.texture = enemy16Textures[idx]
            }
        }
    }

    @discardableResult
    func takeDamage(_ amount: Int) -> Bool {
        if isInvincible || (isPlayer && invulnerableTimer > 0) { return false }
        // Allies inside a Jammer Truck's 160pt EW aura gain 20% incoming damage reduction
        let effectiveAmount = (!isPlayer && isJammerBuffed) ? max(1, Int(Double(amount) * 0.80)) : amount
        health = max(0, health - effectiveAmount)

        if !isPlayer, let bg = healthBarBG, let fill = healthBarFill {
            bg.isHidden = false
            let ratio = max(0, CGFloat(health) / CGFloat(max(1, maxHealth)))
            fill.xScale = max(0.01, ratio)
            fill.position.x = -(barWidth - 2.5) * (1.0 - ratio) * 0.5
        }

        let flashColor: UIColor = (!isPlayer && isJammerBuffed)
            ? UIColor(red: 0.26, green: 0.86, blue: 1.0, alpha: 1.0)
            : UIColor(red: 1.0, green: 0.48, blue: 0.14, alpha: 1.0)
        let flash = SKAction.sequence([
            SKAction.colorize(with: flashColor, colorBlendFactor: 0.72, duration: 0.04),
            SKAction.colorize(withColorBlendFactor: 0.0, duration: 0.09)
        ])
        hullSprite.run(flash, withKey: "hitFlash")

        return health <= 0
    }

    /// Exact calibrated dual-30mm barrel tip local coordinate offset for each of the 8 compass poses.
    func muzzleOffset(for direction: Direction8, leftBarrel: Bool) -> CGPoint {
        let scale = visualSize.width / 148.0
        let pair = direction.dualMuzzleOffsets
        let base = leftBarrel ? pair.left : pair.right
        return CGPoint(x: base.x * scale, y: base.y * scale)
    }

    /// Returns the exact world position of the currently displayed barrel muzzle tip.
    func nextMuzzleWorldPosition() -> CGPoint {
        if isPlayer {
            let offset = muzzleOffset(for: currentDirection8, leftBarrel: useLeftBarrel)
            useLeftBarrel.toggle()
            return CGPoint(x: position.x + offset.x, y: position.y + offset.y)
        }

        // Enemy units use canonical 16-dir upright poses (0..7 = SE right hemisphere, 8..15 = SW left hemisphere)
        let dirIdx = IsoAngleMath.directionIndex16(mathAngle: hullAngle)
        let facingRightHemisphere = (dirIdx < 8)
        let scale = visualSize.width / 148.0
        let lateralBarrel: CGFloat
        if archetype == .flakHalftrack || archetype == .snowBuggy {
            lateralBarrel = (useLeftBarrel ? -5.0 : 5.0)
            useLeftBarrel.toggle()
        } else {
            lateralBarrel = 0
        }
        let baseX: CGFloat = facingRightHemisphere ? 48.0 : -48.0
        let baseY: CGFloat = -6.0 + sin(hullAngle) * 16.0 + lateralBarrel
        return CGPoint(x: position.x + baseX * scale, y: position.y + baseY * scale)
    }

    func shellEjectionPosition() -> CGPoint {
        let aim = turretAngle
        let rightX = sin(aim) * 14.0
        let rightY = -cos(aim) * 9.0
        return CGPoint(x: position.x + rightX, y: position.y + rightY + 18.0)
    }

    func playTurretRecoil() {
        let aim = isPlayer ? turretAngle : hullAngle
        let kick = CGVector(dx: -cos(aim) * 4.2, dy: -sin(aim) * 2.6)
        hullSprite.removeAction(forKey: "recoil")
        hullSprite.position = .zero
        hullSprite.run(SKAction.sequence([
            SKAction.move(by: kick, duration: 0.03),
            SKAction.move(to: .zero, duration: 0.065)
        ]), withKey: "recoil")
    }
}

// MARK: - 16-Direction 2.5D Isometric Boss Node (IRON BEHEMOTH & FROST COLOSSUS + Enrage Phase <40% HP)

final class IsoBossNode: SKNode {
    let config: BossStageConfig
    let visualSize: CGSize
    var isFrostColossus: Bool { config.asset == "boss_frost_colossus" }

    private let sprite: SKSpriteNode
    private let textures: [SKTexture]
    private var lastDirIndex: Int = -1

    var headingAngle: CGFloat = -.pi / 6 {
        didSet { updateFrame() }
    }

    var health: Int
    let maxHealth: Int

    var isEntering: Bool = true
    private(set) var isEnraged: Bool = false
    var patrolPhase: CGFloat = 0
    var spreadTimer: TimeInterval = 1.5
    var heavyTimer: TimeInterval = 4.0
    var cryoRingTimer: TimeInterval = 2.4
    var reinforcementTimer: TimeInterval = 3.0
    var isChargingHeavy: Bool = false
    var heavyChargeElapsed: TimeInterval = 0
    var lockedRailgunAim: CGFloat = -.pi / 2
    var damageSmokeTimer: TimeInterval = 0
    var treadDistanceAccum: CGFloat = 0

    private var chargeOrb: SKShapeNode?
    private var aimSightLine: SKShapeNode?
    private var enrageAura: SKSpriteNode?

    var healthFraction: CGFloat {
        CGFloat(health) / CGFloat(max(1, maxHealth))
    }

    init(config: BossStageConfig) {
        self.config = config
        self.health = config.maxHealth
        self.maxHealth = config.maxHealth
        let frost = (config.asset == "boss_frost_colossus")
        self.visualSize = frost ? CGSize(width: 276, height: 276) : CGSize(width: 264, height: 264)

        self.textures = AssetManager.shared.directionalVehicleTextures(prefix: config.asset, fallbackSize: visualSize)
        self.sprite = SKSpriteNode(texture: textures[frost ? 10 : 6], size: visualSize)
        super.init()

        self.name = config.asset
        sprite.zPosition = 0
        addChild(sprite)

        let body = SKPhysicsBody(circleOfRadius: frost ? 78 : 74, center: CGPoint(x: 0, y: -18))
        body.isDynamic = true
        body.affectedByGravity = false
        body.allowsRotation = false
        body.friction = 0
        body.restitution = 0
        body.mass = 60.0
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

    /// Triggers Boss Enrage Phase (<40% HP): glowing crimson-orange exhaust radiator overheat & fiery aura.
    func activateEnrageMode() {
        guard !isEnraged else { return }
        isEnraged = true
        cryoRingTimer = 1.0
        reinforcementTimer = 1.5

        let heatPulse = SKAction.repeatForever(SKAction.sequence([
            SKAction.colorize(with: UIColor(red: 1.0, green: 0.24, blue: 0.04, alpha: 1.0), colorBlendFactor: 0.34, duration: 0.28),
            SKAction.colorize(with: UIColor(red: 1.0, green: 0.42, blue: 0.08, alpha: 1.0), colorBlendFactor: 0.12, duration: 0.28)
        ]))
        sprite.run(heatPulse, withKey: "enrageHeat")

        let auraSize = CGSize(width: 236, height: 150)
        let renderer = UIGraphicsImageRenderer(size: auraSize)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            let center = CGPoint(x: auraSize.width * 0.5, y: auraSize.height * 0.5)
            let colors = [
                UIColor(red: 1.0, green: 0.30, blue: 0.04, alpha: 0.58).cgColor,
                UIColor(red: 0.96, green: 0.12, blue: 0.0, alpha: 0.24).cgColor,
                UIColor(red: 0.96, green: 0.12, blue: 0.0, alpha: 0.0).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 0.60, 1.0]) {
                cg.saveGState()
                cg.translateBy(x: center.x, y: center.y)
                cg.scaleBy(x: 1.0, y: 0.64)
                cg.drawRadialGradient(grad, startCenter: .zero, startRadius: 12, endCenter: .zero, endRadius: 114, options: [])
                cg.restoreGState()
            }
        }
        let aura = SKSpriteNode(texture: SKTexture(image: img), size: auraSize)
        aura.position = CGPoint(x: 0, y: -24)
        aura.zPosition = -1
        addChild(aura)
        aura.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.group([SKAction.scale(to: 1.12, duration: 0.36), SKAction.fadeAlpha(to: 0.92, duration: 0.36)]),
            SKAction.group([SKAction.scale(to: 0.94, duration: 0.36), SKAction.fadeAlpha(to: 0.48, duration: 0.36)])
        ])))
        self.enrageAura = aura
    }

    @discardableResult
    func takeDamage(_ amount: Int) -> Bool {
        health = max(0, health - amount)
        let restoreBlend: CGFloat = isEnraged ? 0.24 : 0.0
        let hitTint: UIColor = isFrostColossus
            ? UIColor(red: 0.45, green: 0.90, blue: 1.0, alpha: 1.0)
            : UIColor(red: 1.0, green: 0.55, blue: 0.14, alpha: 1.0)
        sprite.run(SKAction.sequence([
            SKAction.colorize(with: hitTint, colorBlendFactor: 0.60, duration: 0.04),
            SKAction.colorize(with: UIColor(red: 1.0, green: 0.26, blue: 0.04, alpha: 1.0), colorBlendFactor: restoreBlend, duration: 0.08)
        ]), withKey: "bossFlash")
        return health <= 0
    }

    var mainCannonMuzzleWorldPos: CGPoint {
        let dx = cos(headingAngle) * 96.0
        let dy = sin(headingAngle) * 60.0
        return CGPoint(x: position.x + dx, y: position.y + dy + 24.0)
    }

    var leftCannonMuzzleWorldPos: CGPoint {
        let dx = cos(headingAngle) * 70.0 - sin(headingAngle) * 42.0
        let dy = sin(headingAngle) * 44.0 + cos(headingAngle) * 26.0
        return CGPoint(x: position.x + dx, y: position.y + dy + 24.0)
    }

    var rightCannonMuzzleWorldPos: CGPoint {
        let dx = cos(headingAngle) * 70.0 + sin(headingAngle) * 42.0
        let dy = sin(headingAngle) * 44.0 - cos(headingAngle) * 26.0
        return CGPoint(x: position.x + dx, y: position.y + dy + 24.0)
    }

    func beginHeavyCharge(targetPoint: CGPoint, in fxLayer: SKNode) {
        isChargingHeavy = true
        heavyChargeElapsed = 0

        let orb = SKShapeNode(circleOfRadius: isEnraged ? 12 : 9)
        if isFrostColossus {
            orb.fillColor = UIColor(red: 0.78, green: 0.98, blue: 1.0, alpha: 1.0)
            orb.strokeColor = UIColor(red: 0.10, green: 0.72, blue: 1.0, alpha: 1.0)
        } else {
            orb.fillColor = isEnraged
                ? UIColor(red: 1.0, green: 0.36, blue: 0.06, alpha: 1.0)
                : UIColor(red: 1.0, green: 0.80, blue: 0.20, alpha: 0.96)
            orb.strokeColor = isEnraged
                ? UIColor(red: 1.0, green: 0.86, blue: 0.24, alpha: 1.0)
                : UIColor(red: 0.94, green: 0.34, blue: 0.0, alpha: 1.0)
        }
        orb.lineWidth = isEnraged ? 4.2 : 3.5
        orb.zPosition = 3600
        orb.position = mainCannonMuzzleWorldPos
        fxLayer.addChild(orb)
        let chargeDur = isEnraged ? (config.heavyChargeDuration * 0.85) : config.heavyChargeDuration
        orb.run(SKAction.scale(to: isEnraged ? 3.2 : 2.7, duration: chargeDur))
        self.chargeOrb = orb

        let line = SKShapeNode()
        if isFrostColossus {
            // Vivid bright cyan-blue 1.2s magnetic railgun laser sighting beam!
            line.strokeColor = UIColor(red: 0.20, green: 0.86, blue: 1.0, alpha: 0.92)
            line.lineWidth = isEnraged ? 5.0 : 4.0
        } else {
            line.strokeColor = isEnraged
                ? UIColor(red: 1.0, green: 0.16, blue: 0.02, alpha: 0.82)
                : UIColor(red: 1.0, green: 0.28, blue: 0.05, alpha: 0.62)
            line.lineWidth = isEnraged ? 4.2 : 3.2
        }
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
        lockedRailgunAim = atan2(dy, dx)
        let end = CGPoint(x: start.x + (dx / len) * 980, y: start.y + (dy / len) * 980)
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

// MARK: - GPU-Batched High-Visibility Tracer Projectile Node (1 Sprite Per Shell, 0 Glow Shaders)

enum ProjectileStyle {
    case standard
    case flame
    case railgunBeam
    case cryoBolt
}

final class ProjectileNode: SKSpriteNode {
    let isPlayerOwned: Bool
    let isHeavyShell: Bool
    let piercesBrick: Bool
    let weaponTier: Int
    let style: ProjectileStyle
    let damage: Int
    private var hasHit: Bool = false

    private static let playerTier1Tex: SKTexture = renderTracerTexture(
        size: CGSize(width: 24, height: 52),
        glowColor: UIColor(red: 1.0, green: 0.56, blue: 0.08, alpha: 0.65),
        headFill: UIColor(red: 1.0, green: 0.95, blue: 0.62, alpha: 1.0),
        headStroke: UIColor(red: 0.98, green: 0.46, blue: 0.04, alpha: 1.0)
    )
    private static let playerTier2Tex: SKTexture = renderTracerTexture(
        size: CGSize(width: 26, height: 54),
        glowColor: UIColor(red: 1.0, green: 0.74, blue: 0.14, alpha: 0.72),
        headFill: UIColor(red: 1.0, green: 0.96, blue: 0.70, alpha: 1.0),
        headStroke: UIColor(red: 1.0, green: 0.58, blue: 0.06, alpha: 1.0)
    )
    private static let playerTier3Tex: SKTexture = renderTracerTexture(
        size: CGSize(width: 30, height: 64),
        glowColor: UIColor(red: 0.16, green: 0.80, blue: 1.0, alpha: 0.78),
        headFill: UIColor(red: 0.88, green: 0.99, blue: 1.0, alpha: 1.0),
        headStroke: UIColor(red: 1.0, green: 0.84, blue: 0.24, alpha: 1.0)
    )
    private static let enemyTracerTex: SKTexture = renderTracerTexture(
        size: CGSize(width: 26, height: 54),
        glowColor: UIColor(red: 0.96, green: 0.22, blue: 0.08, alpha: 0.65),
        headFill: UIColor(red: 1.0, green: 0.38, blue: 0.14, alpha: 1.0),
        headStroke: UIColor(red: 1.0, green: 0.84, blue: 0.38, alpha: 1.0)
    )
    private static let flameJetTex: SKTexture = {
        let size = CGSize(width: 38, height: 48)
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.44)
            let colors = [
                UIColor(red: 1.0, green: 0.96, blue: 0.56, alpha: 0.98).cgColor,
                UIColor(red: 1.0, green: 0.46, blue: 0.06, alpha: 0.88).cgColor,
                UIColor(red: 0.92, green: 0.14, blue: 0.02, alpha: 0.0).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 0.52, 1.0]) {
                cg.drawRadialGradient(grad, startCenter: center, startRadius: 2, endCenter: center, endRadius: 19, options: [])
            }
        }
        let tex = SKTexture(image: img)
        tex.filteringMode = .linear
        return tex
    }()
    private static let railgunBeamTex: SKTexture = {
        let size = CGSize(width: 48, height: 118)
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            let cx = size.width * 0.5
            UIColor(red: 0.10, green: 0.72, blue: 1.0, alpha: 0.48).setFill()
            cg.addPath(UIBezierPath(roundedRect: CGRect(x: cx - 15, y: 6, width: 30, height: 106), cornerRadius: 15).cgPath)
            cg.fillPath()
            UIColor(red: 0.36, green: 0.92, blue: 1.0, alpha: 0.90).setFill()
            cg.addPath(UIBezierPath(roundedRect: CGRect(x: cx - 8, y: 8, width: 16, height: 100), cornerRadius: 8).cgPath)
            cg.fillPath()
            UIColor.white.setFill()
            cg.addPath(UIBezierPath(roundedRect: CGRect(x: cx - 4, y: 10, width: 8, height: 92), cornerRadius: 4).cgPath)
            cg.fillPath()
        }
        let tex = SKTexture(image: img)
        tex.filteringMode = .linear
        return tex
    }()
    private static let cryoBoltTex: SKTexture = renderTracerTexture(
        size: CGSize(width: 28, height: 56),
        glowColor: UIColor(red: 0.20, green: 0.82, blue: 1.0, alpha: 0.78),
        headFill: UIColor(red: 0.86, green: 0.98, blue: 1.0, alpha: 1.0),
        headStroke: UIColor(red: 0.10, green: 0.58, blue: 0.98, alpha: 1.0)
    )
    private static let heavyShellTex: SKTexture = {
        let size = CGSize(width: 52, height: 84)
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            let cx = size.width * 0.5
            let headY: CGFloat = 24
            let tailRect = CGRect(x: cx - 9, y: headY, width: 18, height: 48)
            UIColor(red: 0.96, green: 0.36, blue: 0.02, alpha: 0.55).setFill()
            cg.addPath(UIBezierPath(roundedRect: tailRect, cornerRadius: 9).cgPath)
            cg.fillPath()
            let colors = [
                UIColor(red: 1.0, green: 0.94, blue: 0.60, alpha: 1.0).cgColor,
                UIColor(red: 0.96, green: 0.36, blue: 0.02, alpha: 0.92).cgColor,
                UIColor(red: 0.96, green: 0.30, blue: 0.0, alpha: 0.0).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 0.52, 1.0]) {
                cg.drawRadialGradient(grad, startCenter: CGPoint(x: cx, y: headY), startRadius: 3, endCenter: CGPoint(x: cx, y: headY), endRadius: 24, options: [])
            }
            UIColor.white.setFill()
            cg.fillEllipse(in: CGRect(x: cx - 7, y: headY - 7, width: 14, height: 14))
        }
        let tex = SKTexture(image: img)
        tex.filteringMode = .linear
        return tex
    }()

    private static func renderTracerTexture(size: CGSize, glowColor: UIColor, headFill: UIColor, headStroke: UIColor) -> SKTexture {
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            let cx = size.width * 0.5
            let glowRect = CGRect(x: cx - size.width * 0.28, y: 6, width: size.width * 0.56, height: size.height - 10)
            glowColor.withAlphaComponent(0.38).setFill()
            cg.addPath(UIBezierPath(roundedRect: glowRect, cornerRadius: glowRect.width * 0.5).cgPath)
            cg.fillPath()
            let tailRect = CGRect(x: cx - size.width * 0.14, y: 14, width: size.width * 0.28, height: size.height - 18)
            glowColor.setFill()
            cg.addPath(UIBezierPath(roundedRect: tailRect, cornerRadius: tailRect.width * 0.5).cgPath)
            cg.fillPath()
            let headW = size.width * 0.34
            let headH = size.height * 0.38
            let headRect = CGRect(x: cx - headW * 0.5, y: 4, width: headW, height: headH)
            let headPath = UIBezierPath(roundedRect: headRect, cornerRadius: headW * 0.48)
            headFill.setFill()
            headStroke.setStroke()
            cg.addPath(headPath.cgPath)
            cg.fillPath()
            cg.setLineWidth(1.8)
            cg.addPath(headPath.cgPath)
            cg.strokePath()
        }
        let tex = SKTexture(image: img)
        tex.filteringMode = .linear
        return tex
    }

    init(
        isPlayerOwned: Bool,
        isHeavyShell: Bool = false,
        piercesBrick: Bool = false,
        weaponTier: Int = 1,
        style: ProjectileStyle = .standard,
        damage: Int,
        velocity: CGVector,
        startPosition: CGPoint
    ) {
        self.isPlayerOwned = isPlayerOwned
        self.isHeavyShell = isHeavyShell
        self.piercesBrick = piercesBrick
        self.weaponTier = weaponTier
        self.style = style
        self.damage = damage

        let tex: SKTexture
        let spriteSize: CGSize
        let radius: CGFloat
        switch style {
        case .flame:
            tex = Self.flameJetTex
            spriteSize = CGSize(width: 34, height: 42)
            radius = 12.0
        case .railgunBeam:
            tex = Self.railgunBeamTex
            spriteSize = CGSize(width: 44, height: 112)
            radius = 15.0
        case .cryoBolt:
            tex = Self.cryoBoltTex
            spriteSize = CGSize(width: 26, height: 52)
            radius = 7.0
        case .standard:
            if isHeavyShell {
                tex = Self.heavyShellTex
                spriteSize = CGSize(width: 48, height: 78)
                radius = 14.0
            } else if isPlayerOwned && weaponTier >= 3 {
                tex = Self.playerTier3Tex
                spriteSize = CGSize(width: 28, height: 58)
                radius = 6.8
            } else if isPlayerOwned && weaponTier == 2 {
                tex = Self.playerTier2Tex
                spriteSize = CGSize(width: 24, height: 50)
                radius = 5.8
            } else if isPlayerOwned {
                tex = Self.playerTier1Tex
                spriteSize = CGSize(width: 22, height: 46)
                radius = 5.6
            } else {
                tex = Self.enemyTracerTex
                spriteSize = CGSize(width: 24, height: 50)
                radius = 6.0
            }
        }

        super.init(texture: tex, color: .clear, size: spriteSize)

        self.anchorPoint = CGPoint(x: 0.5, y: 0.72)
        self.position = startPosition
        self.zPosition = IsoAngleMath.dynamicZ(forY: startPosition.y, bias: 85)
        self.name = isPlayerOwned ? "player_bullet" : "enemy_bullet"
        self.zRotation = atan2(velocity.dy, velocity.dx) - .pi / 2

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
            body.contactTestBitMask = PhysicsCategory.enemy | PhysicsCategory.boss | PhysicsCategory.brick | PhysicsCategory.steel | PhysicsCategory.sandbag | PhysicsCategory.hq | PhysicsCategory.worldBorder | PhysicsCategory.enemyBullet | PhysicsCategory.fuelPipeline
        } else {
            body.contactTestBitMask = PhysicsCategory.player | PhysicsCategory.brick | PhysicsCategory.steel | PhysicsCategory.sandbag | PhysicsCategory.hq | PhysicsCategory.worldBorder | PhysicsCategory.fuelPipeline
        }
        self.physicsBody = body

        if style == .flame {
            run(SKAction.sequence([
                SKAction.group([
                    SKAction.scale(to: 1.45, duration: 0.72),
                    SKAction.sequence([SKAction.wait(forDuration: 0.48), SKAction.fadeOut(withDuration: 0.30)])
                ]),
                SKAction.removeFromParent()
            ]))
        }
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

// MARK: - Glowing 2.5D Isometric Supply Crate Pickup (Batched Halo Texture, 0 Glow Shaders)

final class PickupNode: SKSpriteNode {
    let pickupType: PickupType
    private var collected = false

    private static let haloTexture: SKTexture = {
        let size = CGSize(width: 96, height: 64)
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(x: 6, y: 6, width: size.width - 12, height: size.height - 12)
            UIColor.white.withAlphaComponent(0.30).setFill()
            cg.fillEllipse(in: rect)
            UIColor.white.withAlphaComponent(0.92).setStroke()
            cg.setLineWidth(3.2)
            cg.strokeEllipse(in: rect)
        }
        let tex = SKTexture(image: img)
        tex.filteringMode = .linear
        return tex
    }()

    init(type: PickupType, position: CGPoint) {
        self.pickupType = type
        let size = CGSize(width: 80, height: 80)
        let texture = AssetManager.shared.vehicleTexture(named: type.assetName, fallbackSize: size)
        super.init(texture: texture, color: .clear, size: size)

        self.position = position
        self.zPosition = IsoAngleMath.dynamicZ(forY: position.y)
        self.name = "pickup_crate"

        let tintCol: UIColor
        switch type {
        case .hpKit:
            tintCol = UIColor(red: 0.34, green: 0.98, blue: 0.54, alpha: 1.0)
        case .bombCrate:
            tintCol = UIColor(red: 1.0, green: 0.56, blue: 0.12, alpha: 1.0)
        case .weaponPower:
            tintCol = UIColor(red: 0.32, green: 0.86, blue: 1.0, alpha: 1.0)
        }

        let halo = SKSpriteNode(texture: Self.haloTexture, color: tintCol, size: CGSize(width: 90, height: 56))
        halo.colorBlendFactor = 1.0
        halo.position = CGPoint(x: 0, y: -18)
        halo.zPosition = -1
        addChild(halo)

        halo.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.group([SKAction.scale(to: 1.24, duration: 0.62), SKAction.fadeAlpha(to: 0.35, duration: 0.62)]),
            SKAction.group([SKAction.scale(to: 0.94, duration: 0.62), SKAction.fadeAlpha(to: 0.95, duration: 0.62)])
        ])))

        run(SKAction.repeatForever(SKAction.sequence([
            SKAction.moveBy(x: 0, y: 6.0, duration: 0.55),
            SKAction.moveBy(x: 0, y: -6.0, duration: 0.55)
        ])))
        run(SKAction.sequence([
            SKAction.wait(forDuration: 15.0),
            SKAction.repeat(SKAction.sequence([
                SKAction.fadeAlpha(to: 0.28, duration: 0.18),
                SKAction.fadeAlpha(to: 1.0, duration: 0.18)
            ]), count: 8),
            SKAction.removeFromParent()
        ]))

        let body = SKPhysicsBody(circleOfRadius: 36)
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
