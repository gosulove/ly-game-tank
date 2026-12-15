import SpriteKit

// MARK: - 2.5D Isometric Battlefield Environment Builder (Roads, Crosswalks, Canal & Bridges)

enum IsometricEnvironmentBuilder {

    static func buildGroundAndRoads(
        stage: StageMapData,
        groundLayer: SKNode,
        physicsLayer: SKNode
    ) {
        let worldW = CGFloat(stage.worldWidth)
        let worldH = CGFloat(stage.worldHeight)
        let groundTex = AssetManager.shared.tileTexture(named: "tile_ground", fallbackSize: CGSize(width: 128, height: 128))
        let tileSpan: CGFloat = 128

        // Extend ground well beyond world bounds so camera shake / wide screens never expose empty voids
        let minX = -448
        let maxX = Int(worldW) + 448
        let minY = -448
        let maxY = Int(worldH) + 448

        var y = minY
        while y < maxY {
            var x = minX
            while x < maxX {
                let patch = SKSpriteNode(texture: groundTex, size: CGSize(width: tileSpan + 1, height: tileSpan + 1))
                patch.position = CGPoint(x: CGFloat(x) + tileSpan * 0.5, y: CGFloat(y) + tileSpan * 0.5)
                patch.zPosition = 0
                groundLayer.addChild(patch)
                x += Int(tileSpan)
            }
            y += Int(tileSpan)
        }

        // Subtle battlefield perimeter tactical boundary frame
        let borderRect = SKShapeNode(rect: CGRect(x: 0, y: 0, width: worldW, height: worldH))
        borderRect.strokeColor = UIColor(red: 0.90, green: 0.32, blue: 0.0, alpha: 0.35)
        borderRect.lineWidth = 4
        borderRect.fillColor = .clear
        borderRect.zPosition = 8
        groundLayer.addChild(borderRect)

        // Build two-lane urban asphalt road segments
        for seg in stage.roads.segments {
            addAsphaltRoadSegment(
                from: CGPoint(x: seg.startX, y: seg.startY),
                to: CGPoint(x: seg.endX, y: seg.endY),
                width: CGFloat(seg.width),
                into: groundLayer
            )
        }

        // Central asphalt intersection plaza patch (smoothly joins crossroads)
        let plazaCenter = stage.roads.intersectionCenter.cgPoint
        let plaza = SKShapeNode(circleOfRadius: CGFloat(stage.roads.laneWidth) * 0.86)
        plaza.position = plazaCenter
        plaza.fillColor = UIColor(red: 0.21, green: 0.22, blue: 0.23, alpha: 1.0)
        plaza.strokeColor = UIColor(red: 0.34, green: 0.33, blue: 0.30, alpha: 0.9)
        plaza.lineWidth = 4
        plaza.zPosition = 18
        groundLayer.addChild(plaza)

        // Crisp white urban Zebra Crosswalks at intersection approaches
        for cw in stage.roads.crosswalks {
            addZebraCrosswalk(
                at: CGPoint(x: cw.x, y: cw.y),
                angleDeg: CGFloat(cw.angleDeg),
                width: CGFloat(cw.width),
                into: groundLayer
            )
        }

        // Shimmering Water Canal + Concrete Embankments + 3 Reinforced Concrete Bridges
        buildCanalAndBridges(stage: stage, groundLayer: groundLayer, physicsLayer: physicsLayer)

        // Blast craters across roads and war-torn shoulders
        let craterTex = AssetManager.shared.tileTexture(named: "prop_crater", fallbackSize: CGSize(width: 84, height: 84))
        for crater in stage.craters {
            let sz = 82.0 * CGFloat(crater.scale)
            let node = SKSpriteNode(texture: craterTex, size: CGSize(width: sz, height: sz))
            node.position = CGPoint(x: crater.x, y: crater.y)
            node.zPosition = 46
            groundLayer.addChild(node)
        }
    }

