import SpriteKit

// MARK: - Unified 45° Isometric (±30° Screen Axis) Battlefield Environment Builder

enum IsometricEnvironmentBuilder {

    static func buildGroundAndRoads(
        stage: StageMapData,
        groundLayer: SKNode,
        physicsLayer: SKNode,
        actorLayer: SKNode
    ) {
        let worldW = CGFloat(stage.worldWidth)
        let worldH = CGFloat(stage.worldHeight)
        let groundTex = AssetManager.shared.tileTexture(named: "tile_ground", fallbackSize: CGSize(width: 256, height: 256))
        let tileSpan: CGFloat = 256

        let minX = -512
        let maxX = Int(worldW) + 512
        let minY = -512
        let maxY = Int(worldH) + 512

        var y = minY
        while y < maxY {
            var x = minX
            while x < maxX {
                let patch = SKSpriteNode(texture: groundTex, size: CGSize(width: tileSpan + 2, height: tileSpan + 2))
                patch.position = CGPoint(x: CGFloat(x) + tileSpan * 0.5, y: CGFloat(y) + tileSpan * 0.5)
                patch.zPosition = 0
                groundLayer.addChild(patch)
                x += Int(tileSpan)
            }
            y += Int(tileSpan)
        }

        // Subtle battlefield tactical perimeter line
        let borderRect = SKShapeNode(rect: CGRect(x: 0, y: 0, width: worldW, height: worldH))
        borderRect.strokeColor = UIColor(red: 0.90, green: 0.32, blue: 0.0, alpha: 0.35)
        borderRect.lineWidth = 5
        borderRect.fillColor = .clear
        borderRect.zPosition = 8
        groundLayer.addChild(borderRect)

        // Two-lane weathered asphalt urban roads aligned strictly to ±30° isometric axes
        let plazaCenter = stage.roads.intersectionCenter.cgPoint
        for seg in stage.roads.segments {
            addAsphaltRoadSegment(
                from: CGPoint(x: seg.startX, y: seg.startY),
                to: CGPoint(x: seg.endX, y: seg.endY),
                width: CGFloat(seg.width),
                intersectionCenter: plazaCenter,
                into: groundLayer
            )
        }

        // Exact geometric intersection parallelogram joining Avenue A (+30°) & Avenue B (-30°) cleanly (zero black hexagon!)
        addCleanCrossroadsIntersection(
            center: plazaCenter,
            laneWidth: CGFloat(stage.roads.laneWidth),
            into: groundLayer
        )

        // 4 Crisp White Parallel Zebra Crosswalks + Stop Bars outside intersection box
        for cw in stage.roads.crosswalks {
            addZebraCrosswalk(
                at: CGPoint(x: cw.x, y: cw.y),
                angleDeg: CGFloat(cw.angleDeg),
                width: CGFloat(cw.width),
                into: groundLayer
            )
        }

        // Strictly 45°-Isometric (+30° screen axis) Water Canal + Perpendicular Concrete Bridges!
        buildAngledCanalAndBridges(stage: stage, groundLayer: groundLayer, physicsLayer: physicsLayer)

        // Scorched blast craters
        let craterTex = AssetManager.shared.tileTexture(named: "prop_crater", fallbackSize: CGSize(width: 128, height: 128))
        for crater in stage.craters {
            let sz = 116.0 * CGFloat(crater.scale)
            let node = SKSpriteNode(texture: craterTex, size: CGSize(width: sz, height: sz))
            node.position = CGPoint(x: crater.x, y: crater.y)
            node.zPosition = 46
            groundLayer.addChild(node)
        }

        // Decorative weathered oil drums & roadside debris props (Y-sorted on actor layer)
        if let barrels = stage.barrels {
            let barrelTex = AssetManager.shared.tileTexture(named: "prop_barrel", fallbackSize: CGSize(width: 68, height: 68))
            for pt in barrels {
                let barrel = SKSpriteNode(texture: barrelTex, size: CGSize(width: 66, height: 66))
                barrel.position = pt.cgPoint
                barrel.zPosition = IsoAngleMath.dynamicZ(forY: pt.cgPoint.y, bias: -8)
                actorLayer.addChild(barrel)
            }
        }
    }

