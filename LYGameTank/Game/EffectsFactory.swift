import SpriteKit
import UIKit

/// High-Performance 60 FPS Pooled 2.5D Military Combat VFX Factory (Build #5):
/// - Replaces unbatchable `SKShapeNode`s & `glowWidth` shaders with cached procedural `SKTexture` sprites
/// - Enforces strict hard node caps with FIFO eviction + object pooling:
///   * TreadMark pairs: max 28 groups, 1.55s fade-out lifecycle
///   * ShellCasings:    max 16 casings, 0.90s lifecycle
///   * Sparks & Smoke:  max 24 particles combined
///   * Muzzle flashes:  max 8 flashes
/// - Supports 1.35x viewport culling so off-screen particles never spawn or consume nodes.
enum EffectsFactory {

    // MARK: - Hard Caps (Keeps Total Active Scene Nodes Well Below 120!)
    private static let maxTreadMarks = 28
    private static let maxShellCasings = 16
    private static let maxParticles = 24
    private static let maxMuzzleFlashes = 8
    private static let maxExplosions = 10

    // MARK: - Active FIFO Queues & Reusable Sprite Pools
    private static var activeTreads: [SKSpriteNode] = []
    private static var treadPool: [SKSpriteNode] = []

    private static var activeCasings: [SKSpriteNode] = []
    private static var casingPool: [SKSpriteNode] = []

    private static var activeParticles: [SKSpriteNode] = []
    private static var particlePool: [SKSpriteNode] = []

    private static var activeMuzzles: [SKSpriteNode] = []
    private static var muzzlePool: [SKSpriteNode] = []

    private static var activeExplosions: [SKSpriteNode] = []

    /// Resets all FIFO queues and clears pooled nodes on mission restart.
    static func resetPools() {
        for n in activeTreads { n.removeAllActions(); n.removeFromParent() }
        for n in activeCasings { n.removeAllActions(); n.removeFromParent() }
        for n in activeParticles { n.removeAllActions(); n.removeFromParent() }
        for n in activeMuzzles { n.removeAllActions(); n.removeFromParent() }
        for n in activeExplosions { n.removeAllActions(); n.removeFromParent() }

        activeTreads.removeAll(keepingCapacity: true)
        activeCasings.removeAll(keepingCapacity: true)
        activeParticles.removeAll(keepingCapacity: true)
        activeMuzzles.removeAll(keepingCapacity: true)
        activeExplosions.removeAll(keepingCapacity: true)

        treadPool.removeAll(keepingCapacity: true)
        casingPool.removeAll(keepingCapacity: true)
        particlePool.removeAll(keepingCapacity: true)
        muzzlePool.removeAll(keepingCapacity: true)
    }

    // MARK: - Cached Procedural VFX Textures (Zero Per-Frame Tessellation!)