    private static func addAsphaltRoadSegment(from a: CGPoint, to b: CGPoint, width: CGFloat, into layer: SKNode) {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let length = hypot(dx, dy)
        let angle = atan2(dy, dx)
        let mid = CGPoint(x: (a.x + b.x) * 0.5, y: (a.y + b.y) * 0.5)

        let container = SKNode()
        container.position = mid
        container.zRotation = angle
        container.zPosition = 14

        // Concrete curb shoulders
        let curb = SKShapeNode(rectOf: CGSize(width: length, height: width + 14))
        curb.fillColor = UIColor(red: 0.43, green: 0.41, blue: 0.37, alpha: 1.0)
        curb.strokeColor = UIColor(red: 0.24, green: 0.22, blue: 0.20, alpha: 0.9)
        curb.lineWidth = 2
        container.addChild(curb)

        // Dark weathered asphalt surface
        let asphalt = SKShapeNode(rectOf: CGSize(width: length, height: width))
        asphalt.fillColor = UIColor(red: 0.21, green: 0.22, blue: 0.23, alpha: 1.0)
        asphalt.strokeColor = .clear
        container.addChild(asphalt)

        // Subtle outer white lane edges
        for side: CGFloat in [-1, 1] {
            let edge = SKShapeNode(rectOf: CGSize(width: length, height: 2.5))
            edge.position = CGPoint(x: 0, y: side * (width * 0.44))
            edge.fillColor = UIColor(white: 0.85, alpha: 0.35)
            edge.strokeColor = .clear
            container.addChild(edge)
        }

        // Dashed tactical yellow center divider
        let dashStep: CGFloat = 46
        var cursor = -length * 0.46
        while cursor < length * 0.46 {
            let dash = SKShapeNode(rectOf: CGSize(width: 22, height: 3.5), cornerRadius: 1)
            dash.position = CGPoint(x: cursor, y: 0)
            dash.fillColor = UIColor(red: 0.90, green: 0.72, blue: 0.20, alpha: 0.72)
            dash.strokeColor = .clear
            container.addChild(dash)
            cursor += dashStep
        }

        layer.addChild(container)
    }

    private static func addZebraCrosswalk(at center: CGPoint, angleDeg: CGFloat, width: CGFloat, into layer: SKNode) {
        let holder = SKNode()
        holder.position = center
        holder.zRotation = angleDeg * .pi / 180.0
        holder.zPosition = 24

        let stripeCount = 6
        let spacing = width / CGFloat(stripeCount)
        for i in 0..<stripeCount {
            let yOffset = -width * 0.5 + (CGFloat(i) + 0.5) * spacing
            let stripe = SKShapeNode(rectOf: CGSize(width: 26, height: spacing * 0.52), cornerRadius: 1)
            stripe.position = CGPoint(x: 0, y: yOffset)
            stripe.fillColor = UIColor(red: 0.92, green: 0.90, blue: 0.84, alpha: 0.82)
            stripe.strokeColor = .clear
            holder.addChild(stripe)
        }
        layer.addChild(holder)
    }

    private static func buildCanalAndBridges(stage: StageMapData, groundLayer: SKNode, physicsLayer: SKNode) {
        let worldW = CGFloat(stage.worldWidth)
        let cy = CGFloat(stage.canal.centerY)
        let ch = CGFloat(stage.canal.height)

        // Concrete canal retaining walls (North & South banks)
        let bankNode = SKShapeNode(rectOf: CGSize(width: worldW + 900, height: ch + 26))
        bankNode.position = CGPoint(x: worldW * 0.5, y: cy)
        bankNode.fillColor = UIColor(red: 0.36, green: 0.35, blue: 0.32, alpha: 1.0)
        bankNode.strokeColor = UIColor(red: 0.16, green: 0.17, blue: 0.18, alpha: 1.0)
        bankNode.lineWidth = 3
        bankNode.zPosition = 26
        groundLayer.addChild(bankNode)

        // Deep shimmering tactical canal water
        let waterNode = SKShapeNode(rectOf: CGSize(width: worldW + 900, height: ch))
        waterNode.position = CGPoint(x: worldW * 0.5, y: cy)
        waterNode.fillColor = UIColor(red: 0.10, green: 0.27, blue: 0.37, alpha: 1.0)
        waterNode.strokeColor = UIColor(red: 0.06, green: 0.16, blue: 0.24, alpha: 1.0)
        waterNode.lineWidth = 4
        waterNode.zPosition = 28
        groundLayer.addChild(waterNode)

        // Animated water surface shimmer streaks
        for row in [-26.0, 0.0, 26.0] {
            var x: CGFloat = -200
            while x < worldW + 200 {
                let wave = SKShapeNode(rectOf: CGSize(width: CGFloat.random(in: 38...84), height: 3), cornerRadius: 1.5)
                wave.position = CGPoint(x: x, y: cy + CGFloat(row) + CGFloat.random(in: -5...5))
                wave.fillColor = UIColor(red: 0.42, green: 0.72, blue: 0.85, alpha: 0.38)
                wave.strokeColor = .clear
                wave.zPosition = 29
                groundLayer.addChild(wave)

                let dur = Double.random(in: 1.3...2.2)
                wave.run(SKAction.repeatForever(SKAction.sequence([
                    SKAction.group([SKAction.moveBy(x: 24, y: 0, duration: dur), SKAction.fadeAlpha(to: 0.15, duration: dur)]),
                    SKAction.group([SKAction.moveBy(x: -24, y: 0, duration: dur), SKAction.fadeAlpha(to: 0.48, duration: dur)])
                ])))
                x += CGFloat.random(in: 85...140)
            }
        }

        // Compute non-bridge water spans for continuous tank-blocking physics (projectiles fly right over!)
        let sortedBridges = stage.canal.bridges.sorted { $0.x < $1.x }
        var cursorX: CGFloat = 0
        for bridge in sortedBridges {
            let bLeft = CGFloat(bridge.x - bridge.width * 0.5)
            let bRight = CGFloat(bridge.x + bridge.width * 0.5)
            if bLeft > cursorX + 4 {
                addWaterBlocker(fromX: cursorX, toX: bLeft, centerY: cy, height: ch, into: physicsLayer)
            }
            addConcreteBridge(centerX: CGFloat(bridge.x), centerY: cy, width: CGFloat(bridge.width), height: ch + 34, into: groundLayer, physicsLayer: physicsLayer)
            cursorX = bRight
        }
        if worldW > cursorX + 4 {
            addWaterBlocker(fromX: cursorX, toX: worldW, centerY: cy, height: ch, into: physicsLayer)
        }
    }