    private static func addCleanCrossroadsIntersection(center: CGPoint, laneWidth: CGFloat, into layer: SKNode) {
        // Exact ±30° isometric unit vectors
        let eAx: CGFloat = 0.8660254
        let eAy: CGFloat = 0.5
        let eBx: CGFloat = -0.8660254
        let eBy: CGFloat = 0.5

        // Half-length along each axis so parallelogram edges align flush with the two 178pt-wide road edges:
        // halfAxis = (laneWidth / 2) / sin(60°)
        let halfAxis = (laneWidth * 0.5) / 0.8660254
        let curbHalf = ((laneWidth + 22) * 0.5) / 0.8660254

        func makeDiamond(h: CGFloat) -> CGPath {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: center.x - h * eAx - h * eBx, y: center.y - h * eAy - h * eBy))
            p.addLine(to: CGPoint(x: center.x + h * eAx - h * eBx, y: center.y + h * eAy - h * eBy))
            p.addLine(to: CGPoint(x: center.x + h * eAx + h * eBx, y: center.y + h * eAy + h * eBy))
            p.addLine(to: CGPoint(x: center.x - h * eAx + h * eBx, y: center.y - h * eAy + h * eBy))
            p.closeSubpath()
            return p
        }

        // Clean gray concrete sidewalk corner curb aprons at all 4 corners
        let curbPatch = SKShapeNode(path: makeDiamond(h: curbHalf))
        curbPatch.fillColor = UIColor(red: 0.50, green: 0.48, blue: 0.44, alpha: 1.0)
        curbPatch.strokeColor = UIColor(red: 0.22, green: 0.22, blue: 0.21, alpha: 0.9)
        curbPatch.lineWidth = 2.0
        curbPatch.zPosition = 16
        layer.addChild(curbPatch)

        // Seamless weathered asphalt center box (covers curb seams cleanly, no dark rim!)
        let asphaltBox = SKShapeNode(path: makeDiamond(h: halfAxis + 1.5))
        asphaltBox.fillColor = UIColor(red: 0.23, green: 0.24, blue: 0.25, alpha: 1.0)
        asphaltBox.strokeColor = .clear
        asphaltBox.zPosition = 20
        layer.addChild(asphaltBox)

        // Subtle manhole cover & faint tire wear center mark
        let manhole = SKShapeNode(ellipseOf: CGSize(width: 24, height: 15))
        manhole.position = center
        manhole.fillColor = UIColor(red: 0.17, green: 0.18, blue: 0.19, alpha: 0.9)
        manhole.strokeColor = UIColor(red: 0.34, green: 0.35, blue: 0.36, alpha: 0.8)
        manhole.lineWidth = 1.6
        manhole.zPosition = 21
        layer.addChild(manhole)
    }

    private static func addAsphaltRoadSegment(
        from a: CGPoint,
        to b: CGPoint,
        width: CGFloat,
        intersectionCenter: CGPoint,
        into layer: SKNode
    ) {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let length = hypot(dx, dy)
        let angle = atan2(dy, dx)
        let mid = CGPoint(x: (a.x + b.x) * 0.5, y: (a.y + b.y) * 0.5)

        let container = SKNode()
        container.position = mid
        container.zRotation = angle
        container.zPosition = 14

        // Gray concrete raised sidewalk curb shoulders
        let curbShadow = SKShapeNode(rectOf: CGSize(width: length, height: width + 24))
        curbShadow.position = CGPoint(x: 0, y: -3)
        curbShadow.fillColor = UIColor(white: 0.0, alpha: 0.26)
        curbShadow.strokeColor = .clear
        container.addChild(curbShadow)

        let curb = SKShapeNode(rectOf: CGSize(width: length, height: width + 22))
        curb.fillColor = UIColor(red: 0.50, green: 0.48, blue: 0.44, alpha: 1.0)
        curb.strokeColor = UIColor(red: 0.18, green: 0.18, blue: 0.18, alpha: 0.95)
        curb.lineWidth = 2.2
        container.addChild(curb)

        // Weathered urban asphalt driving lanes (consistent tone matching intersection box!)
        let asphalt = SKShapeNode(rectOf: CGSize(width: length, height: width))
        asphalt.fillColor = UIColor(red: 0.23, green: 0.24, blue: 0.25, alpha: 1.0)
        asphalt.strokeColor = .clear
        container.addChild(asphalt)

        // Subtle dark tire wear tracks along both lanes
        for laneY in [-width * 0.24, width * 0.24] {
            let rut = SKShapeNode(rectOf: CGSize(width: length, height: width * 0.17))
            rut.position = CGPoint(x: 0, y: laneY)
            rut.fillColor = UIColor(red: 0.17, green: 0.18, blue: 0.19, alpha: 0.40)
            rut.strokeColor = .clear
            container.addChild(rut)
        }

        // Crisp outer white road shoulder stripes
        for side: CGFloat in [-1, 1] {
            let edge = SKShapeNode(rectOf: CGSize(width: length, height: 3.0))
            edge.position = CGPoint(x: 0, y: side * (width * 0.45))
            edge.fillColor = UIColor(red: 0.90, green: 0.88, blue: 0.82, alpha: 0.46)
            edge.strokeColor = .clear
            container.addChild(edge)
        }

        // Double-yellow center road divider lines (skipping right through the intersection plaza!)
        let cosA = cos(angle)
        let sinA = sin(angle)
        let dashStep: CGFloat = 46
        var cursor = -length * 0.48
        while cursor < length * 0.48 {
            let worldX = mid.x + cursor * cosA
            let worldY = mid.y + cursor * sinA
            // Keep center intersection box free of yellow stripes
            if hypot(worldX - intersectionCenter.x, worldY - intersectionCenter.y) > width * 1.15 {
                for dyLine: CGFloat in [-3.5, 3.5] {
                    let stripe = SKShapeNode(rectOf: CGSize(width: 38, height: 3.0), cornerRadius: 0.8)
                    stripe.position = CGPoint(x: cursor, y: dyLine)
                    stripe.fillColor = UIColor(red: 0.94, green: 0.76, blue: 0.22, alpha: 0.84)
                    stripe.strokeColor = .clear
                    container.addChild(stripe)
                }
            }
            cursor += dashStep
        }

        layer.addChild(container)
    }

    private static func addZebraCrosswalk(at center: CGPoint, angleDeg: CGFloat, width: CGFloat, into layer: SKNode) {
        let holder = SKNode()
        holder.position = center
        holder.zRotation = angleDeg * .pi / 180.0
        holder.zPosition = 23

        // Crisp parallel white zebra bars
        let stripeCount = 6
        let spacing = width / CGFloat(stripeCount)
        for i in 0..<stripeCount {
            let yOffset = -width * 0.5 + (CGFloat(i) + 0.5) * spacing
            let stripe = SKShapeNode(rectOf: CGSize(width: 32, height: spacing * 0.50), cornerRadius: 1.5)
            stripe.position = CGPoint(x: 0, y: yOffset)
            stripe.fillColor = UIColor(red: 0.93, green: 0.91, blue: 0.86, alpha: 0.86)
            stripe.strokeColor = .clear
            holder.addChild(stripe)
        }
        layer.addChild(holder)
    }

    /// Builds a strictly 45°-isometric (+30° axis) shimmering water canal with angled concrete retaining walls
    /// and perpendicular (-30° axis) reinforced concrete bridges with cast shadows and guardrails.
    private static func buildAngledCanalAndBridges(stage: StageMapData, groundLayer: SKNode, physicsLayer: SKNode) {
        let canal = stage.canal
        let origin = CGPoint(x: canal.originX, y: canal.originY)
        let angleRad = CGFloat(canal.angleDeg) * .pi / 180.0
        let length = CGFloat(canal.length)
        let width = CGFloat(canal.width)

        let canalContainer = SKNode()
        canalContainer.position = origin
        canalContainer.zRotation = angleRad
        canalContainer.zPosition = 26

        // Stepped concrete canal embankment walls (2.5D depth)
        let outerBank = SKShapeNode(rectOf: CGSize(width: length, height: width + 34))
        outerBank.fillColor = UIColor(red: 0.42, green: 0.40, blue: 0.36, alpha: 1.0)
        outerBank.strokeColor = UIColor(red: 0.14, green: 0.15, blue: 0.16, alpha: 1.0)
        outerBank.lineWidth = 3.5
        canalContainer.addChild(outerBank)

        let innerWall = SKShapeNode(rectOf: CGSize(width: length, height: width + 12))
        innerWall.fillColor = UIColor(red: 0.24, green: 0.25, blue: 0.25, alpha: 1.0)
        innerWall.strokeColor = .clear
        canalContainer.addChild(innerWall)

        // Deep tactical canal water surface
        let water = SKShapeNode(rectOf: CGSize(width: length, height: width))
        water.fillColor = UIColor(red: 0.10, green: 0.28, blue: 0.38, alpha: 1.0)
        water.strokeColor = UIColor(red: 0.05, green: 0.15, blue: 0.22, alpha: 1.0)
        water.lineWidth = 4
        canalContainer.addChild(water)

        // Deep bank shadow on upper edge of water for genuine 2.5D vertical depth!
        let bankShadow = SKShapeNode(rectOf: CGSize(width: length, height: 18))
        bankShadow.position = CGPoint(x: 0, y: width * 0.5 - 9)
        bankShadow.fillColor = UIColor(red: 0.04, green: 0.12, blue: 0.18, alpha: 0.65)
        bankShadow.strokeColor = .clear
        canalContainer.addChild(bankShadow)

        // Animated water surface glint streaks flowing along the +30° canal axis
        for rowY in [-width * 0.28, 0.0, width * 0.24] {
            var cx = -length * 0.45
            while cx < length * 0.45 {
                let wave = SKShapeNode(rectOf: CGSize(width: CGFloat.random(in: 48...102), height: 3.5), cornerRadius: 1.5)
                wave.position = CGPoint(x: cx, y: rowY + CGFloat.random(in: -6...6))
                wave.fillColor = UIColor(red: 0.46, green: 0.76, blue: 0.88, alpha: 0.42)
                wave.strokeColor = .clear
                canalContainer.addChild(wave)

                let dur = Double.random(in: 1.4...2.4)
                wave.run(SKAction.repeatForever(SKAction.sequence([
                    SKAction.group([SKAction.moveBy(x: 34, y: 0, duration: dur), SKAction.fadeAlpha(to: 0.14, duration: dur)]),
                    SKAction.group([SKAction.moveBy(x: -34, y: 0, duration: dur), SKAction.fadeAlpha(to: 0.50, duration: dur)])
                ])))
                cx += CGFloat.random(in: 105...168)
            }
        }
        groundLayer.addChild(canalContainer)

        // Place angled water collision blockers in non-bridge segments & build perpendicular concrete bridges
        let sortedBridges = canal.bridges.sorted { $0.offsetAlongCanal < $1.offsetAlongCanal }
        let startOffset = -length * 0.5
        let endOffset = length * 0.5
        var cursor = startOffset

        let cosA = cos(angleRad)
        let sinA = sin(angleRad)

        func worldPosAlongCanal(_ offset: CGFloat, perp: CGFloat = 0) -> CGPoint {
            CGPoint(
                x: origin.x + offset * cosA - perp * sinA,
                y: origin.y + offset * sinA + perp * cosA
            )
        }

        for bridge in sortedBridges {
            let bCenter = CGFloat(bridge.offsetAlongCanal)
            let bHalfW = CGFloat(bridge.width) * 0.5
            let bLeft = bCenter - bHalfW
            let bRight = bCenter + bHalfW

            if bLeft > cursor + 8 {
                let segLen = bLeft - cursor
                let segMid = cursor + segLen * 0.5
                addAngledWaterBlocker(
                    at: worldPosAlongCanal(segMid),
                    angleRad: angleRad,
                    length: segLen,
                    width: width,
                    into: physicsLayer
                )
            }

            // Build reinforced concrete bridge spanning perpendicular to the canal!
            addAngledConcreteBridge(
                at: worldPosAlongCanal(bCenter),
                canalAngleRad: angleRad,
                bridgeWidth: CGFloat(bridge.width),
                spanLength: width + 52,
                into: groundLayer,
                physicsLayer: physicsLayer
            )
            cursor = bRight
        }

        if endOffset > cursor + 8 {
            let segLen = endOffset - cursor
            let segMid = cursor + segLen * 0.5
            addAngledWaterBlocker(
                at: worldPosAlongCanal(segMid),
                angleRad: angleRad,
                length: segLen,
                width: width,
                into: physicsLayer
            )
        }
    }

    private static func addAngledWaterBlocker(at center: CGPoint, angleRad: CGFloat, length: CGFloat, width: CGFloat, into layer: SKNode) {
        let blocker = SKNode()
        blocker.position = center
        blocker.zRotation = angleRad
        let body = SKPhysicsBody(rectangleOf: CGSize(width: length, height: width))
        body.isDynamic = false
        body.friction = 0
        body.restitution = 0
        body.categoryBitMask = PhysicsCategory.water
        body.collisionBitMask = PhysicsCategory.player | PhysicsCategory.enemy | PhysicsCategory.boss
        body.contactTestBitMask = PhysicsCategory.none
        blocker.physicsBody = body
        layer.addChild(blocker)
    }

    private static func addAngledConcreteBridge(
        at center: CGPoint,
        canalAngleRad: CGFloat,
        bridgeWidth: CGFloat,
        spanLength: CGFloat,
        into groundLayer: SKNode,
        physicsLayer: SKNode
    ) {
        // Notice: in canalContainer's local frame (rotated by +30°), the bridge deck runs along local Y (which is +120°/-60°? Wait!)
        // Avenue B runs at -30° (i.e. 150°), which is 60° from +30° (isometric skew!), NOT 90°!
        // Let's shear/draw the bridge parallelogram so its road edges align EXACTLY with Avenue B (-30° / 150°)
        // while its ends align EXACTLY with the +30° canal banks!
        let bridgeNode = SKNode()
        bridgeNode.position = center
        bridgeNode.zPosition = 36

        // Unit vectors for the two TRUE isometric axes:
        // eA = (+cos 30°, +sin 30°) along canal banks
        // eB = (-cos 30°, +sin 30°) along Avenue B crossing the canal!
        let eAx: CGFloat = 0.8660254
        let eAy: CGFloat = 0.5
        let eBx: CGFloat = -0.8660254
        let eBy: CGFloat = 0.5

        // Half extents along eA (bridge width) and eB (span across canal):
        // Distance perpendicular to canal for unit step along eB is sin(120°) = 0.8660!
        let halfW = bridgeWidth * 0.5
        let halfL = (spanLength / 0.8660254) * 0.5

        func isoQuad(hw: CGFloat, hl: CGFloat, offsetX: CGFloat = 0, offsetY: CGFloat = 0) -> CGPath {
            let p = CGMutablePath()
            let c1 = CGPoint(x: -hw * eAx - hl * eBx + offsetX, y: -hw * eAy - hl * eBy + offsetY)
            let c2 = CGPoint(x:  hw * eAx - hl * eBx + offsetX, y:  hw * eAy - hl * eBy + offsetY)
            let c3 = CGPoint(x:  hw * eAx + hl * eBx + offsetX, y:  hw * eAy + hl * eBy + offsetY)
            let c4 = CGPoint(x: -hw * eAx + hl * eBx + offsetX, y: -hw * eAy + hl * eBy + offsetY)
            p.move(to: c1); p.addLine(to: c2); p.addLine(to: c3); p.addLine(to: c4); p.closeSubpath()
            return p
        }

        // Soft cast shadow onto water below bridge
        let shadow = SKShapeNode(path: isoQuad(hw: halfW + 4, hl: halfL - 6, offsetX: 16, offsetY: -12))
        shadow.fillColor = UIColor(white: 0.0, alpha: 0.42)
        shadow.strokeColor = .clear
        bridgeNode.addChild(shadow)

        // Heavy reinforced concrete slab deck
        let deck = SKShapeNode(path: isoQuad(hw: halfW, hl: halfL))
        deck.fillColor = UIColor(red: 0.50, green: 0.48, blue: 0.43, alpha: 1.0)
        deck.strokeColor = UIColor(red: 0.14, green: 0.15, blue: 0.16, alpha: 1.0)
        deck.lineWidth = 3.5
        bridgeNode.addChild(deck)

        // Asphalt driving surface across bridge
        let road = SKShapeNode(path: isoQuad(hw: halfW - 18, hl: halfL - 2))
        road.fillColor = UIColor(red: 0.22, green: 0.23, blue: 0.24, alpha: 1.0)
        road.strokeColor = .clear
        bridgeNode.addChild(road)

        // Concrete expansion joints across the bridge deck
        for t: CGFloat in [-0.55, 0.0, 0.55] {
            let seam = CGMutablePath()
            let ox = t * halfL * eBx
            let oy = t * halfL * eBy
            seam.move(to: CGPoint(x: ox - (halfW - 18) * eAx, y: oy - (halfW - 18) * eAy))
            seam.addLine(to: CGPoint(x: ox + (halfW - 18) * eAx, y: oy + (halfW - 18) * eAy))
            let seamNode = SKShapeNode(path: seam)
            seamNode.strokeColor = UIColor(white: 0.10, alpha: 0.55)
            seamNode.lineWidth = 2.5
            bridgeNode.addChild(seamNode)
        }

        // Raised 2.5D concrete bridge parapets along both sides (strictly aligned with Avenue B -30°!)
        for side: CGFloat in [-1, 1] {
            let railOffset = side * (halfW - 9)
            let rx = railOffset * eAx
            let ry = railOffset * eAy
            let rail = SKShapeNode(path: isoQuad(hw: 9, hl: halfL + 4, offsetX: rx, offsetY: ry + 4))
            rail.fillColor = side < 0
                ? UIColor(red: 0.66, green: 0.64, blue: 0.58, alpha: 1.0) // Sun-lit parapet
                : UIColor(red: 0.48, green: 0.46, blue: 0.42, alpha: 1.0) // Shaded parapet
            rail.strokeColor = UIColor(red: 0.14, green: 0.15, blue: 0.16, alpha: 1.0)
            rail.lineWidth = 2.5
            bridgeNode.addChild(rail)

            // Hazard orange bollards at bridge entry corners
            for endSign: CGFloat in [-1, 1] {
                let bx = rx + endSign * (halfL - 10) * eBx
                let by = ry + endSign * (halfL - 10) * eBy + 5
                let bollard = SKShapeNode(circleOfRadius: 6)
                bollard.position = CGPoint(x: bx, y: by)
                bollard.fillColor = UIColor(red: 0.92, green: 0.34, blue: 0.02, alpha: 1.0)
                bollard.strokeColor = UIColor(red: 0.14, green: 0.15, blue: 0.16, alpha: 1.0)
                bollard.lineWidth = 2
                bridgeNode.addChild(bollard)
            }

            // Thin physics guardrail aligned with Avenue B (-30° / 150°)
            let railCollider = SKNode()
            railCollider.position = CGPoint(x: center.x + rx, y: center.y + ry)
            railCollider.zRotation = atan2(eBy, eBx)
            let body = SKPhysicsBody(rectangleOf: CGSize(width: halfL * 2 - 14, height: 12))
            body.isDynamic = false
            body.friction = 0
            body.categoryBitMask = PhysicsCategory.water
            body.collisionBitMask = PhysicsCategory.player | PhysicsCategory.enemy | PhysicsCategory.boss
            body.contactTestBitMask = PhysicsCategory.none
            railCollider.physicsBody = body
            physicsLayer.addChild(railCollider)
        }

        groundLayer.addChild(bridgeNode)
    }
}

