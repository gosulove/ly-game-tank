import SpriteKit

/// 2.5D Military Combat VFX Factory (Build #3):
/// Rich dark tread marks, ejected brass 30mm shell casings, bright orange-yellow muzzle blasts,
/// 6-frame billowing smoke/flame explosions, sparks, and elliptical BOMB shockwaves.
enum EffectsFactory {

    static func spawnTreadMarks(at center: CGPoint, angle: CGFloat, trackHalfSpan: CGFloat = 21.0, in groundLayer: SKNode) {
        let perpX = -sin(angle) * trackHalfSpan
        let perpY = cos(angle) * trackHalfSpan * 0.62

        for side: CGFloat in [-1, 1] {
            let tread = SKShapeNode(rectOf: CGSize(width: 14, height: 6.5), cornerRadius: 1.2)
            tread.fillColor = UIColor(red: 0.08, green: 0.07, blue: 0.06, alpha: 0.42)
            tread.strokeColor = .clear
            tread.position = CGPoint(x: center.x + perpX * side, y: center.y + perpY * side - 14)
            tread.zRotation = angle
            tread.zPosition = 58
            groundLayer.addChild(tread)

            tread.run(SKAction.sequence([
                SKAction.wait(forDuration: 5.5),
                SKAction.fadeOut(withDuration: 3.2),
                SKAction.removeFromParent()
            ]))
        }
    }

    static func spawnShellCasing(at origin: CGPoint, aimAngle: CGFloat, in fxLayer: SKNode) {
        let casing = SKShapeNode(rectOf: CGSize(width: 6.0, height: 2.8), cornerRadius: 0.9)
        casing.fillColor = UIColor(red: 0.98, green: 0.80, blue: 0.28, alpha: 1.0)
        casing.strokeColor = UIColor(red: 0.52, green: 0.36, blue: 0.08, alpha: 0.95)
        casing.lineWidth = 0.8
        casing.position = origin
        casing.zPosition = 3450
        fxLayer.addChild(casing)

        let ejectAngle = aimAngle - .pi * 0.5 + CGFloat.random(in: -0.42...0.42)
        let dist = CGFloat.random(in: 28...46)
        let dx = cos(ejectAngle) * dist
        let dy = sin(ejectAngle) * dist * 0.64

        let hopUp = SKAction.moveBy(x: dx * 0.55, y: dy * 0.55 + 18, duration: 0.16)
        hopUp.timingMode = .easeOut
        let dropDown = SKAction.moveBy(x: dx * 0.45, y: dy * 0.45 - 28, duration: 0.18)
        dropDown.timingMode = .easeIn
        let spin = SKAction.rotate(byAngle: CGFloat.random(in: 6...12), duration: 0.34)

        casing.run(SKAction.sequence([
            SKAction.group([SKAction.sequence([hopUp, dropDown]), spin]),
            SKAction.wait(forDuration: 0.55),
            SKAction.fadeOut(withDuration: 0.38),
            SKAction.removeFromParent()
        ]))
    }

    static func spawnExplosion(at point: CGPoint, in parent: SKNode, scale: CGFloat = 1.0) {
        let frames = AssetManager.shared.explosionTextures()
        let sprite = SKSpriteNode(texture: frames.first, size: CGSize(width: 118 * scale, height: 118 * scale))
        sprite.position = point
        sprite.zPosition = 3650
        parent.addChild(sprite)

        let animate = SKAction.animate(with: frames, timePerFrame: 0.055, resize: false, restore: false)
        let expand = SKAction.scale(to: 1.38, duration: 0.33)
        let fade = SKAction.sequence([SKAction.wait(forDuration: 0.20), SKAction.fadeOut(withDuration: 0.15)])
        sprite.run(SKAction.sequence([
            SKAction.group([animate, expand, fade]),
            SKAction.removeFromParent()
        ]))

        let sparkCount = min(20, Int(9 * max(1.0, scale)))
        for _ in 0..<sparkCount {
            let spark = SKShapeNode(rectOf: CGSize(width: 5.0 * scale, height: 5.0 * scale), cornerRadius: 1.2)
            spark.fillColor = Bool.random()
                ? UIColor(red: 1.0, green: 0.84, blue: 0.24, alpha: 1.0)
                : UIColor(red: 0.94, green: 0.34, blue: 0.0, alpha: 1.0)
            spark.strokeColor = .clear
            spark.position = point
            spark.zPosition = 3640
            parent.addChild(spark)

            let angle = CGFloat.random(in: 0...(2 * .pi))
            let dist = CGFloat.random(in: (34 * scale)...(82 * scale))
            let dur = TimeInterval.random(in: 0.22...0.42)
            spark.run(SKAction.sequence([
                SKAction.group([
                    SKAction.moveBy(x: cos(angle) * dist, y: sin(angle) * dist * 0.68 + 14, duration: dur),
                    SKAction.fadeOut(withDuration: dur),
                    SKAction.scale(to: 0.2, duration: dur)
                ]),
                SKAction.removeFromParent()
            ]))
        }
    }

