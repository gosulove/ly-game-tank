import SpriteKit

/// Procedural & sprite-based 2.5D military combat VFX factory (explosions, sparks, smoke, shockwave, floating callouts).
enum EffectsFactory {

    static func spawnExplosion(at point: CGPoint, in parent: SKNode, scale: CGFloat = 1.0) {
        let frames = AssetManager.shared.explosionTextures()
        let sprite = SKSpriteNode(texture: frames.first, size: CGSize(width: 58 * scale, height: 58 * scale))
        sprite.position = point
        sprite.zPosition = 70
        parent.addChild(sprite)

        let animate = SKAction.animate(with: frames, timePerFrame: 0.065, resize: false, restore: false)
        let expand = SKAction.scale(to: 1.28, duration: 0.26)
        let fade = SKAction.sequence([SKAction.wait(forDuration: 0.14), SKAction.fadeOut(withDuration: 0.14)])
        sprite.run(SKAction.sequence([
            SKAction.group([animate, expand, fade]),
            SKAction.removeFromParent()
        ]))

        // Debris sparks
        let sparkCount = Int(6 * max(1.0, scale))
        for _ in 0..<min(16, sparkCount) {
            let spark = SKShapeNode(rectOf: CGSize(width: 3.5 * scale, height: 3.5 * scale), cornerRadius: 1)
            spark.fillColor = Bool.random()
                ? UIColor(red: 1.0, green: 0.78, blue: 0.20, alpha: 1.0)
                : UIColor(red: 0.90, green: 0.32, blue: 0.0, alpha: 1.0)
            spark.strokeColor = .clear
            spark.position = point
            spark.zPosition = 68
            parent.addChild(spark)

            let angle = CGFloat.random(in: 0...(2 * .pi))
            let dist = CGFloat.random(in: (18 * scale)...(46 * scale))
            let dest = CGPoint(x: point.x + cos(angle) * dist, y: point.y + sin(angle) * dist)
            let dur = TimeInterval.random(in: 0.18...0.35)
            spark.run(SKAction.sequence([
                SKAction.group([
                    SKAction.move(to: dest, duration: dur),
                    SKAction.fadeOut(withDuration: dur),
                    SKAction.scale(to: 0.2, duration: dur)
                ]),
                SKAction.removeFromParent()
            ]))
        }
    }

    static func spawnMuzzleFlash(at point: CGPoint, rotation: CGFloat, in parent: SKNode, scale: CGFloat = 1.0) {
        let flash = SKShapeNode(ellipseOf: CGSize(width: 11 * scale, height: 18 * scale))
        flash.fillColor = UIColor(red: 1.0, green: 0.88, blue: 0.35, alpha: 0.95)
        flash.strokeColor = UIColor(red: 0.96, green: 0.42, blue: 0.05, alpha: 1.0)
        flash.lineWidth = 2.0
        flash.glowWidth = 4.0
        flash.position = point
        flash.zRotation = rotation
        flash.zPosition = 62
        parent.addChild(flash)

        flash.run(SKAction.sequence([
            SKAction.group([
                SKAction.scale(to: 1.35, duration: 0.055),
                SKAction.fadeOut(withDuration: 0.065)
            ]),
            SKAction.removeFromParent()
        ]))
    }

    static func spawnSparks(at point: CGPoint, in parent: SKNode, color: UIColor = UIColor(red: 1.0, green: 0.85, blue: 0.35, alpha: 1.0)) {
        for _ in 0..<5 {
            let p = SKShapeNode(circleOfRadius: 2.2)
            p.fillColor = color
            p.strokeColor = .clear
            p.position = point
            p.zPosition = 65
            parent.addChild(p)

            let angle = CGFloat.random(in: 0...(2 * .pi))
            let dist = CGFloat.random(in: 10...26)
            p.run(SKAction.sequence([
                SKAction.group([
                    SKAction.moveBy(x: cos(angle) * dist, y: sin(angle) * dist, duration: 0.16),
                    SKAction.fadeOut(withDuration: 0.16)
                ]),
                SKAction.removeFromParent()
            ]))
        }
    }

    static func spawnDamageSmoke(at point: CGPoint, in parent: SKNode) {
        let puff = SKShapeNode(circleOfRadius: CGFloat.random(in: 6...12))
        puff.fillColor = UIColor(white: 0.14, alpha: 0.68)
        puff.strokeColor = .clear
        puff.position = point
        puff.zPosition = 63
        parent.addChild(puff)

        puff.run(SKAction.sequence([
            SKAction.group([
                SKAction.moveBy(x: CGFloat.random(in: -14...14), y: CGFloat.random(in: 16...34), duration: 0.55),
                SKAction.scale(to: 2.1, duration: 0.55),
                SKAction.fadeOut(withDuration: 0.55)
            ]),
            SKAction.removeFromParent()
        ]))
    }

    static func spawnBombShockwave(at origin: CGPoint, sceneSize: CGSize, in parent: SKNode) {
        let maxRadius = hypot(sceneSize.width, sceneSize.height)

        // Screen flash
        let flash = SKSpriteNode(color: UIColor(red: 1.0, green: 0.65, blue: 0.25, alpha: 0.52), size: sceneSize)
        flash.position = CGPoint(x: sceneSize.width * 0.5, y: sceneSize.height * 0.5)
        flash.zPosition = 85
        parent.addChild(flash)
        flash.run(SKAction.sequence([
            SKAction.fadeOut(withDuration: 0.42),
            SKAction.removeFromParent()
        ]))

        // Dual expanding shockwave rings
        for (idx, delay) in [0.0, 0.08].enumerated() {
            let ring = SKShapeNode(circleOfRadius: 24)
            ring.position = origin
            ring.fillColor = .clear
            ring.strokeColor = idx == 0
                ? UIColor(red: 1.0, green: 0.86, blue: 0.42, alpha: 0.95)
                : UIColor(red: 0.90, green: 0.32, blue: 0.0, alpha: 0.90)
            ring.lineWidth = idx == 0 ? 10 : 14
            ring.glowWidth = 8
            ring.zPosition = 82
            parent.addChild(ring)

            let targetScale = maxRadius / 24.0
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
        label.fontSize = 14
        label.fontColor = color
        label.position = point
        label.zPosition = 90
        parent.addChild(label)

        label.run(SKAction.sequence([
            SKAction.group([
                SKAction.moveBy(x: 0, y: 28, duration: 0.72),
                SKAction.sequence([
                    SKAction.wait(forDuration: 0.36),
                    SKAction.fadeOut(withDuration: 0.36)
                ])
            ]),
            SKAction.removeFromParent()
        ]))
    }

    static func spawnTeleportFlash(at point: CGPoint, in parent: SKNode) {
        let ring = SKShapeNode(circleOfRadius: 18)
        ring.position = point
        ring.fillColor = UIColor(red: 0.90, green: 0.32, blue: 0.0, alpha: 0.25)
        ring.strokeColor = UIColor(red: 1.0, green: 0.65, blue: 0.15, alpha: 0.9)
        ring.lineWidth = 3
        ring.zPosition = 60
        parent.addChild(ring)

        ring.run(SKAction.sequence([
            SKAction.group([
                SKAction.scale(to: 1.5, duration: 0.28),
                SKAction.fadeOut(withDuration: 0.28)
            ]),
            SKAction.removeFromParent()
        ]))
    }
}
