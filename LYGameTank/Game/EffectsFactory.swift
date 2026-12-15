import SpriteKit

/// 2.5D Military Combat VFX Factory:
/// Tread marks, ejected brass 30mm shell casings, layered explosions, muzzle flashes, sparks, smoke, and BOMB shockwave.
enum EffectsFactory {

    static func spawnTreadMarks(at center: CGPoint, angle: CGFloat, trackHalfSpan: CGFloat = 13.0, in groundLayer: SKNode) {
        let perpX = -sin(angle) * trackHalfSpan
        let perpY = cos(angle) * trackHalfSpan * 0.68

        for side: CGFloat in [-1, 1] {
            let tread = SKShapeNode(rectOf: CGSize(width: 9, height: 4.5), cornerRadius: 1)
            tread.fillColor = UIColor(red: 0.10, green: 0.09, blue: 0.08, alpha: 0.34)
            tread.strokeColor = .clear
            tread.position = CGPoint(x: center.x + perpX * side, y: center.y + perpY * side - 8)
            tread.zRotation = angle
            tread.zPosition = 58
            groundLayer.addChild(tread)

            tread.run(SKAction.sequence([
                SKAction.wait(forDuration: 4.5),
                SKAction.fadeOut(withDuration: 3.0),
                SKAction.removeFromParent()
            ]))
        }
    }

    static func spawnShellCasing(at origin: CGPoint, aimAngle: CGFloat, in fxLayer: SKNode) {
        let casing = SKShapeNode(rectOf: CGSize(width: 4.5, height: 2.2), cornerRadius: 0.8)
        casing.fillColor = UIColor(red: 0.96, green: 0.78, blue: 0.28, alpha: 1.0)
        casing.strokeColor = UIColor(red: 0.55, green: 0.38, blue: 0.10, alpha: 0.9)
        casing.lineWidth = 0.6
        casing.position = origin
        casing.zPosition = 3450
        fxLayer.addChild(casing)

        // Eject to the right side of the turret with slight random spread
        let ejectAngle = aimAngle - .pi * 0.5 + CGFloat.random(in: -0.42...0.42)
        let dist = CGFloat.random(in: 20...34)
        let dx = cos(ejectAngle) * dist
        let dy = sin(ejectAngle) * dist * 0.68

        let hopUp = SKAction.moveBy(x: dx * 0.55, y: dy * 0.55 + 14, duration: 0.16)
        hopUp.timingMode = .easeOut
        let dropDown = SKAction.moveBy(x: dx * 0.45, y: dy * 0.45 - 22, duration: 0.18)
        dropDown.timingMode = .easeIn
        let spin = SKAction.rotate(byAngle: CGFloat.random(in: 5...10), duration: 0.34)

        casing.run(SKAction.sequence([
            SKAction.group([SKAction.sequence([hopUp, dropDown]), spin]),
            SKAction.wait(forDuration: 0.45),
            SKAction.fadeOut(withDuration: 0.35),
            SKAction.removeFromParent()
        ]))
    }

    static func spawnExplosion(at point: CGPoint, in parent: SKNode, scale: CGFloat = 1.0) {
        let frames = AssetManager.shared.explosionTextures()
        let sprite = SKSpriteNode(texture: frames.first, size: CGSize(width: 78 * scale, height: 78 * scale))
        sprite.position = point
        sprite.zPosition = 3650
        parent.addChild(sprite)

        let animate = SKAction.animate(with: frames, timePerFrame: 0.065, resize: false, restore: false)
        let expand = SKAction.scale(to: 1.32, duration: 0.26)
        let fade = SKAction.sequence([SKAction.wait(forDuration: 0.14), SKAction.fadeOut(withDuration: 0.14)])
        sprite.run(SKAction.sequence([
            SKAction.group([animate, expand, fade]),
            SKAction.removeFromParent()
        ]))

        let sparkCount = min(18, Int(7 * max(1.0, scale)))
        for _ in 0..<sparkCount {
            let spark = SKShapeNode(rectOf: CGSize(width: 4.0 * scale, height: 4.0 * scale), cornerRadius: 1)
            spark.fillColor = Bool.random()
                ? UIColor(red: 1.0, green: 0.80, blue: 0.22, alpha: 1.0)
                : UIColor(red: 0.92, green: 0.32, blue: 0.0, alpha: 1.0)
            spark.strokeColor = .clear
            spark.position = point
            spark.zPosition = 3640
            parent.addChild(spark)

            let angle = CGFloat.random(in: 0...(2 * .pi))
            let dist = CGFloat.random(in: (24 * scale)...(60 * scale))
            let dur = TimeInterval.random(in: 0.20...0.38)
            spark.run(SKAction.sequence([
                SKAction.group([
                    SKAction.moveBy(x: cos(angle) * dist, y: sin(angle) * dist * 0.72 + 10, duration: dur),
                    SKAction.fadeOut(withDuration: dur),
                    SKAction.scale(to: 0.2, duration: dur)
                ]),
                SKAction.removeFromParent()
            ]))
        }
    }