    static func spawnMuzzleFlash(at point: CGPoint, aimAngle: CGFloat, in parent: SKNode, scale: CGFloat = 1.0) {
        let holder = SKNode()
        holder.position = point
        holder.zRotation = aimAngle - .pi / 2
        holder.zPosition = 3600

        let outer = SKShapeNode(ellipseOf: CGSize(width: 22 * scale, height: 38 * scale))
        outer.fillColor = UIColor(red: 1.0, green: 0.56, blue: 0.08, alpha: 0.92)
        outer.strokeColor = .clear
        outer.glowWidth = 8.0
        holder.addChild(outer)

        let inner = SKShapeNode(ellipseOf: CGSize(width: 11 * scale, height: 22 * scale))
        inner.fillColor = UIColor(red: 1.0, green: 0.96, blue: 0.62, alpha: 1.0)
        inner.strokeColor = .clear
        holder.addChild(inner)

        parent.addChild(holder)
        holder.run(SKAction.sequence([
            SKAction.group([
                SKAction.scale(to: 1.42, duration: 0.055),
                SKAction.fadeOut(withDuration: 0.072)
            ]),
            SKAction.removeFromParent()
        ]))
    }

    static func spawnSparks(at point: CGPoint, in parent: SKNode, color: UIColor = UIColor(red: 1.0, green: 0.88, blue: 0.38, alpha: 1.0)) {
        for _ in 0..<7 {
            let p = SKShapeNode(circleOfRadius: 3.0)
            p.fillColor = color
            p.strokeColor = .clear
            p.position = point
            p.zPosition = 3620
            parent.addChild(p)

            let angle = CGFloat.random(in: 0...(2 * .pi))
            let dist = CGFloat.random(in: 16...40)
            p.run(SKAction.sequence([
                SKAction.group([
                    SKAction.moveBy(x: cos(angle) * dist, y: sin(angle) * dist * 0.72 + 8, duration: 0.18),
                    SKAction.fadeOut(withDuration: 0.18)
                ]),
                SKAction.removeFromParent()
            ]))
        }
    }

    static func spawnDamageSmoke(at point: CGPoint, in parent: SKNode) {
        let puff = SKShapeNode(circleOfRadius: CGFloat.random(in: 11...18))
        puff.fillColor = UIColor(white: 0.13, alpha: 0.72)
        puff.strokeColor = .clear
        puff.position = point
        puff.zPosition = 3580
        parent.addChild(puff)

        puff.run(SKAction.sequence([
            SKAction.group([
                SKAction.moveBy(x: CGFloat.random(in: -22...22), y: CGFloat.random(in: 30...58), duration: 0.66),
                SKAction.scale(to: 2.3, duration: 0.66),
                SKAction.fadeOut(withDuration: 0.66)
            ]),
            SKAction.removeFromParent()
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
            SKAction.fadeOut(withDuration: 0.45),
            SKAction.removeFromParent()
        ]))

        for (idx, delay) in [0.0, 0.08].enumerated() {
            let ring = SKShapeNode(ellipseOf: CGSize(width: 72, height: 42))
            ring.position = origin
            ring.fillColor = .clear
            ring.strokeColor = idx == 0
                ? UIColor(red: 1.0, green: 0.90, blue: 0.44, alpha: 0.96)
                : UIColor(red: 0.94, green: 0.34, blue: 0.0, alpha: 0.92)
            ring.lineWidth = idx == 0 ? 12 : 16
            ring.glowWidth = 10
            ring.zPosition = 3800
            parent.addChild(ring)

            let targetScale = maxRadius / 36.0
            ring.run(SKAction.sequence([
                SKAction.wait(forDuration: delay),
                SKAction.group([
                    SKAction.scale(to: targetScale, duration: 0.55),
                    SKAction.fadeOut(withDuration: 0.55)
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
                SKAction.moveBy(x: 0, y: 42, duration: 0.80),
                SKAction.sequence([
                    SKAction.wait(forDuration: 0.40),
                    SKAction.fadeOut(withDuration: 0.40)
                ])
            ]),
            SKAction.removeFromParent()
        ]))
    }

    static func spawnDeploymentFlash(at point: CGPoint, in parent: SKNode) {
        let ring = SKShapeNode(ellipseOf: CGSize(width: 82, height: 48))
        ring.position = point
        ring.fillColor = UIColor(red: 0.92, green: 0.32, blue: 0.0, alpha: 0.28)
        ring.strokeColor = UIColor(red: 1.0, green: 0.68, blue: 0.18, alpha: 0.94)
        ring.lineWidth = 3.5
        ring.zPosition = 3500
        parent.addChild(ring)

        ring.run(SKAction.sequence([
            SKAction.group([
                SKAction.scale(to: 1.6, duration: 0.32),
                SKAction.fadeOut(withDuration: 0.32)
            ]),
            SKAction.removeFromParent()
        ]))
    }
}