    private static func addWaterBlocker(fromX: CGFloat, toX: CGFloat, centerY: CGFloat, height: CGFloat, into layer: SKNode) {
        let w = toX - fromX
        let node = SKNode()
        node.position = CGPoint(x: fromX + w * 0.5, y: centerY)
        let body = SKPhysicsBody(rectangleOf: CGSize(width: w, height: height))
        body.isDynamic = false
        body.friction = 0
        body.restitution = 0
        body.categoryBitMask = PhysicsCategory.water
        body.collisionBitMask = PhysicsCategory.player | PhysicsCategory.enemy | PhysicsCategory.boss
        body.contactTestBitMask = PhysicsCategory.none
        node.physicsBody = body
        layer.addChild(node)
    }

    private static func addConcreteBridge(centerX: CGFloat, centerY: CGFloat, width: CGFloat, height: CGFloat, into groundLayer: SKNode, physicsLayer: SKNode) {
        let bridge = SKNode()
        bridge.position = CGPoint(x: centerX, y: centerY)
        bridge.zPosition = 36

        // Bridge cast shadow onto canal water
        let shadow = SKShapeNode(rectOf: CGSize(width: width + 18, height: height - 8), cornerRadius: 3)
        shadow.position = CGPoint(x: 10, y: -6)
        shadow.fillColor = UIColor(white: 0.0, alpha: 0.35)
        shadow.strokeColor = .clear
        bridge.addChild(shadow)

        // Reinforced concrete bridge deck
        let deck = SKShapeNode(rectOf: CGSize(width: width, height: height), cornerRadius: 4)
        deck.fillColor = UIColor(red: 0.45, green: 0.44, blue: 0.40, alpha: 1.0)
        deck.strokeColor = UIColor(red: 0.22, green: 0.22, blue: 0.21, alpha: 1.0)
        deck.lineWidth = 3
        bridge.addChild(deck)

        // Asphalt driving surface across bridge
        let road = SKShapeNode(rectOf: CGSize(width: width - 26, height: height - 4))
        road.fillColor = UIColor(red: 0.23, green: 0.24, blue: 0.25, alpha: 1.0)
        road.strokeColor = .clear
        bridge.addChild(road)

        // Concrete expansion seams
        for sy in [-height * 0.28, 0, height * 0.28] {
            let seam = SKShapeNode(rectOf: CGSize(width: width - 24, height: 2))
            seam.position = CGPoint(x: 0, y: sy)
            seam.fillColor = UIColor(white: 0.12, alpha: 0.5)
            seam.strokeColor = .clear
            bridge.addChild(seam)
        }

        // Raised concrete bridge parapets (left & right guardrails)
        for side: CGFloat in [-1, 1] {
            let railX = side * (width * 0.5 - 6)
            let rail = SKShapeNode(rectOf: CGSize(width: 12, height: height + 4), cornerRadius: 3)
            rail.position = CGPoint(x: railX, y: 0)
            rail.fillColor = UIColor(red: 0.62, green: 0.60, blue: 0.55, alpha: 1.0)
            rail.strokeColor = UIColor(red: 0.18, green: 0.18, blue: 0.18, alpha: 1.0)
            rail.lineWidth = 2
            bridge.addChild(rail)

            // Orange hazard stripe accents on bridge ends
            for endY in [-height * 0.44, height * 0.44] {
                let mark = SKShapeNode(rectOf: CGSize(width: 10, height: 8))
                mark.position = CGPoint(x: railX, y: endY)
                mark.fillColor = UIColor(red: 0.90, green: 0.32, blue: 0.0, alpha: 0.9)
                mark.strokeColor = .clear
                bridge.addChild(mark)
            }

            // Thin physics guardrail so tanks don't slip sideways off bridge into canal
            let railCollider = SKNode()
            railCollider.position = CGPoint(x: centerX + railX, y: centerY)
            let body = SKPhysicsBody(rectangleOf: CGSize(width: 10, height: height - 8))
            body.isDynamic = false
            body.friction = 0
            body.categoryBitMask = PhysicsCategory.water
            body.collisionBitMask = PhysicsCategory.player | PhysicsCategory.enemy | PhysicsCategory.boss
            body.contactTestBitMask = PhysicsCategory.none
            railCollider.physicsBody = body
            physicsLayer.addChild(railCollider)
        }

        groundLayer.addChild(bridge)
    }
}