    static func spawnMuzzleFlash(at point: CGPoint, aimAngle: CGFloat, in parent: SKNode, scale: CGFloat = 1.0) {
        let flash = SKShapeNode(ellipseOf: CGSize(width: 13 * scale, height: 22 * scale))
        flash.fillColor = UIColor(red: 1.0, green: 0.90, blue: 0.38, alpha: 0.96)
        flash.strokeColor = UIColor(red: 0.96, green: 0.42, blue: 0.05, alpha: 1.0)
        flash.lineWidth = 2.0
        flash.glowWidth = 5.0
        flash.position = point
        flash.zRotation = aimAngle - .pi / 2
        flash.zPosition = 3600
        parent.addChild(flash)

        flash.run(SKAction.sequence([
            SKAction.group([
                SKAction.scale(to: 1.38, duration: 0.055),
                SKAction.fadeOut(withDuration: 0.068)
            ]),
            SKAction.removeFromParent()
        ]))
    }

    static func spawnSparks(at point: CGPoint, in parent: SKNode, color: UIColor = UIColor(red: 1.0, green: 0.86, blue: 0.35, alpha: 1.0)) {
        for _ in 0..<6 {
            let p = SKShapeNode(circleOfRadius: 2.5)
            p.fillColor = color
            p.strokeColor = .clear
            p.position = point
            p.zPosition = 3620
            parent.addChild(p)

            let angle = CGFloat.random(in: 0...(2 * .pi))
            let dist = CGFloat.random(in: 12...30)
            p.run(SKAction.sequence([
                SKAction.group([
                    SKAction.moveBy(x: cos(angle) * dist, y: sin(angle) * dist * 0.75 + 6, duration: 0.17),
                    SKAction.fadeOut(withDuration: 0.17)
                ]),
                SKAction.removeFromParent()
            ]))
        }
    }

    static func spawnDamageSmoke(at point: CGPoint, in parent: SKNode) {
        let puff = SKShapeNode(circleOfRadius: CGFloat.random(in: 8...14))
        puff.fillColor = UIColor(white: 0.14, alpha: 0.68)
        puff.strokeColor = .clear
        puff.position = point
        puff.zPosition = 3580
        parent.addChild(puff)

        puff.run(SKAction.sequence([
            SKAction.group([
                SKAction.moveBy(x: CGFloat.random(in: -16...16), y: CGFloat.random(in: 24...44), duration: 0.62),
                SKAction.scale(to: 2.2, duration: 0.62),
                SKAction.fadeOut(withDuration: 0.62)
            ]),
            SKAction.removeFromParent()
        ]))
    }

    static func spawnBombShockwave(at origin: CGPoint, worldSize: CGSize, in parent: SKNode) {
        let maxRadius: CGFloat = 950

        let flash = SKSpriteNode(
            color: UIColor(red: 1.0, green: 0.64, blue: 0.22, alpha: 0.48),
            size: CGSize(width: worldSize.width + 800, height: worldSize.height + 800)
        )
        flash.position = CGPoint(x: worldSize.width * 0.5, y: worldSize.height * 0.5)
        flash.zPosition = 3850
        parent.addChild(flash)
        flash.run(SKAction.sequence([
            SKAction.fadeOut(withDuration: 0.45),
            SKAction.removeFromParent()
        ]))

        // Elliptical 2.5D ground-plane shockwave rings
        for (idx, delay) in [0.0, 0.08].enumerated() {
            let ring = SKShapeNode(ellipseOf: CGSize(width: 64, height: 42))
            ring.position = origin
            ring.fillColor = .clear
            ring.strokeColor = idx == 0
                ? UIColor(red: 1.0, green: 0.88, blue: 0.42, alpha: 0.96)
                : UIColor(red: 0.92, green: 0.32, blue: 0.0, alpha: 0.92)
            ring.lineWidth = idx == 0 ? 10 : 14
            ring.glowWidth = 8
            ring.zPosition = 3800
            parent.addChild(ring)

            let targetScale = maxRadius / 32.0
            ring.run(SKAction.sequence([
                SKAction.wait(forDuration: delay),
                SKAction.group([
                    SKAction.scale(to: targetScale, duration: 0.54),
                    SKAction.fadeOut(withDuration: 0.54)
                ]),
                SKAction.removeFromParent()
            ]))
        }
    }

    static func spawnFloatingText(_ text: String, at point: CGPoint, color: UIColor, in parent: SKNode) {
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.text = text
        label.fontSize = 15
        label.fontColor = color
        label.position = point
        label.zPosition = 3900
        parent.addChild(label)

        label.run(SKAction.sequence([
            SKAction.group([
                SKAction.moveBy(x: 0, y: 34, duration: 0.78),
                SKAction.sequence([
                    SKAction.wait(forDuration: 0.38),
                    SKAction.fadeOut(withDuration: 0.40)
                ])
            ]),
            SKAction.removeFromParent()
        ]))
    }

    static func spawnDeploymentFlash(at point: CGPoint, in parent: SKNode) {
        let ring = SKShapeNode(ellipseOf: CGSize(width: 58, height: 36))
        ring.position = point
        ring.fillColor = UIColor(red: 0.92, green: 0.32, blue: 0.0, alpha: 0.26)
        ring.strokeColor = UIColor(red: 1.0, green: 0.68, blue: 0.18, alpha: 0.92)
        ring.lineWidth = 3
        ring.zPosition = 3500
        parent.addChild(ring)

        ring.run(SKAction.sequence([
            SKAction.group([
                SKAction.scale(to: 1.55, duration: 0.30),
                SKAction.fadeOut(withDuration: 0.30)
            ]),
            SKAction.removeFromParent()
        ]))
    }
}