// MARK: - Destructible 2.5D Isometric Structures (1.6x Enlarged Red Brick Ruins & Sandbags)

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
        let size = (kind == .brickRuin) ? CGSize(width: 210, height: 210) : CGSize(width: 142, height: 142)
        let texture = AssetManager.shared.tileTexture(named: texName, fallbackSize: size)
        super.init(texture: texture, color: .clear, size: size)

        self.position = position
        self.zPosition = IsoAngleMath.dynamicZ(forY: position.y)
        self.name = (kind == .brickRuin) ? "brick_ruin" : "sandbag"

        // Smooth circular ground-footprint collider so tanks glide cleanly around architectural ruins & sandbags
        let hitRadius: CGFloat = (kind == .brickRuin) ? 58 : 38
        let body = SKPhysicsBody(circleOfRadius: hitRadius, center: CGPoint(x: 0, y: -24))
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
                texture = AssetManager.shared.tileTexture(named: "prop_brick_ruin_damaged", fallbackSize: CGSize(width: 210, height: 210))
            } else if hitPoints == 1 {
                texture = AssetManager.shared.tileTexture(named: "prop_brick_ruin_critical", fallbackSize: CGSize(width: 210, height: 210))
            }
        } else {
            alpha = max(0.74, CGFloat(hitPoints) / CGFloat(maxHitPoints))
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
            texture = AssetManager.shared.tileTexture(named: "prop_rubble", fallbackSize: CGSize(width: 164, height: 164))
            size = CGSize(width: 164, height: 164)
            zPosition = 50
            alpha = 0.94
        } else {
            removeFromParent()
        }
    }
}