// MARK: - Destructible 2.5D Isometric Structures (Red Brick Ruins & Sandbags)

final class DestructibleStructureNode: SKSpriteNode {
    enum Kind {
        case brickRuin
        case sandbag
    }

    let kind: Kind
    private(set) var hitPoints: Int
    private let maxHitPoints: Int
    private(set) var isDestroyed: Bool = false

    init(kind: Kind, position: CGPoint, hp: Int) {
        self.kind = kind
        let initialHP = max(1, hp)
        self.hitPoints = initialHP
        self.maxHitPoints = initialHP

        let texName = (kind == .brickRuin) ? "prop_brick_ruin_full" : "prop_sandbag"
        let size = (kind == .brickRuin) ? CGSize(width: 112, height: 112) : CGSize(width: 84, height: 84)
        let texture = AssetManager.shared.tileTexture(named: texName, fallbackSize: size)
        super.init(texture: texture, color: .clear, size: size)

        self.position = position
        self.zPosition = IsoAngleMath.dynamicZ(forY: position.y)
        self.name = (kind == .brickRuin) ? "brick_ruin" : "sandbag"

        // Continuous rounded/chamfered ground-footprint physics body so tanks glide smoothly past corners
        let hitRadius: CGFloat = (kind == .brickRuin) ? 36 : 26
        let body = SKPhysicsBody(circleOfRadius: hitRadius, center: CGPoint(x: 0, y: -12))
        body.isDynamic = false
        body.friction = 0
        body.restitution = 0
        body.categoryBitMask = (kind == .brickRuin) ? PhysicsCategory.brick : PhysicsCategory.sandbag
        body.collisionBitMask = PhysicsCategory.player | PhysicsCategory.enemy | PhysicsCategory.boss
        body.contactTestBitMask = PhysicsCategory.playerBullet | PhysicsCategory.enemyBullet
        self.physicsBody = body
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Applies damage; transitions through 2.5D collapse stages and converts into passable rubble when destroyed.
    @discardableResult
    func applyDamage(_ amount: Int = 1) -> Bool {
        guard !isDestroyed else { return false }
        hitPoints -= amount
        if hitPoints <= 0 {
            collapseToRubble()
            return true
        }
        if kind == .brickRuin {
            if hitPoints == 2 {
                texture = AssetManager.shared.tileTexture(named: "prop_brick_ruin_damaged")
            } else if hitPoints == 1 {
                texture = AssetManager.shared.tileTexture(named: "prop_brick_ruin_critical")
            }
        } else {
            alpha = max(0.72, CGFloat(hitPoints) / CGFloat(maxHitPoints))
        }
        run(SKAction.sequence([
            SKAction.colorize(with: .white, colorBlendFactor: 0.45, duration: 0.04),
            SKAction.colorize(withColorBlendFactor: 0.0, duration: 0.08)
        ]))
        return false
    }

    private func collapseToRubble() {
        isDestroyed = true
        physicsBody = nil
        if kind == .brickRuin {
            texture = AssetManager.shared.tileTexture(named: "prop_rubble", fallbackSize: CGSize(width: 96, height: 96))
            size = CGSize(width: 94, height: 94)
            zPosition = 50 // Passable scorched rubble on ground layer
            alpha = 0.92
        } else {
            removeFromParent()
        }
    }
}

// MARK: - Indestructible Steel Anti-Tank Hedgehog

final class SteelHedgehogNode: SKSpriteNode {
    init(position: CGPoint) {
        let size = CGSize(width: 74, height: 74)
        let texture = AssetManager.shared.tileTexture(named: "prop_hedgehog", fallbackSize: size)
        super.init(texture: texture, color: .clear, size: size)

        self.position = position
        self.zPosition = IsoAngleMath.dynamicZ(forY: position.y)
        self.name = "steel_hedgehog"

        let body = SKPhysicsBody(circleOfRadius: 23, center: CGPoint(x: 0, y: -8))
        body.isDynamic = false
        body.friction = 0
        body.restitution = 0
        body.categoryBitMask = PhysicsCategory.steel
        body.collisionBitMask = PhysicsCategory.player | PhysicsCategory.enemy | PhysicsCategory.boss
        body.contactTestBitMask = PhysicsCategory.playerBullet | PhysicsCategory.enemyBullet
        self.physicsBody = body
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

// MARK: - Semi-Transparent Camouflage Bush Cluster

final class IsoBushNode: SKSpriteNode {
    init(position: CGPoint) {
        let size = CGSize(width: 100, height: 100)
        let texture = AssetManager.shared.tileTexture(named: "prop_bush", fallbackSize: size)
        super.init(texture: texture, color: .clear, size: size)

        self.position = position
        // Slightly elevated bias so bushes visually shroud tanks driving into them
        self.zPosition = IsoAngleMath.dynamicZ(forY: position.y, bias: 26)
        self.name = "iso_bush"
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setVehicleInside(_ inside: Bool) {
        let target: CGFloat = inside ? 0.40 : 0.95
        if abs(alpha - target) > 0.05 {
            removeAction(forKey: "bushFade")
            run(SKAction.fadeAlpha(to: target, duration: 0.14), withKey: "bushFade")
        }
    }
}

// MARK: - Allied Command HQ Bunker with Animated Radar Dish

final class CommandHQNode: SKSpriteNode {
    private(set) var isDestroyed: Bool = false
    private let radarSpinner = SKNode()

    init(position: CGPoint) {
        let size = CGSize(width: 134, height: 134)
        let texture = AssetManager.shared.tileTexture(named: "prop_hq_bunker", fallbackSize: size)
        super.init(texture: texture, color: .clear, size: size)

        self.position = position
        self.zPosition = IsoAngleMath.dynamicZ(forY: position.y)
        self.name = "hq_bunker"

        // Animated rooftop tactical radar sweep bar
        radarSpinner.position = CGPoint(x: -22, y: 26)
        radarSpinner.zPosition = 5
        let bar = SKShapeNode(rectOf: CGSize(width: 22, height: 4), cornerRadius: 2)
        bar.fillColor = UIColor(red: 1.0, green: 0.76, blue: 0.20, alpha: 0.95)
        bar.strokeColor = UIColor(red: 0.16, green: 0.18, blue: 0.20, alpha: 1.0)
        bar.lineWidth = 1
        radarSpinner.addChild(bar)

        let pingRing = SKShapeNode(circleOfRadius: 6)
        pingRing.strokeColor = UIColor(red: 0.30, green: 0.95, blue: 0.48, alpha: 0.7)
        pingRing.fillColor = .clear
        pingRing.lineWidth = 1.2
        radarSpinner.addChild(pingRing)
        pingRing.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.group([SKAction.scale(to: 2.6, duration: 1.4), SKAction.fadeOut(withDuration: 1.4)]),
            SKAction.group([SKAction.scale(to: 0.6, duration: 0), SKAction.fadeAlpha(to: 0.75, duration: 0)])
        ])))
        radarSpinner.run(SKAction.repeatForever(SKAction.rotate(byAngle: .pi * 2, duration: 2.6)))
        addChild(radarSpinner)

        let body = SKPhysicsBody(circleOfRadius: 42, center: CGPoint(x: 0, y: -12))
        body.isDynamic = false
        body.friction = 0
        body.restitution = 0
        body.categoryBitMask = PhysicsCategory.hq
        body.collisionBitMask = PhysicsCategory.player | PhysicsCategory.enemy | PhysicsCategory.boss
        body.contactTestBitMask = PhysicsCategory.enemyBullet | PhysicsCategory.playerBullet
        self.physicsBody = body
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func markDestroyed() {
        guard !isDestroyed else { return }
        isDestroyed = true
        radarSpinner.removeAllActions()
        radarSpinner.isHidden = true
        texture = AssetManager.shared.tileTexture(named: "prop_hq_destroyed", fallbackSize: size)
        physicsBody?.categoryBitMask = PhysicsCategory.none
    }
}
