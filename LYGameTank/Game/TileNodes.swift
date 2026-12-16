import SpriteKit
import UIKit

// MARK: - Unified 45° Isometric (±30° Screen Axis) Static-Baked Battlefield Environment Builder

enum IsometricEnvironmentBuilder {

    /// Cached lightweight sprite texture for animated water shimmer streaks (replaces 60+ SKShapeNodes).
    private static let waterGlintTexture: SKTexture = {
        let size = CGSize(width: 84, height: 8)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: 2.0)
            UIColor(red: 0.50, green: 0.80, blue: 0.92, alpha: 0.55).setFill()
            cg.addPath(path.cgPath)
            cg.fillPath()
        }
        let tex = SKTexture(image: image)
        tex.filteringMode = .linear
        return tex
    }()

    /// Cached weathered cracked-asphalt road grain texture color-matched to concept `tile_crosswalk_iso` mouths RGB (99, 100, 96).
    private static let weatheredAsphaltTexture: SKTexture = {
        let size = CGSize(width: 256, height: 128)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            // Exact weathered charcoal-gray asphalt matching concept tile_crosswalk_iso RGB (99, 100, 96)
            UIColor(red: 0.388, green: 0.391, blue: 0.377, alpha: 1.0).setFill()
            cg.fill(CGRect(origin: .zero, size: size))

            // Subtle longitudinal dark tire-wear tracks matching crosswalk ruts
            UIColor(red: 0.285, green: 0.292, blue: 0.280, alpha: 0.36).setFill()
            cg.fill(CGRect(x: 0, y: 22, width: 256, height: 26))
            cg.fill(CGRect(x: 0, y: 80, width: 256, height: 26))

            // Fine mineral aggregate grit & dusty weathered patches
            var seed: UInt64 = 0x5A3B_91C7
            func nextRand() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat((seed >> 33) & 0xFFFF) / 65535.0
            }
            for _ in 0..<280 {
                let x = nextRand() * 256
                let y = nextRand() * 128
                let w = 1.5 + nextRand() * 3.5
                let light = nextRand() > 0.5
                if light {
                    UIColor(red: 0.54, green: 0.53, blue: 0.50, alpha: 0.22).setFill()
                } else {
                    UIColor(red: 0.20, green: 0.21, blue: 0.20, alpha: 0.24).setFill()
                }
                cg.fill(CGRect(x: x, y: y, width: w, height: w))
            }

            // Hairline weathered tarmac fractures
            cg.setStrokeColor(UIColor(red: 0.16, green: 0.17, blue: 0.16, alpha: 0.42).cgColor)
            cg.setLineWidth(1.2)
            for _ in 0..<9 {
                var cx = nextRand() * 220 + 16
                var cy = nextRand() * 100 + 14
                cg.move(to: CGPoint(x: cx, y: cy))
                for _ in 0..<4 {
                    cx += (nextRand() - 0.35) * 26
                    cy += (nextRand() - 0.50) * 18
                    cg.addLine(to: CGPoint(x: cx, y: cy))
                }
                cg.strokePath()
            }
        }
        let tex = SKTexture(image: image)
        tex.filteringMode = .linear
        return tex
    }()

    /// Cached weathered winter frosted-concrete road texture matching `tile_snow_rail_cross` concrete slabs.
    private static let frostedConcreteTexture: SKTexture = {
        let size = CGSize(width: 256, height: 128)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            // Pale frosty winter industrial concrete matching tile_snow_rail_cross slab tone
            UIColor(red: 0.67, green: 0.69, blue: 0.70, alpha: 1.0).setFill()
            cg.fill(CGRect(origin: .zero, size: size))

            // Dark slushy armored tire-track lanes
            UIColor(red: 0.48, green: 0.50, blue: 0.52, alpha: 0.34).setFill()
            cg.fill(CGRect(x: 0, y: 22, width: 256, height: 24))
            cg.fill(CGRect(x: 0, y: 82, width: 256, height: 24))

            // Concrete slab expansion joints
            cg.setStrokeColor(UIColor(red: 0.34, green: 0.36, blue: 0.38, alpha: 0.55).cgColor)
            cg.setLineWidth(2.0)
            for sx: CGFloat in [64, 128, 192] {
                cg.move(to: CGPoint(x: sx, y: 0))
                cg.addLine(to: CGPoint(x: sx, y: 128))
            }
            cg.move(to: CGPoint(x: 0, y: 64))
            cg.addLine(to: CGPoint(x: 256, y: 64))
            cg.strokePath()

            // Snow drifts & frost grit along slab edges
            var seed: UInt64 = 0x7F4A_22D1
            func nextRand() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat((seed >> 33) & 0xFFFF) / 65535.0
            }
            for _ in 0..<240 {
                let x = nextRand() * 256
                let y = nextRand() * 128
                let w = 2.0 + nextRand() * 6.0
                if nextRand() > 0.38 {
                    UIColor(red: 0.88, green: 0.92, blue: 0.96, alpha: 0.34).setFill()
                } else {
                    UIColor(red: 0.36, green: 0.38, blue: 0.40, alpha: 0.22).setFill()
                }
                cg.fill(CGRect(x: x, y: y, width: w, height: w * 0.7))
            }
        }
        let tex = SKTexture(image: image)
        tex.filteringMode = .linear
        return tex
    }()

    /// Cached 45° industrial freight railway texture (frosty ballast + timber sleepers + twin steel rails).
    private static let freightRailTrackTexture: SKTexture = {
        let size = CGSize(width: 256, height: 118)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext

            // Frosted gravel ballast bed
            UIColor(red: 0.56, green: 0.57, blue: 0.56, alpha: 0.92).setFill()
            cg.fill(CGRect(x: 0, y: 12, width: 256, height: 94))

            // Snow-dusted ballast edges
            UIColor(red: 0.82, green: 0.87, blue: 0.92, alpha: 0.65).setFill()
            cg.fill(CGRect(x: 0, y: 6, width: 256, height: 10))
            cg.fill(CGRect(x: 0, y: 102, width: 256, height: 10))

            // Weathered wooden crossties (sleepers)
            var sx: CGFloat = 6
            while sx < 256 {
                UIColor(red: 0.26, green: 0.22, blue: 0.19, alpha: 0.95).setFill()
                cg.fill(CGRect(x: sx, y: 20, width: 11, height: 78))
                UIColor(red: 0.40, green: 0.35, blue: 0.30, alpha: 0.65).setFill()
                cg.fill(CGRect(x: sx + 2, y: 22, width: 4, height: 74))
                sx += 24
            }

            // Twin industrial steel rails with specular ice sheen
            for railY: CGFloat in [34, 78] {
                UIColor(red: 0.16, green: 0.15, blue: 0.15, alpha: 0.95).setFill()
                cg.fill(CGRect(x: 0, y: railY - 2, width: 256, height: 9))
                UIColor(red: 0.54, green: 0.44, blue: 0.36, alpha: 0.95).setFill()
                cg.fill(CGRect(x: 0, y: railY, width: 256, height: 5))
                UIColor(red: 0.84, green: 0.88, blue: 0.92, alpha: 0.82).setFill()
                cg.fill(CGRect(x: 0, y: railY + 1, width: 256, height: 2))
            }
        }
        let tex = SKTexture(image: image)
        tex.filteringMode = .linear
        return tex
    }()

    /// Builds all static battlefield layers into a temporary offscreen container and bakes them via
    /// `SKView.texture(from:crop:)` into a single `SKSpriteNode` (reducing ~490 nodes to 1), while
    /// keeping only lightweight batched water glints and returning static decorative props for culling.
    @discardableResult
    static func buildGroundAndRoads(
        stage: StageMapData,
        view: SKView?,
        groundLayer: SKNode,
        physicsLayer: SKNode,
        actorLayer: SKNode
    ) -> [SKNode] {
        let worldW = CGFloat(stage.worldWidth)
        let worldH = CGFloat(stage.worldHeight)
        let bakePad: CGFloat = 360.0
        let bakeRect = CGRect(x: -bakePad, y: -bakePad, width: worldW + bakePad * 2.0, height: worldH + bakePad * 2.0)

        let bakeContainer = SKNode()
        let isFrost = stage.isFrostRefinery

        // 1. Tiled seamless photorealistic ground covering full baked canvas (dirt for 1-1, snowfield for 1-2)
        let groundAsset = stage.groundTileAsset ?? (isFrost ? "tile_snow_ground" : "tile_ground")
        let groundTex = AssetManager.shared.tileTexture(named: groundAsset, fallbackSize: CGSize(width: 256, height: 256))
        let tileSpan: CGFloat = 256
        let minX = Int(floor(bakeRect.minX / tileSpan) * tileSpan)
        let maxX = Int(ceil(bakeRect.maxX / tileSpan) * tileSpan)
        let minY = Int(floor(bakeRect.minY / tileSpan) * tileSpan)
        let maxY = Int(ceil(bakeRect.maxY / tileSpan) * tileSpan)

        var y = minY
        while y < maxY {
            var x = minX
            while x < maxX {
                let patch = SKSpriteNode(texture: groundTex, size: CGSize(width: tileSpan + 2, height: tileSpan + 2))
                patch.position = CGPoint(x: CGFloat(x) + tileSpan * 0.5, y: CGFloat(y) + tileSpan * 0.5)
                patch.zPosition = 0
                bakeContainer.addChild(patch)
                x += Int(tileSpan)
            }
            y += Int(tileSpan)
        }

        // 2. Subtle battlefield tactical perimeter boundary line
        let borderRect = SKShapeNode(rect: CGRect(x: 0, y: 0, width: worldW, height: worldH))
        borderRect.strokeColor = isFrost
            ? UIColor(red: 0.24, green: 0.72, blue: 0.96, alpha: 0.40)
            : UIColor(red: 0.90, green: 0.32, blue: 0.0, alpha: 0.32)
        borderRect.lineWidth = 5
        borderRect.fillColor = .clear
        borderRect.zPosition = 8
        bakeContainer.addChild(borderRect)

        // Compute dash-exclusion zones (crossroads, rail crossings, T-junctions & bridges)
        let plazaCenter = stage.roads.intersectionCenter.cgPoint
        var dashExclusions: [(CGPoint, CGFloat)] = [(plazaCenter, 265.0)]
        for rc in stage.railCrossings ?? [] {
            dashExclusions.append((rc.cgPoint, 185.0))
        }

        if let canal = stage.canal {
            let canalAngleRad = CGFloat(canal.angleDeg) * .pi / 180.0
            let canalCos = cos(canalAngleRad)
            let canalSin = sin(canalAngleRad)
            for bridge in canal.bridges {
                let off = CGFloat(bridge.offsetAlongCanal)
                let bPos = CGPoint(
                    x: CGFloat(canal.originX) + off * canalCos,
                    y: CGFloat(canal.originY) + off * canalSin
                )
                dashExclusions.append((bPos, max(CGFloat(canal.width) * 0.95, CGFloat(bridge.width) * 0.72)))
            }
        }

        // Detect T-junctions where a secondary road terminates on the primary avenue
        var tJunctions: [(center: CGPoint, mainWidth: CGFloat, branchWidth: CGFloat)] = []
        if let mainRoad = stage.roads.segments.first, stage.roads.segments.count >= 3 {
            let mainA = CGPoint(x: mainRoad.startX, y: mainRoad.startY)
            let mainB = CGPoint(x: mainRoad.endX, y: mainRoad.endY)
            for seg in stage.roads.segments.dropFirst(2) {
                let endPt = CGPoint(x: seg.endX, y: seg.endY)
                if pointDistanceToSegment(endPt, a: mainA, b: mainB) < 12.0 {
                    tJunctions.append((endPt, CGFloat(mainRoad.width), CGFloat(seg.width)))
                    dashExclusions.append((endPt, CGFloat(mainRoad.width) * 0.95))
                }
            }
        }

        if isFrost {
            // 3A. Stage 1-2 Frosted Concrete Haul Roads + Industrial Freight Railways
            for seg in stage.roads.segments {
                addFrostedConcreteRoadSegment(
                    from: CGPoint(x: seg.startX, y: seg.startY),
                    to: CGPoint(x: seg.endX, y: seg.endY),
                    width: CGFloat(seg.width),
                    into: bakeContainer
                )
            }
            for rail in stage.railways ?? [] {
                addFreightRailwaySegment(
                    from: CGPoint(x: rail.startX, y: rail.startY),
                    to: CGPoint(x: rail.endX, y: rail.endY),
                    width: CGFloat(rail.width),
                    into: bakeContainer
                )
            }
            // Stamp photorealistic 45° frosted rail crossing tiles (`tile_snow_rail_cross`) at all rail/road junctions
            let crossAsset = stage.crosswalkTileAsset ?? "tile_snow_rail_cross"
            let crossTex = AssetManager.shared.stage2Texture(named: crossAsset, fallbackSize: CGSize(width: 430, height: 248))
            for rc in stage.railCrossings ?? [stage.roads.intersectionCenter] {
                let crossing = SKSpriteNode(texture: crossTex, size: CGSize(width: 480, height: 278))
                crossing.position = rc.cgPoint
                crossing.zPosition = 26
                bakeContainer.addChild(crossing)
            }
        } else {
            // 3B. Stage 1-1 Two-lane weathered cracked-asphalt urban roads aligned strictly to ±30° isometric axes
            for seg in stage.roads.segments {
                addAsphaltRoadSegment(
                    from: CGPoint(x: seg.startX, y: seg.startY),
                    to: CGPoint(x: seg.endX, y: seg.endY),
                    width: CGFloat(seg.width),
                    exclusions: dashExclusions,
                    into: bakeContainer
                )
            }

            // 4. Photorealistic 45° Concept Crosswalk Intersection Tile (`tile_crosswalk_iso`) + T-junction caps
            addCleanCrossroadsIntersection(
                center: plazaCenter,
                laneWidth: CGFloat(stage.roads.laneWidth),
                into: bakeContainer
            )
            let crosswalkAsset = stage.crosswalkTileAsset ?? "tile_crosswalk_iso"
            let crosswalkTile = SKSpriteNode(
                texture: AssetManager.shared.tileTexture(named: crosswalkAsset, fallbackSize: CGSize(width: 430, height: 248)),
                size: CGSize(width: 650, height: 375)
            )
            crosswalkTile.position = plazaCenter
            crosswalkTile.zPosition = 24
            bakeContainer.addChild(crosswalkTile)

            for tj in tJunctions {
                addCleanRoadTJunction(
                    center: tj.center,
                    mainWidth: tj.mainWidth,
                    branchWidth: tj.branchWidth,
                    into: bakeContainer
                )
            }
        }

        // 5. Optional 45°-Isometric (+30° axis) Water Canal base + Flush 60°-Projected Concrete Bridges
        if let canal = stage.canal {
            buildAngledCanalAndBridges(
                canal: canal,
                worldWidth: worldW,
                worldHeight: worldH,
                staticBakeLayer: bakeContainer,
                liveWaterLayer: groundLayer,
                physicsLayer: physicsLayer
            )
        }

        // 6. Scorched static blast craters baked directly into the terrain texture
        let craterTex = AssetManager.shared.tileTexture(named: "prop_crater", fallbackSize: CGSize(width: 128, height: 128))
        for crater in stage.craters {
            let sz = 128.0 * CGFloat(crater.scale)
            let node = SKSpriteNode(texture: craterTex, size: CGSize(width: sz, height: sz))
            node.position = CGPoint(x: crater.x, y: crater.y)
            node.zPosition = 46
            bakeContainer.addChild(node)
        }

        // 7. One-shot offscreen bake of the entire static background into ONE single SKTexture sprite
        if let skView = view, let bakedTexture = bakeStaticLayer(bakeContainer, cropRect: bakeRect, in: skView) {
            let bakedSprite = SKSpriteNode(texture: bakedTexture, size: bakeRect.size)
            bakedSprite.position = CGPoint(x: bakeRect.midX, y: bakeRect.midY)
            bakedSprite.zPosition = 0
            bakedSprite.name = "baked_static_battlefield"
            groundLayer.addChild(bakedSprite)
            bakeContainer.removeAllChildren()
        } else {
            bakeContainer.zPosition = 0
            groundLayer.addChild(bakeContainer)
        }

        // 8. Static weathered oil drums/supply clusters scaled 1.25x (96x96) for fuller battlefield presence
        var staticDecorNodes: [SKNode] = []
        if let barrels = stage.barrels {
            let barrelTex = AssetManager.shared.tileTexture(named: "prop_barrel", fallbackSize: CGSize(width: 96, height: 96))
            for pt in barrels {
                let barrel = SKSpriteNode(texture: barrelTex, size: CGSize(width: 96, height: 96))
                barrel.position = pt.cgPoint
                barrel.zPosition = IsoAngleMath.dynamicZ(forY: pt.cgPoint.y, bias: -8)
                barrel.name = "static_barrel"
                actorLayer.addChild(barrel)
                staticDecorNodes.append(barrel)
            }
        }
        return staticDecorNodes
    }

    private static func addFrostedConcreteRoadSegment(from a: CGPoint, to b: CGPoint, width: CGFloat, into layer: SKNode) {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let length = hypot(dx, dy)
        let angle = atan2(dy, dx)
        let mid = CGPoint(x: (a.x + b.x) * 0.5, y: (a.y + b.y) * 0.5)

        let container = SKNode()
        container.position = mid
        container.zRotation = angle
        container.zPosition = 14

        // Frosted snow-bank concrete curb shoulders
        let curb = SKShapeNode(rectOf: CGSize(width: length, height: width + 18))
        curb.fillColor = UIColor(red: 0.78, green: 0.83, blue: 0.88, alpha: 0.88)
        curb.strokeColor = UIColor(red: 0.34, green: 0.38, blue: 0.42, alpha: 0.78)
        curb.lineWidth = 2.0
        curb.zPosition = 0.1
        container.addChild(curb)

        // Tiled frosted cracked-concrete haul slabs
        let segStep: CGFloat = 256.0
        var tx = -length * 0.5
        while tx < length * 0.5 {
            let chunkW = min(segStep + 2.0, length * 0.5 - tx)
            let patch = SKSpriteNode(texture: frostedConcreteTexture, size: CGSize(width: chunkW, height: width))
            patch.position = CGPoint(x: tx + chunkW * 0.5, y: 0)
            patch.zPosition = 0.2
            container.addChild(patch)
            tx += segStep
        }

        // Industrial yellow/black hazard shoulder stripes
        for side: CGFloat in [-1, 1] {
            let edge = SKShapeNode(rectOf: CGSize(width: length, height: 3.0))
            edge.position = CGPoint(x: 0, y: side * (width * 0.44))
            edge.fillColor = UIColor(red: 0.82, green: 0.68, blue: 0.22, alpha: 0.42)
            edge.strokeColor = .clear
            edge.zPosition = 0.35
            container.addChild(edge)
        }

        layer.addChild(container)
    }

    private static func addFreightRailwaySegment(from a: CGPoint, to b: CGPoint, width: CGFloat, into layer: SKNode) {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let length = hypot(dx, dy)
        let angle = atan2(dy, dx)
        let mid = CGPoint(x: (a.x + b.x) * 0.5, y: (a.y + b.y) * 0.5)

        let container = SKNode()
        container.position = mid
        container.zRotation = angle
        container.zPosition = 22

        let segStep: CGFloat = 256.0
        var tx = -length * 0.5
        while tx < length * 0.5 {
            let chunkW = min(segStep + 2.0, length * 0.5 - tx)
            let patch = SKSpriteNode(texture: freightRailTrackTexture, size: CGSize(width: chunkW, height: width))
            patch.position = CGPoint(x: tx + chunkW * 0.5, y: 0)
            patch.zPosition = 0.1
            container.addChild(patch)
            tx += segStep
        }

        layer.addChild(container)
    }

    /// Renders `container` into a single GPU-friendly `SKTexture` capped at 3840px wide so both
    /// iPhone 16 (@3x) and iPad (@2x) stay crisp while consuming minimal VRAM and 1 single draw call.
    private static func bakeStaticLayer(_ container: SKNode, cropRect: CGRect, in view: SKView) -> SKTexture? {
        let detectedScale = view.window?.screen.scale ?? view.traitCollection.displayScale
        let screenScale = detectedScale > 0 ? detectedScale : 2.0
        let maxPixelDimension: CGFloat = 3840.0
        let rawMaxPx = max(cropRect.width, cropRect.height) * screenScale
        let bakeScale = min(1.0, maxPixelDimension / max(1.0, rawMaxPx))

        let scaledRoot = SKNode()
        container.setScale(bakeScale)
        scaledRoot.addChild(container)

        let scaledCrop = CGRect(
            x: cropRect.origin.x * bakeScale,
            y: cropRect.origin.y * bakeScale,
            width: cropRect.size.width * bakeScale,
            height: cropRect.size.height * bakeScale
        )
        let baked = view.texture(from: scaledRoot, crop: scaledCrop)
        baked?.filteringMode = .linear
        return baked
    }

    private static func pointDistanceToSegment(_ pt: CGPoint, a: CGPoint, b: CGPoint) -> CGFloat {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let l2 = max(1.0, dx * dx + dy * dy)
        let t = max(0.0, min(1.0, ((pt.x - a.x) * dx + (pt.y - a.y) * dy) / l2))
        return hypot(pt.x - (a.x + t * dx), pt.y - (a.y + t * dy))
    }

    private static func addCleanCrossroadsIntersection(center: CGPoint, laneWidth: CGFloat, into layer: SKNode) {
        let eAx: CGFloat = 0.8660254
        let eAy: CGFloat = 0.5
        let eBx: CGFloat = -0.8660254
        let eBy: CGFloat = 0.5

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

        let curbPatch = SKShapeNode(path: makeDiamond(h: curbHalf))
        curbPatch.fillColor = UIColor(red: 0.54, green: 0.51, blue: 0.47, alpha: 1.0)
        curbPatch.strokeColor = UIColor(red: 0.22, green: 0.21, blue: 0.20, alpha: 0.9)
        curbPatch.lineWidth = 2.0
        curbPatch.zPosition = 16
        layer.addChild(curbPatch)

        let asphaltBox = SKShapeNode(path: makeDiamond(h: halfAxis + 1.5))
        asphaltBox.fillColor = UIColor(red: 0.388, green: 0.391, blue: 0.377, alpha: 1.0)
        asphaltBox.strokeColor = .clear
        asphaltBox.zPosition = 20
        layer.addChild(asphaltBox)
    }

    /// Seamlessly blends a -30° branch road terminating into the +30° main avenue, eliminating
    /// protruding diagonal curb stubs and keeping the outer lower-right curb unbroken.
    private static func addCleanRoadTJunction(center: CGPoint, mainWidth: CGFloat, branchWidth: CGFloat, into layer: SKNode) {
        let eAx: CGFloat = 0.8660254
        let eAy: CGFloat = 0.5
        let eBx: CGFloat = -0.8660254
        let eBy: CGFloat = 0.5

        let halfAlongA = (branchWidth * 0.5) / 0.8660254 + 6.0
        let halfAlongB = (mainWidth * 0.5) / 0.8660254 + 2.0

        let asphaltPath = CGMutablePath()
        asphaltPath.move(to: CGPoint(x: center.x - halfAlongA * eAx - halfAlongB * eBx, y: center.y - halfAlongA * eAy - halfAlongB * eBy))
        asphaltPath.addLine(to: CGPoint(x: center.x + halfAlongA * eAx - halfAlongB * eBx, y: center.y + halfAlongA * eAy - halfAlongB * eBy))
        asphaltPath.addLine(to: CGPoint(x: center.x + halfAlongA * eAx + (halfAlongB + 26.0) * eBx, y: center.y + halfAlongA * eAy + (halfAlongB + 26.0) * eBy))
        asphaltPath.addLine(to: CGPoint(x: center.x - halfAlongA * eAx + (halfAlongB + 26.0) * eBx, y: center.y - halfAlongA * eAy + (halfAlongB + 26.0) * eBy))
        asphaltPath.closeSubpath()

        let asphaltCap = SKShapeNode(path: asphaltPath)
        asphaltCap.fillColor = UIColor(red: 0.388, green: 0.391, blue: 0.377, alpha: 1.0)
        asphaltCap.strokeColor = .clear
        asphaltCap.zPosition = 20
        layer.addChild(asphaltCap)

        // Restore unbroken weathered concrete curb along the lower-right side of the main +30° avenue
        let curbOffset = (mainWidth * 0.5 + 5.5) / 0.8660254
        let curbHalfH: CGFloat = 6.5 / 0.8660254
        let curbLen = halfAlongA + 18.0
        let cx = center.x - curbOffset * eBx
        let cy = center.y - curbOffset * eBy
        let curbPath = CGMutablePath()
        curbPath.move(to: CGPoint(x: cx - curbLen * eAx - curbHalfH * eBx, y: cy - curbLen * eAy - curbHalfH * eBy))
        curbPath.addLine(to: CGPoint(x: cx + curbLen * eAx - curbHalfH * eBx, y: cy + curbLen * eAy - curbHalfH * eBy))
        curbPath.addLine(to: CGPoint(x: cx + curbLen * eAx + curbHalfH * eBx, y: cy + curbLen * eAy + curbHalfH * eBy))
        curbPath.addLine(to: CGPoint(x: cx - curbLen * eAx + curbHalfH * eBx, y: cy - curbLen * eAy + curbHalfH * eBy))
        curbPath.closeSubpath()

        let curbStrip = SKShapeNode(path: curbPath)
        curbStrip.fillColor = UIColor(red: 0.54, green: 0.51, blue: 0.47, alpha: 1.0)
        curbStrip.strokeColor = UIColor(red: 0.20, green: 0.19, blue: 0.18, alpha: 0.90)
        curbStrip.lineWidth = 1.8
        curbStrip.zPosition = 21
        layer.addChild(curbStrip)
    }

    private static func addAsphaltRoadSegment(
        from a: CGPoint,
        to b: CGPoint,
        width: CGFloat,
        exclusions: [(CGPoint, CGFloat)],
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

        // Dusty concrete raised sidewalk curb shoulders matching concept crosswalk curbs
        let curbShadow = SKShapeNode(rectOf: CGSize(width: length, height: width + 24))
        curbShadow.position = CGPoint(x: 0, y: -3)
        curbShadow.fillColor = UIColor(white: 0.0, alpha: 0.28)
        curbShadow.strokeColor = .clear
        curbShadow.zPosition = 0.0
        container.addChild(curbShadow)

        let curb = SKShapeNode(rectOf: CGSize(width: length, height: width + 22))
        curb.fillColor = UIColor(red: 0.54, green: 0.51, blue: 0.47, alpha: 1.0)
        curb.strokeColor = UIColor(red: 0.20, green: 0.19, blue: 0.18, alpha: 0.92)
        curb.lineWidth = 2.2
        curb.zPosition = 0.1
        container.addChild(curb)

        // Tiled weathered cracked-asphalt surface matching `tile_crosswalk_iso` tone & grain!
        let segStep: CGFloat = 256.0
        var tx = -length * 0.5
        while tx < length * 0.5 {
            let chunkW = min(segStep + 2.0, length * 0.5 - tx)
            let patch = SKSpriteNode(texture: weatheredAsphaltTexture, size: CGSize(width: chunkW, height: width))
            patch.position = CGPoint(x: tx + chunkW * 0.5, y: 0)
            patch.zPosition = 0.2
            container.addChild(patch)
            tx += segStep
        }

        // Weathered white road shoulder stripes
        for side: CGFloat in [-1, 1] {
            let edge = SKShapeNode(rectOf: CGSize(width: length, height: 3.0))
            edge.position = CGPoint(x: 0, y: side * (width * 0.45))
            edge.fillColor = UIColor(red: 0.88, green: 0.85, blue: 0.78, alpha: 0.44)
            edge.strokeColor = .clear
            edge.zPosition = 0.4
            container.addChild(edge)
        }

        // Double-yellow center road divider lines (baked into one combined CGPath!)
        let cosA = cos(angle)
        let sinA = sin(angle)
        let dashStep: CGFloat = 46
        let dashesPath = CGMutablePath()
        var cursor = -length * 0.48
        while cursor < length * 0.48 {
            let worldX = mid.x + cursor * cosA
            let worldY = mid.y + cursor * sinA
            let excluded = exclusions.contains { hypot(worldX - $0.0.x, worldY - $0.0.y) <= $0.1 }
            if !excluded {
                for dyLine: CGFloat in [-3.5, 3.5] {
                    dashesPath.addRect(CGRect(x: cursor - 19, y: dyLine - 1.5, width: 38, height: 3.0))
                }
            }
            cursor += dashStep
        }
        let dashesNode = SKShapeNode(path: dashesPath)
        dashesNode.fillColor = UIColor(red: 0.90, green: 0.74, blue: 0.24, alpha: 0.76)
        dashesNode.strokeColor = .clear
        dashesNode.zPosition = 0.5
        container.addChild(dashesNode)

        layer.addChild(container)
    }

    /// Builds the static +30° canal embankments & flush 60°-projected concrete bridges into `staticBakeLayer`,
    /// spawns only lightweight batched water glints into `liveWaterLayer`, and adds collision bodies into `physicsLayer`.
    private static func buildAngledCanalAndBridges(
        canal: CanalConfig,
        worldWidth: CGFloat,
        worldHeight: CGFloat,
        staticBakeLayer: SKNode,
        liveWaterLayer: SKNode,
        physicsLayer: SKNode
    ) {
        let origin = CGPoint(x: canal.originX, y: canal.originY)
        let angleRad = CGFloat(canal.angleDeg) * .pi / 180.0
        let length = CGFloat(canal.length)
        let width = CGFloat(canal.width)
        let cosA = cos(angleRad)
        let sinA = sin(angleRad)

        let canalContainer = SKNode()
        canalContainer.position = origin
        canalContainer.zRotation = angleRad
        canalContainer.zPosition = 26

        // Stepped stone-and-concrete canal embankment walls (aligned flush edge-to-edge past map borders)
        let outerBank = SKShapeNode(rectOf: CGSize(width: length, height: width + 34))
        outerBank.fillColor = UIColor(red: 0.44, green: 0.42, blue: 0.38, alpha: 1.0)
        outerBank.strokeColor = UIColor(red: 0.14, green: 0.15, blue: 0.16, alpha: 1.0)
        outerBank.lineWidth = 3.5
        outerBank.zPosition = 0.0
        canalContainer.addChild(outerBank)

        // Subtle stone masonry seam lines along embankment coping stones
        let masonryPath = CGMutablePath()
        var mx = -length * 0.48
        while mx < length * 0.48 {
            masonryPath.move(to: CGPoint(x: mx, y: width * 0.5 + 6))
            masonryPath.addLine(to: CGPoint(x: mx, y: width * 0.5 + 17))
            masonryPath.move(to: CGPoint(x: mx, y: -(width * 0.5 + 6)))
            masonryPath.addLine(to: CGPoint(x: mx, y: -(width * 0.5 + 17)))
            mx += 56
        }
        let masonry = SKShapeNode(path: masonryPath)
        masonry.strokeColor = UIColor(red: 0.24, green: 0.23, blue: 0.21, alpha: 0.55)
        masonry.lineWidth = 1.5
        masonry.zPosition = 0.1
        canalContainer.addChild(masonry)

        let innerWall = SKShapeNode(rectOf: CGSize(width: length, height: width + 12))
        innerWall.fillColor = UIColor(red: 0.24, green: 0.25, blue: 0.25, alpha: 1.0)
        innerWall.strokeColor = .clear
        innerWall.zPosition = 0.2
        canalContainer.addChild(innerWall)

        // Deep tactical canal water surface
        let water = SKShapeNode(rectOf: CGSize(width: length, height: width))
        water.fillColor = UIColor(red: 0.10, green: 0.28, blue: 0.38, alpha: 1.0)
        water.strokeColor = UIColor(red: 0.05, green: 0.15, blue: 0.22, alpha: 1.0)
        water.lineWidth = 4
        water.zPosition = 0.3
        canalContainer.addChild(water)

        // Upper embankment cast shadow onto water for genuine 2.5D vertical depth
        let bankShadow = SKShapeNode(rectOf: CGSize(width: length, height: 18))
        bankShadow.position = CGPoint(x: 0, y: width * 0.5 - 9)
        bankShadow.fillColor = UIColor(red: 0.04, green: 0.12, blue: 0.18, alpha: 0.65)
        bankShadow.strokeColor = .clear
        bankShadow.zPosition = 0.4
        canalContainer.addChild(bankShadow)

        staticBakeLayer.addChild(canalContainer)

        // Place only 10 lightweight batched sprite glints on liveWaterLayer (skipping bridge spans!)
        let sortedBridges = canal.bridges.sorted { $0.offsetAlongCanal < $1.offsetAlongCanal }
        let glintOffsets: [CGFloat] = [-760, -540, -320, 220, 360, 810, 990, 1180, 1370, 1560]
        let glintRowYs: [CGFloat] = [-width * 0.22, 0.0, width * 0.20]
        for (idx, off) in glintOffsets.enumerated() {
            let blockedByBridge = sortedBridges.contains {
                abs(off - CGFloat($0.offsetAlongCanal)) < CGFloat($0.width) * 0.58 + 38.0
            }
            if blockedByBridge { continue }
            let perp = glintRowYs[idx % glintRowYs.count]
            let wx = origin.x + off * cosA - perp * sinA
            let wy = origin.y + off * sinA + perp * cosA
            if wx < -120 || wx > worldWidth + 120 || wy < -120 || wy > worldHeight + 120 {
                continue
            }
            let glint = SKSpriteNode(texture: waterGlintTexture, size: CGSize(width: 72 + CGFloat(idx % 3) * 16, height: 5.0))
            glint.position = CGPoint(x: wx, y: wy)
            glint.zRotation = angleRad
            glint.zPosition = 28
            glint.alpha = 0.42
            glint.name = "water_glint"
            liveWaterLayer.addChild(glint)

            let dx = 30.0 * cosA
            let dy = 30.0 * sinA
            let dur = 1.65 + Double(idx % 4) * 0.22
            glint.run(SKAction.repeatForever(SKAction.sequence([
                SKAction.group([SKAction.moveBy(x: dx, y: dy, duration: dur), SKAction.fadeAlpha(to: 0.14, duration: dur)]),
                SKAction.group([SKAction.moveBy(x: -dx, y: -dy, duration: dur), SKAction.fadeAlpha(to: 0.46, duration: dur)])
            ])))
        }

        // Angled water collision blockers in non-bridge segments & flush concrete bridges
        let startOffset = -length * 0.5
        let endOffset = length * 0.5
        var cursor = startOffset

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

            // Flush concrete bridge aligned to both +30° canal embankments and -30° approach roads
            addAngledConcreteBridge(
                at: worldPosAlongCanal(bCenter),
                bridgeWidth: CGFloat(bridge.width),
                spanLength: width + 38,
                into: staticBakeLayer,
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
        bridgeWidth: CGFloat,
        spanLength: CGFloat,
        into staticBakeLayer: SKNode,
        physicsLayer: SKNode
    ) {
        let bridgeNode = SKNode()
        bridgeNode.position = center
        bridgeNode.zPosition = 36

        // True isometric unit axes: eA (+30° along canal banks) & eB (-30°/150° along approach roads)
        let eAx: CGFloat = 0.8660254
        let eAy: CGFloat = 0.5
        let eBx: CGFloat = -0.8660254
        let eBy: CGFloat = 0.5

        let halfW = bridgeWidth * 0.5
        let halfL = (spanLength / 0.8660254) * 0.5
        let parapetWidth: CGFloat = 14.0

        func isoQuad(hw: CGFloat, hl: CGFloat, offsetX: CGFloat = 0, offsetY: CGFloat = 0) -> CGPath {
            let p = CGMutablePath()
            let c1 = CGPoint(x: -hw * eAx - hl * eBx + offsetX, y: -hw * eAy - hl * eBy + offsetY)
            let c2 = CGPoint(x:  hw * eAx - hl * eBx + offsetX, y:  hw * eAy - hl * eBy + offsetY)
            let c3 = CGPoint(x:  hw * eAx + hl * eBx + offsetX, y:  hw * eAy + hl * eBy + offsetY)
            let c4 = CGPoint(x: -hw * eAx + hl * eBx + offsetX, y: -hw * eAy + hl * eBy + offsetY)
            p.move(to: c1); p.addLine(to: c2); p.addLine(to: c3); p.addLine(to: c4); p.closeSubpath()
            return p
        }

        // Deep cast drop shadow onto canal water below bridge deck
        let shadow = SKShapeNode(path: isoQuad(hw: halfW + 8, hl: halfL - 8, offsetX: 18, offsetY: -14))
        shadow.fillColor = UIColor(white: 0.0, alpha: 0.48)
        shadow.strokeColor = .clear
        shadow.zPosition = 0.0
        bridgeNode.addChild(shadow)

        // Stone-and-concrete embankment wing-wall abutments sealing road shoulders to canal banks
        for endSign: CGFloat in [-1, 1] {
            let abutX = endSign * (halfL + 3.0) * eBx
            let abutY = endSign * (halfL + 3.0) * eBy
            let abutment = SKShapeNode(path: isoQuad(hw: halfW + 10, hl: 7.0, offsetX: abutX, offsetY: abutY))
            abutment.fillColor = UIColor(red: 0.54, green: 0.51, blue: 0.47, alpha: 1.0)
            abutment.strokeColor = UIColor(red: 0.18, green: 0.18, blue: 0.18, alpha: 0.95)
            abutment.lineWidth = 2.0
            abutment.zPosition = 0.1
            bridgeNode.addChild(abutment)
        }

        // Heavy reinforced concrete slab deck (flush with outer road curbs!)
        let deck = SKShapeNode(path: isoQuad(hw: halfW, hl: halfL))
        deck.fillColor = UIColor(red: 0.54, green: 0.51, blue: 0.47, alpha: 1.0)
        deck.strokeColor = UIColor(red: 0.16, green: 0.16, blue: 0.16, alpha: 1.0)
        deck.lineWidth = 3.0
        deck.zPosition = 0.2
        bridgeNode.addChild(deck)

        // Seamless weathered asphalt road surface across bridge (matching concept crosswalk asphalt tone!)
        let road = SKShapeNode(path: isoQuad(hw: halfW - parapetWidth + 1.0, hl: halfL + 6.0))
        road.fillColor = UIColor(red: 0.388, green: 0.391, blue: 0.377, alpha: 1.0)
        road.strokeColor = .clear
        road.zPosition = 0.3
        bridgeNode.addChild(road)

        // Expansion joints across bridge deck
        let seamPath = CGMutablePath()
        for t: CGFloat in [-0.62, 0.0, 0.62] {
            let ox = t * halfL * eBx
            let oy = t * halfL * eBy
            seamPath.move(to: CGPoint(x: ox - (halfW - parapetWidth) * eAx, y: oy - (halfW - parapetWidth) * eAy))
            seamPath.addLine(to: CGPoint(x: ox + (halfW - parapetWidth) * eAx, y: oy + (halfW - parapetWidth) * eAy))
        }
        let seamNode = SKShapeNode(path: seamPath)
        seamNode.strokeColor = UIColor(white: 0.12, alpha: 0.52)
        seamNode.lineWidth = 2.2
        seamNode.zPosition = 0.4
        bridgeNode.addChild(seamNode)

        // Raised 2.5D concrete parapets aligned strictly with -30° approach curbs + hazard orange bollards
        for side: CGFloat in [-1, 1] {
            let railHalfW = parapetWidth * 0.5
            let railOffset = side * (halfW - railHalfW)
            let rx = railOffset * eAx
            let ry = railOffset * eAy
            let rail = SKShapeNode(path: isoQuad(hw: railHalfW, hl: halfL + 4.0, offsetX: rx, offsetY: ry + 3.0))
            rail.fillColor = side < 0
                ? UIColor(red: 0.68, green: 0.65, blue: 0.59, alpha: 1.0)
                : UIColor(red: 0.50, green: 0.48, blue: 0.43, alpha: 1.0)
            rail.strokeColor = UIColor(red: 0.16, green: 0.16, blue: 0.16, alpha: 1.0)
            rail.lineWidth = 2.2
            rail.zPosition = 0.5
            bridgeNode.addChild(rail)

            for endSign: CGFloat in [-1, 1] {
                let bx = rx + endSign * (halfL - 6.0) * eBx
                let by = ry + endSign * (halfL - 6.0) * eBy + 4.0
                let bollard = SKShapeNode(circleOfRadius: 5.5)
                bollard.position = CGPoint(x: bx, y: by)
                bollard.fillColor = UIColor(red: 0.92, green: 0.34, blue: 0.02, alpha: 1.0)
                bollard.strokeColor = UIColor(red: 0.14, green: 0.15, blue: 0.16, alpha: 1.0)
                bollard.lineWidth = 1.8
                bollard.zPosition = 0.6
                bridgeNode.addChild(bollard)
            }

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

        staticBakeLayer.addChild(bridgeNode)
    }
}

// MARK: - Destructible 2.5D Isometric Structures (Brick Ruins, Sandbags & Snow Containers)

final class DestructibleStructureNode: SKSpriteNode {
    enum Kind {
        case brickRuin
        case sandbag
        case snowContainer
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

        let texName: String
        let size: CGSize
        let hitRadius: CGFloat
        let category: UInt32
        let nodeName: String
        switch kind {
        case .brickRuin:
            texName = "prop_brick_ruin_full"
            size = CGSize(width: 210, height: 210)
            hitRadius = 58
            category = PhysicsCategory.brick
            nodeName = "brick_ruin"
        case .sandbag:
            texName = "prop_sandbag"
            size = CGSize(width: 142, height: 142)
            hitRadius = 38
            category = PhysicsCategory.sandbag
            nodeName = "sandbag"
        case .snowContainer:
            texName = "prop_snow_container"
            size = CGSize(width: 196, height: 196)
            hitRadius = 56
            category = PhysicsCategory.brick
            nodeName = "snow_container"
        }

        let texture = AssetManager.shared.tileTexture(named: texName, fallbackSize: size)
        super.init(texture: texture, color: .clear, size: size)

        self.position = position
        self.zPosition = IsoAngleMath.dynamicZ(forY: position.y)
        self.name = nodeName

        let body = SKPhysicsBody(circleOfRadius: hitRadius, center: CGPoint(x: 0, y: -22))
        body.isDynamic = false
        body.friction = 0
        body.restitution = 0
        body.categoryBitMask = category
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
        } else if kind == .snowContainer {
            // Subtle scorch darkening as container takes hits
            let frac = CGFloat(hitPoints) / CGFloat(max(1, maxHitPoints))
            color = UIColor(red: 0.15, green: 0.12, blue: 0.10, alpha: 1.0)
            colorBlendFactor = (1.0 - frac) * 0.25
        } else {
            alpha = max(0.74, CGFloat(hitPoints) / CGFloat(maxHitPoints))
        }
        run(SKAction.sequence([
            SKAction.colorize(with: .white, colorBlendFactor: 0.45, duration: 0.04),
            SKAction.colorize(withColorBlendFactor: (kind == .snowContainer) ? 0.16 : 0.0, duration: 0.08)
        ]))
        return false
    }

    private func collapseToRubble() {
        isDestroyed = true
        physicsBody = nil
        switch kind {
        case .brickRuin:
            texture = AssetManager.shared.tileTexture(named: "prop_rubble", fallbackSize: CGSize(width: 164, height: 164))
            size = CGSize(width: 164, height: 164)
            zPosition = 50
            alpha = 0.94
        case .snowContainer:
            texture = AssetManager.shared.stage2Texture(named: "prop_snow_container_destroyed", fallbackSize: CGSize(width: 176, height: 176))
            size = CGSize(width: 176, height: 176)
            colorBlendFactor = 0.0
            zPosition = 50
            alpha = 0.96
        case .sandbag:
            removeFromParent()
        }
    }
}