    /// Dual parallel tread impressions baked into 1 single batched sprite per tread group.
    private static let treadPairTexture: SKTexture = {
        let size = CGSize(width: 20, height: 52)
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            UIColor(red: 0.08, green: 0.07, blue: 0.06, alpha: 0.44).setFill()
            let leftRect = CGRect(x: 2, y: 2, width: 16, height: 8)
            let rightRect = CGRect(x: 2, y: 42, width: 16, height: 8)
            cg.addPath(UIBezierPath(roundedRect: leftRect, cornerRadius: 1.5).cgPath)
            cg.addPath(UIBezierPath(roundedRect: rightRect, cornerRadius: 1.5).cgPath)
            cg.fillPath()
        }
        let tex = SKTexture(image: img)
        tex.filteringMode = .linear
        return tex
    }()

    private static let casingTexture: SKTexture = {
        let size = CGSize(width: 10, height: 6)
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(x: 1, y: 1, width: 8, height: 4)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: 1.0)
            UIColor(red: 0.98, green: 0.80, blue: 0.28, alpha: 1.0).setFill()
            UIColor(red: 0.52, green: 0.36, blue: 0.08, alpha: 0.95).setStroke()
            cg.addPath(path.cgPath)
            cg.fillPath()
            cg.setLineWidth(1.0)
            cg.addPath(path.cgPath)
            cg.strokePath()
        }
        let tex = SKTexture(image: img)
        tex.filteringMode = .linear
        return tex
    }()

    private static let muzzleFlashTexture: SKTexture = {
        let size = CGSize(width: 48, height: 68)
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
            let colors = [
                UIColor(red: 1.0, green: 0.98, blue: 0.72, alpha: 1.0).cgColor,
                UIColor(red: 1.0, green: 0.62, blue: 0.10, alpha: 0.88).cgColor,
                UIColor(red: 0.96, green: 0.32, blue: 0.0, alpha: 0.0).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 0.45, 1.0]) {
                cg.saveGState()
                cg.translateBy(x: center.x, y: center.y)
                cg.scaleBy(x: 0.72, y: 1.0)
                cg.drawRadialGradient(grad, startCenter: .zero, startRadius: 2, endCenter: .zero, endRadius: 32, options: [])
                cg.restoreGState()
            }
        }
        let tex = SKTexture(image: img)
        tex.filteringMode = .linear
        return tex
    }()

    private static let sparkTexture: SKTexture = {
        let size = CGSize(width: 12, height: 12)
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            let path = UIBezierPath(roundedRect: CGRect(x: 2, y: 2, width: 8, height: 8), cornerRadius: 2.0)
            UIColor.white.setFill()
            cg.addPath(path.cgPath)
            cg.fillPath()
        }
        let tex = SKTexture(image: img)
        tex.filteringMode = .linear
        return tex
    }()

    private static let smokeTexture: SKTexture = {
        let size = CGSize(width: 44, height: 44)
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            let center = CGPoint(x: 22, y: 22)
            let colors = [
                UIColor(white: 0.14, alpha: 0.78).cgColor,
                UIColor(white: 0.18, alpha: 0.44).cgColor,
                UIColor(white: 0.18, alpha: 0.0).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 0.55, 1.0]) {
                cg.drawRadialGradient(grad, startCenter: center, startRadius: 2, endCenter: center, endRadius: 21, options: [])
            }
        }
        let tex = SKTexture(image: img)
        tex.filteringMode = .linear
        return tex
    }()

    // MARK: - Pooled Tread Marks (Hard Cap: 28 Groups, <= 1.55s Fade-Out)

    static func spawnTreadMarks(
        at center: CGPoint,
        angle: CGFloat,
        trackHalfSpan: CGFloat = 21.0,
        in groundLayer: SKNode,
        cullRect: CGRect? = nil
    ) {
        if let rect = cullRect, !rect.contains(center) { return }

        // Enforce strict FIFO hard cap of 28 tread groups
        while activeTreads.count >= maxTreadMarks {
            let oldest = activeTreads.removeFirst()
            oldest.removeAllActions()
            oldest.removeFromParent()
            if treadPool.count < maxTreadMarks {
                treadPool.append(oldest)
            }
        }

        let node: SKSpriteNode
        if let reused = treadPool.popLast() {
            node = reused
        } else {
            node = SKSpriteNode(texture: treadPairTexture, size: CGSize(width: 16, height: 44))
            node.name = "tread_mark"
        }

        let spanScale = max(0.8, trackHalfSpan / 21.0)
        node.size = CGSize(width: 16.0 * min(1.45, spanScale), height: trackHalfSpan * 2.0 + 4.0)
        node.position = CGPoint(x: center.x, y: center.y - 14.0)
        node.zRotation = angle
        node.zPosition = 58
        node.alpha = 0.88
        node.setScale(1.0)
        groundLayer.addChild(node)
        activeTreads.append(node)

        node.run(SKAction.sequence([
            SKAction.wait(forDuration: 0.70),
            SKAction.fadeOut(withDuration: 0.85),
            SKAction.run { [weak node] in
                guard let node else { return }
                node.removeFromParent()
                if let idx = activeTreads.firstIndex(where: { $0 === node }) {
                    activeTreads.remove(at: idx)
                }
                if treadPool.count < maxTreadMarks {
                    treadPool.append(node)
                }
            }
        ]))
    }

    // MARK: - Pooled Brass 30mm Shell Casings (Hard Cap: 16)

    static func spawnShellCasing(
        at origin: CGPoint,
        aimAngle: CGFloat,
        in fxLayer: SKNode,
        cullRect: CGRect? = nil
    ) {
        if let rect = cullRect, !rect.contains(origin) { return }

        while activeCasings.count >= maxShellCasings {
            let oldest = activeCasings.removeFirst()
            oldest.removeAllActions()
            oldest.removeFromParent()
            if casingPool.count < maxShellCasings {
                casingPool.append(oldest)
            }
        }

        let casing: SKSpriteNode
        if let reused = casingPool.popLast() {
            casing = reused
        } else {
            casing = SKSpriteNode(texture: casingTexture, size: CGSize(width: 7.5, height: 4.0))
            casing.name = "shell_casing"
        }

        casing.position = origin
        casing.zRotation = aimAngle
        casing.zPosition = 3450
        casing.alpha = 1.0
        casing.setScale(1.0)
        fxLayer.addChild(casing)
        activeCasings.append(casing)

        let ejectAngle = aimAngle - .pi * 0.5 + CGFloat.random(in: -0.40...0.40)
        let dist = CGFloat.random(in: 26...42)
        let dx = cos(ejectAngle) * dist
        let dy = sin(ejectAngle) * dist * 0.64

        let hopUp = SKAction.moveBy(x: dx * 0.55, y: dy * 0.55 + 16, duration: 0.14)
        hopUp.timingMode = .easeOut
        let dropDown = SKAction.moveBy(x: dx * 0.45, y: dy * 0.45 - 24, duration: 0.16)
        dropDown.timingMode = .easeIn
        let spin = SKAction.rotate(byAngle: CGFloat.random(in: 6...11), duration: 0.30)

        casing.run(SKAction.sequence([
            SKAction.group([SKAction.sequence([hopUp, dropDown]), spin]),
            SKAction.wait(forDuration: 0.32),
            SKAction.fadeOut(withDuration: 0.24),
            SKAction.run { [weak casing] in
                guard let casing else { return }
                casing.removeFromParent()
                if let idx = activeCasings.firstIndex(where: { $0 === casing }) {
                    activeCasings.remove(at: idx)
                }
                if casingPool.count < maxShellCasings {
                    casingPool.append(casing)
                }
            }
        ]))
    }

    // MARK: - Pooled Sparks & Smoke Helper (Hard Cap: 24 Combined)

    private static func dequeueParticle(texture: SKTexture, size: CGSize, in parent: SKNode) -> SKSpriteNode {
        while activeParticles.count >= maxParticles {
            let oldest = activeParticles.removeFirst()
            oldest.removeAllActions()
            oldest.removeFromParent()
            if particlePool.count < maxParticles {
                particlePool.append(oldest)
            }
        }
        let sprite: SKSpriteNode
        if let reused = particlePool.popLast() {
            sprite = reused
            sprite.texture = texture
            sprite.size = size
        } else {
            sprite = SKSpriteNode(texture: texture, size: size)
            sprite.name = "vfx_particle"
        }
        sprite.alpha = 1.0
        sprite.setScale(1.0)
        sprite.zRotation = 0
        parent.addChild(sprite)
        activeParticles.append(sprite)
        return sprite
    }

    private static func recycleParticle(_ sprite: SKSpriteNode) {
        sprite.removeFromParent()
        if let idx = activeParticles.firstIndex(where: { $0 === sprite }) {
            activeParticles.remove(at: idx)
        }
        if particlePool.count < maxParticles {
            particlePool.append(sprite)
        }
    }

    // MARK: - Explosions (Strict Spark Cap & Immediate Cleanup)

    static func spawnExplosion(
        at point: CGPoint,
        in parent: SKNode,
        scale: CGFloat = 1.0,
        cullRect: CGRect? = nil
    ) {
        if let rect = cullRect, !rect.contains(point) { return }

        while activeExplosions.count >= maxExplosions {
            let oldest = activeExplosions.removeFirst()
            oldest.removeAllActions()
            oldest.removeFromParent()
        }

        let frames = AssetManager.shared.explosionTextures()
        let sprite = SKSpriteNode(texture: frames.first, size: CGSize(width: 118 * scale, height: 118 * scale))
        sprite.position = point
        sprite.zPosition = 3650
        parent.addChild(sprite)
        activeExplosions.append(sprite)

        let animate = SKAction.animate(with: frames, timePerFrame: 0.052, resize: false, restore: false)
        let expand = SKAction.scale(to: 1.35, duration: 0.30)
        let fade = SKAction.sequence([SKAction.wait(forDuration: 0.18), SKAction.fadeOut(withDuration: 0.14)])
        sprite.run(SKAction.sequence([
            SKAction.group([animate, expand, fade]),
            SKAction.run { [weak sprite] in
                guard let sprite else { return }
                sprite.removeFromParent()
                if let idx = activeExplosions.firstIndex(where: { $0 === sprite }) {
                    activeExplosions.remove(at: idx)
                }
            }
        ]))

        let sparkCount = min(6, max(3, Int(4.0 * max(1.0, scale))))
        for _ in 0..<sparkCount {
            let sz = CGFloat(6.0 * min(1.5, scale))
            let spark = dequeueParticle(texture: sparkTexture, size: CGSize(width: sz, height: sz), in: parent)
            spark.color = Bool.random()
                ? UIColor(red: 1.0, green: 0.84, blue: 0.24, alpha: 1.0)
                : UIColor(red: 0.94, green: 0.34, blue: 0.0, alpha: 1.0)
            spark.colorBlendFactor = 1.0
            spark.position = point
            spark.zPosition = 3640

            let angle = CGFloat.random(in: 0...(2 * .pi))
            let dist = CGFloat.random(in: (30 * scale)...(74 * scale))
            let dur = TimeInterval.random(in: 0.18...0.32)
            spark.run(SKAction.sequence([
                SKAction.group([
                    SKAction.moveBy(x: cos(angle) * dist, y: sin(angle) * dist * 0.68 + 12, duration: dur),
                    SKAction.fadeOut(withDuration: dur),
                    SKAction.scale(to: 0.2, duration: dur)
                ]),
                SKAction.run { [weak spark] in
                    if let spark { recycleParticle(spark) }
                }
            ]))
        }
    }

    // MARK: - Single-Sprite Batched Muzzle Flash (Hard Cap: 8)

    static func spawnMuzzleFlash(
        at point: CGPoint,
        aimAngle: CGFloat,
        in parent: SKNode,
        scale: CGFloat = 1.0,
        cullRect: CGRect? = nil
    ) {
        if let rect = cullRect, !rect.contains(point) { return }

        while activeMuzzles.count >= maxMuzzleFlashes {
            let oldest = activeMuzzles.removeFirst()
            oldest.removeAllActions()
            oldest.removeFromParent()
            if muzzlePool.count < maxMuzzleFlashes {
                muzzlePool.append(oldest)
            }
        }

        let flash: SKSpriteNode
        if let reused = muzzlePool.popLast() {
            flash = reused
        } else {
            flash = SKSpriteNode(texture: muzzleFlashTexture, size: CGSize(width: 34, height: 50))
            flash.name = "muzzle_flash"
        }

        flash.size = CGSize(width: 34 * scale, height: 50 * scale)
        flash.position = point
        flash.zRotation = aimAngle - .pi / 2
        flash.zPosition = 3600
        flash.alpha = 1.0
        flash.setScale(1.0)
        parent.addChild(flash)
        activeMuzzles.append(flash)

        flash.run(SKAction.sequence([
            SKAction.group([
                SKAction.scale(to: 1.35, duration: 0.05),
                SKAction.fadeOut(withDuration: 0.068)
            ]),
            SKAction.run { [weak flash] in
                guard let flash else { return }
                flash.removeFromParent()
                if let idx = activeMuzzles.firstIndex(where: { $0 === flash }) {
                    activeMuzzles.remove(at: idx)
                }
                if muzzlePool.count < maxMuzzleFlashes {
                    muzzlePool.append(flash)
                }
            }
        ]))
    }

    static func spawnSparks(
        at point: CGPoint,
        in parent: SKNode,
        color: UIColor = UIColor(red: 1.0, green: 0.88, blue: 0.38, alpha: 1.0),
        cullRect: CGRect? = nil
    ) {
        if let rect = cullRect, !rect.contains(point) { return }

        for _ in 0..<3 {
            let p = dequeueParticle(texture: sparkTexture, size: CGSize(width: 6.5, height: 6.5), in: parent)
            p.color = color
            p.colorBlendFactor = 1.0
            p.position = point
            p.zPosition = 3620

            let angle = CGFloat.random(in: 0...(2 * .pi))
            let dist = CGFloat.random(in: 14...34)
            p.run(SKAction.sequence([
                SKAction.group([
                    SKAction.moveBy(x: cos(angle) * dist, y: sin(angle) * dist * 0.72 + 8, duration: 0.16),
                    SKAction.fadeOut(withDuration: 0.16)
                ]),
                SKAction.run { [weak p] in
                    if let p { recycleParticle(p) }
                }
            ]))
        }
    }

    static func spawnDamageSmoke(at point: CGPoint, in parent: SKNode, cullRect: CGRect? = nil) {
        if let rect = cullRect, !rect.contains(point) { return }

        let sz = CGFloat.random(in: 24...36)
        let puff = dequeueParticle(texture: smokeTexture, size: CGSize(width: sz, height: sz), in: parent)
        puff.colorBlendFactor = 0.0
        puff.position = point
        puff.zPosition = 3580

        puff.run(SKAction.sequence([
            SKAction.group([
                SKAction.moveBy(x: CGFloat.random(in: -18...18), y: CGFloat.random(in: 26...48), duration: 0.52),
                SKAction.scale(to: 2.1, duration: 0.52),
                SKAction.fadeOut(withDuration: 0.52)
            ]),
            SKAction.run { [weak puff] in
                if let puff { recycleParticle(puff) }
            }
        ]))
    }

    static func spawnBombShockwave(at origin: CGPoint, worldSize: CGSize, in parent: SKNode) {
        let maxRadius: CGFloat = 1280

        let flash = SKSpriteNode(
            color: UIColor(red: 1.0, green: 0.64, blue: 0.22, alpha: 0.50),
            size: CGSize(width: worldSize.width + 1000, height: worldSize.height + 1000)
        )
        flash.position = CGPoint(x: worldSize.width * 0.5, y: worldSize.height * 0.5)
        flash.zPosition = 3850
        parent.addChild(flash)
        flash.run(SKAction.sequence([
            SKAction.fadeOut(withDuration: 0.42),
            SKAction.removeFromParent()
        ]))

        for (idx, delay) in [0.0, 0.08].enumerated() {
            let ring = SKShapeNode(ellipseOf: CGSize(width: 72, height: 42))
            ring.position = origin
            ring.fillColor = .clear
            ring.strokeColor = idx == 0
                ? UIColor(red: 1.0, green: 0.90, blue: 0.44, alpha: 0.96)
                : UIColor(red: 0.94, green: 0.34, blue: 0.0, alpha: 0.92)
            ring.lineWidth = idx == 0 ? 10 : 14
            ring.zPosition = 3800
            parent.addChild(ring)

            let targetScale = maxRadius / 36.0
            ring.run(SKAction.sequence([
                SKAction.wait(forDuration: delay),
                SKAction.group([
                    SKAction.scale(to: targetScale, duration: 0.52),
                    SKAction.fadeOut(withDuration: 0.52)
                ]),
                SKAction.removeFromParent()
            ]))
        }
    }

    static func spawnFloatingText(_ text: String, at point: CGPoint, color: UIColor, in parent: SKNode) {
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.text = text
        label.fontSize = 18
        label.fontColor = color
        label.position = point
        label.zPosition = 3900
        parent.addChild(label)

        label.run(SKAction.sequence([
            SKAction.group([
                SKAction.moveBy(x: 0, y: 42, duration: 0.76),
                SKAction.sequence([
                    SKAction.wait(forDuration: 0.36),
                    SKAction.fadeOut(withDuration: 0.40)
                ])
            ]),
            SKAction.removeFromParent()
        ]))
    }

    static func spawnDeploymentFlash(at point: CGPoint, in parent: SKNode, cullRect: CGRect? = nil) {
        if let rect = cullRect, !rect.contains(point) { return }

        let ring = SKShapeNode(ellipseOf: CGSize(width: 82, height: 48))
        ring.position = point
        ring.fillColor = UIColor(red: 0.92, green: 0.32, blue: 0.0, alpha: 0.28)
        ring.strokeColor = UIColor(red: 1.0, green: 0.68, blue: 0.18, alpha: 0.94)
        ring.lineWidth = 3.5
        ring.zPosition = 3500
        parent.addChild(ring)

        ring.run(SKAction.sequence([
            SKAction.group([
                SKAction.scale(to: 1.6, duration: 0.30),
                SKAction.fadeOut(withDuration: 0.30)
            ]),
            SKAction.removeFromParent()
        ]))
    }

    // MARK: - Stage 1-2 Polar Combat VFX (Fuel Flare, Rocket Telegraph, Cryo Ring, Railgun Flash)

    static func spawnFuelFlareBlast(at center: CGPoint, radius: CGFloat, in parent: SKNode, cullRect: CGRect? = nil) {
        spawnExplosion(at: center, in: parent, scale: 2.15, cullRect: cullRect)

        let ring = SKShapeNode(ellipseOf: CGSize(width: radius * 0.45, height: radius * 0.30))
        ring.position = center
        ring.fillColor = UIColor(red: 1.0, green: 0.36, blue: 0.04, alpha: 0.34)
        ring.strokeColor = UIColor(red: 1.0, green: 0.72, blue: 0.16, alpha: 0.96)
        ring.lineWidth = 5.5
        ring.zPosition = 3620
        parent.addChild(ring)

        ring.run(SKAction.sequence([
            SKAction.group([
                SKAction.scale(to: 4.4, duration: 0.38),
                SKAction.fadeOut(withDuration: 0.38)
            ]),
            SKAction.removeFromParent()
        ]))
    }

    /// Spawns a vivid pulsing red circular ground warning telegraph (1.1s) before an artillery rocket impacts.
    @discardableResult
    static func spawnRocketImpactWarning(
        at target: CGPoint,
        radius: CGFloat = 72.0,
        delay: TimeInterval = 1.1,
        in groundLayer: SKNode,
        onDetonate: @escaping () -> Void
    ) -> SKNode {
        let container = SKNode()
        container.position = target
        container.zPosition = 66
        container.name = "rocket_warning_zone"

        let outer = SKShapeNode(ellipseOf: CGSize(width: radius * 2.0, height: radius * 1.36))
        outer.fillColor = UIColor(red: 0.95, green: 0.12, blue: 0.06, alpha: 0.22)
        outer.strokeColor = UIColor(red: 1.0, green: 0.24, blue: 0.14, alpha: 0.94)
        outer.lineWidth = 3.0
        container.addChild(outer)

        // Shrinking inner lock ring signaling exact moment of detonation
        let inner = SKShapeNode(ellipseOf: CGSize(width: radius * 1.9, height: radius * 1.28))
        inner.fillColor = .clear
        inner.strokeColor = UIColor(red: 1.0, green: 0.78, blue: 0.24, alpha: 0.92)
        inner.lineWidth = 2.4
        container.addChild(inner)
        inner.run(SKAction.scale(to: 0.12, duration: delay))

        // Crisp tactical crosshair inside warning circle
        let crossPath = CGMutablePath()
        crossPath.move(to: CGPoint(x: -18, y: 0)); crossPath.addLine(to: CGPoint(x: 18, y: 0))
        crossPath.move(to: CGPoint(x: 0, y: -12)); crossPath.addLine(to: CGPoint(x: 0, y: 12))
        let cross = SKShapeNode(path: crossPath)
        cross.strokeColor = UIColor(red: 1.0, green: 0.38, blue: 0.24, alpha: 0.92)
        cross.lineWidth = 2.0
        container.addChild(cross)

        outer.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.fadeAlpha(to: 0.45, duration: 0.18),
            SKAction.fadeAlpha(to: 1.0, duration: 0.18)
        ])))

        groundLayer.addChild(container)

        container.run(SKAction.sequence([
            SKAction.wait(forDuration: delay),
            SKAction.run {
                container.removeFromParent()
                onDetonate()
            }
        ]))
        return container
    }

    static func spawnCryoShockwave(at origin: CGPoint, in parent: SKNode) {
        let ring = SKShapeNode(ellipseOf: CGSize(width: 84, height: 52))
        ring.position = origin
        ring.fillColor = UIColor(red: 0.22, green: 0.84, blue: 1.0, alpha: 0.22)
        ring.strokeColor = UIColor(red: 0.76, green: 0.97, blue: 1.0, alpha: 0.96)
        ring.lineWidth = 7.0
        ring.zPosition = 3700
        parent.addChild(ring)

        ring.run(SKAction.sequence([
            SKAction.group([
                SKAction.scale(to: 6.2, duration: 0.46),
                SKAction.fadeOut(withDuration: 0.46)
            ]),
            SKAction.removeFromParent()
        ]))
    }

    static func spawnRailgunShockFlash(from origin: CGPoint, angle: CGFloat, in parent: SKNode) {
        let path = CGMutablePath()
        path.move(to: origin)
        path.addLine(to: CGPoint(x: origin.x + cos(angle) * 780, y: origin.y + sin(angle) * 780))

        let beam = SKShapeNode(path: path)
        beam.strokeColor = UIColor(red: 0.48, green: 0.94, blue: 1.0, alpha: 0.95)
        beam.lineWidth = 14.0
        beam.zPosition = 3720
        parent.addChild(beam)

        beam.run(SKAction.sequence([
            SKAction.group([
                SKAction.fadeOut(withDuration: 0.22),
                SKAction.customAction(withDuration: 0.22) { node, elapsed in
                    if let s = node as? SKShapeNode {
                        s.lineWidth = max(1.0, 14.0 * (1.0 - elapsed / 0.22))
                    }
                }
            ]),
            SKAction.removeFromParent()
        ]))
    }
}