// MARK: - Indestructible Steel Anti-Tank Hedgehog

final class SteelHedgehogNode: SKSpriteNode {
    init(position: CGPoint) {
        let size = CGSize(width: 108, height: 108)
        let texture = AssetManager.shared.tileTexture(named: "prop_hedgehog", fallbackSize: size)
        super.init(texture: texture, color: .clear, size: size)

        self.position = position
        self.zPosition = IsoAngleMath.dynamicZ(forY: position.y)
        self.name = "steel_hedgehog"

        let body = SKPhysicsBody(circleOfRadius: 30, center: CGPoint(x: 0, y: -12))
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
        let size = CGSize(width: 144, height: 144)
        let texture = AssetManager.shared.tileTexture(named: "prop_bush", fallbackSize: size)
        super.init(texture: texture, color: .clear, size: size)

        self.position = position
        self.zPosition = IsoAngleMath.dynamicZ(forY: position.y, bias: 34)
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

// MARK: - Hardened Allied Command HQ Fortress Bunker (250 HP, Rotating Radar, Invincibility Lock)

final class CommandHQNode: SKSpriteNode {
    private(set) var health: Int
    let maxHealth: Int
    private(set) var isDestroyed: Bool = false
    var isInvincible: Bool = false

    private let radarSpinner = SKNode()
    private let barWidth: CGFloat = 94
    private var healthBarBG: SKShapeNode?
    private var healthBarFill: SKShapeNode?

    init(position: CGPoint, maxHealth: Int = 250) {
        self.health = maxHealth
        self.maxHealth = max(1, maxHealth)
        let size = CGSize(width: 216, height: 216)
        let texture = AssetManager.shared.tileTexture(named: "prop_hq_bunker", fallbackSize: size)
        super.init(texture: texture, color: .clear, size: size)

        self.position = position
        self.zPosition = IsoAngleMath.dynamicZ(forY: position.y)
        self.name = "hq_bunker"

        // Animated rooftop tactical radar scanner bar aligned onto the radar tower mast
        radarSpinner.position = CGPoint(x: -36, y: 48)
        radarSpinner.zPosition = 6
        let dish = SKShapeNode(rectOf: CGSize(width: 32, height: 6.5), cornerRadius: 2.5)
        dish.fillColor = UIColor(red: 1.0, green: 0.78, blue: 0.22, alpha: 0.96)
        dish.strokeColor = UIColor(red: 0.12, green: 0.14, blue: 0.16, alpha: 1.0)
        dish.lineWidth = 1.5
        radarSpinner.addChild(dish)

        let pingRing = SKShapeNode(circleOfRadius: 8)
        pingRing.strokeColor = UIColor(red: 0.30, green: 0.96, blue: 0.50, alpha: 0.78)
        pingRing.fillColor = .clear
        pingRing.lineWidth = 1.6
        radarSpinner.addChild(pingRing)
        pingRing.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.group([SKAction.scale(to: 3.1, duration: 1.4), SKAction.fadeOut(withDuration: 1.4)]),
            SKAction.group([SKAction.scale(to: 0.6, duration: 0), SKAction.fadeAlpha(to: 0.80, duration: 0)])
        ])))
        radarSpinner.run(SKAction.repeatForever(SKAction.rotate(byAngle: .pi * 2, duration: 2.4)))
        addChild(radarSpinner)

        // Overhead armored HQ Integrity bar (appears when damaged)
        let bg = SKShapeNode(rectOf: CGSize(width: barWidth, height: 8), cornerRadius: 3)
        bg.fillColor = UIColor(white: 0.06, alpha: 0.88)
        bg.strokeColor = UIColor(red: 0.92, green: 0.76, blue: 0.26, alpha: 0.85)
        bg.lineWidth = 1.2
        bg.position = CGPoint(x: 0, y: size.height * 0.44)
        bg.zPosition = 20
        bg.isHidden = true
        addChild(bg)
        self.healthBarBG = bg

        let fill = SKShapeNode(rectOf: CGSize(width: barWidth - 3, height: 5.0), cornerRadius: 2)
        fill.fillColor = UIColor(red: 0.24, green: 0.84, blue: 0.42, alpha: 1.0)
        fill.strokeColor = .clear
        bg.addChild(fill)
        self.healthBarFill = fill

        let body = SKPhysicsBody(circleOfRadius: 62, center: CGPoint(x: 0, y: -20))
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

    /// Applies enemy shell damage; returns true ONLY when HQ integrity reaches 0.
    @discardableResult
    func takeDamage(_ amount: Int) -> Bool {
        guard !isDestroyed, !isInvincible else { return false }
        health = max(0, health - amount)

        if let bg = healthBarBG, let fill = healthBarFill {
            bg.isHidden = false
            let ratio = max(0, CGFloat(health) / CGFloat(maxHealth))
            fill.xScale = max(0.01, ratio)
            fill.position.x = -(barWidth - 3) * (1.0 - ratio) * 0.5
            if ratio < 0.35 {
                fill.fillColor = UIColor(red: 0.94, green: 0.24, blue: 0.14, alpha: 1.0)
            } else if ratio < 0.65 {
                fill.fillColor = UIColor(red: 0.96, green: 0.64, blue: 0.12, alpha: 1.0)
            }
        }

        run(SKAction.sequence([
            SKAction.colorize(with: UIColor(red: 1.0, green: 0.42, blue: 0.12, alpha: 1.0), colorBlendFactor: 0.58, duration: 0.04),
            SKAction.colorize(withColorBlendFactor: 0.0, duration: 0.09)
        ]), withKey: "hqHit")

        if health <= 0 {
            markDestroyed()
            return true
        }
        return false
    }

    func markDestroyed() {
        guard !isDestroyed else { return }
        isDestroyed = true
        health = 0
        healthBarBG?.isHidden = true
        radarSpinner.removeAllActions()
        radarSpinner.isHidden = true
        texture = AssetManager.shared.tileTexture(named: "prop_hq_destroyed", fallbackSize: size)
        physicsBody?.categoryBitMask = PhysicsCategory.none
    }
}