// MARK: - Interactive Industrial Fuel Pipeline & Storage Tank (6s Cooldown Flame Splash)

final class FuelPipelineNode: SKSpriteNode {
    private var lastFlareTimestamp: TimeInterval = -99.0
    private let flareCooldown: TimeInterval = 6.0

    init(position: CGPoint) {
        let size = CGSize(width: 204, height: 204)
        let texture = AssetManager.shared.stage2Texture(named: "prop_fuel_pipeline", fallbackSize: size)
        super.init(texture: texture, color: .clear, size: size)

        self.position = position
        self.zPosition = IsoAngleMath.dynamicZ(forY: position.y)
        self.name = "fuel_pipeline"

        let body = SKPhysicsBody(circleOfRadius: 56, center: CGPoint(x: 0, y: -18))
        body.isDynamic = false
        body.friction = 0
        body.restitution = 0
        body.categoryBitMask = PhysicsCategory.fuelPipeline
        body.collisionBitMask = PhysicsCategory.player | PhysicsCategory.enemy | PhysicsCategory.boss
        body.contactTestBitMask = PhysicsCategory.playerBullet | PhysicsCategory.enemyBullet
        self.physicsBody = body
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Triggers a localized refinery fuel flare-up if the 6-second recharge cooldown has elapsed.
    func tryTriggerFuelFlare() -> Bool {
        let now = CACurrentMediaTime()
        guard now - lastFlareTimestamp >= flareCooldown else {
            run(SKAction.sequence([
                SKAction.colorize(with: .orange, colorBlendFactor: 0.30, duration: 0.04),
                SKAction.colorize(withColorBlendFactor: 0.0, duration: 0.08)
            ]), withKey: "pipePing")
            return false
        }
        lastFlareTimestamp = now
        removeAction(forKey: "pipeFlareCooldown")
        run(SKAction.sequence([
            SKAction.colorize(with: UIColor(red: 1.0, green: 0.36, blue: 0.04, alpha: 1.0), colorBlendFactor: 0.65, duration: 0.08),
            SKAction.colorize(with: UIColor(red: 0.62, green: 0.18, blue: 0.04, alpha: 1.0), colorBlendFactor: 0.28, duration: 1.2),
            SKAction.colorize(withColorBlendFactor: 0.0, duration: 4.7)
        ]), withKey: "pipeFlareCooldown")
        return true
    }
}

// MARK: - Indestructible Concrete Dragon's Teeth Anti-Tank Barrier (Stage 1-2)

final class DragonTeethNode: SKSpriteNode {
    init(position: CGPoint) {
        let size = CGSize(width: 152, height: 152)
        let texture = AssetManager.shared.stage2Texture(named: "prop_dragon_teeth", fallbackSize: size)
        super.init(texture: texture, color: .clear, size: size)

        self.position = position
        self.zPosition = IsoAngleMath.dynamicZ(forY: position.y)
        self.name = "dragon_teeth"

        let body = SKPhysicsBody(circleOfRadius: 44, center: CGPoint(x: 0, y: -14))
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
        let size = CGSize(width: 180, height: 180)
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

// MARK: - Hardened Allied Command HQ Fortress Bunker (Urban & Snow Variants)

final class CommandHQNode: SKSpriteNode {
    private(set) var health: Int
    let maxHealth: Int
    private(set) var isDestroyed: Bool = false
    var isInvincible: Bool = false

    private let destroyedAssetName: String
    private let radarSpinner = SKNode()
    private let barWidth: CGFloat = 94
    private var healthBarBG: SKShapeNode?
    private var healthBarFill: SKShapeNode?

    init(
        position: CGPoint,
        maxHealth: Int = 250,
        assetName: String = "prop_hq_bunker",
        destroyedAssetName: String = "prop_hq_destroyed"
    ) {
        self.health = maxHealth
        self.maxHealth = max(1, maxHealth)
        self.destroyedAssetName = destroyedAssetName

        let isSnowHQ = assetName == "prop_snow_hq"
        let size = isSnowHQ ? CGSize(width: 224, height: 224) : CGSize(width: 216, height: 216)
        let texture = AssetManager.shared.tileTexture(named: assetName, fallbackSize: size)
        super.init(texture: texture, color: .clear, size: size)

        self.position = position
        self.zPosition = IsoAngleMath.dynamicZ(forY: position.y)
        self.name = "hq_bunker"

        // Subtle rooftop radar signal pulse aligned directly onto the bunker's satellite dish
        radarSpinner.position = isSnowHQ ? CGPoint(x: -16, y: 40) : CGPoint(x: 34, y: 24)
        radarSpinner.zPosition = 6
        let pingRing = SKShapeNode(circleOfRadius: 7)
        pingRing.strokeColor = isSnowHQ
            ? UIColor(red: 0.30, green: 0.88, blue: 1.0, alpha: 0.82)
            : UIColor(red: 0.30, green: 0.96, blue: 0.50, alpha: 0.78)
        pingRing.fillColor = .clear
        pingRing.lineWidth = 1.6
        pingRing.zPosition = 1
        radarSpinner.addChild(pingRing)
        pingRing.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.group([SKAction.scale(to: 3.2, duration: 1.4), SKAction.fadeOut(withDuration: 1.4)]),
            SKAction.group([SKAction.scale(to: 0.6, duration: 0), SKAction.fadeAlpha(to: 0.78, duration: 0)])
        ])))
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
        fill.zPosition = 1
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
        texture = AssetManager.shared.tileTexture(named: destroyedAssetName, fallbackSize: size)
        physicsBody?.categoryBitMask = PhysicsCategory.none
    }
}
