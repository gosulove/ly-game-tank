import SpriteKit

// MARK: - Destructible Tile (Brick & Sandbag)

final class DestructibleTileNode: SKSpriteNode {
    let gridCoord: GridCoord
    let tileType: TileType
    private(set) var hitPoints: Int
    private let maxHitPoints: Int

    init(type: TileType, coord: GridCoord, tileSize: CGFloat) {
        self.tileType = type
        self.gridCoord = coord
        let initialHP = (type == .brick) ? 3 : 2
        self.hitPoints = initialHP
        self.maxHitPoints = initialHP

        let texName = (type == .brick) ? "tile_brick_full" : "tile_sandbag"
        let texture = AssetManager.shared.tileTexture(named: texName)
        super.init(texture: texture, color: .clear, size: CGSize(width: tileSize, height: tileSize))

        self.zPosition = 10
        self.name = (type == .brick) ? "brick_\(coord.col)_\(coord.row)" : "sandbag_\(coord.col)_\(coord.row)"

        let body = SKPhysicsBody(rectangleOf: CGSize(width: tileSize - 1, height: tileSize - 1))
        body.isDynamic = false
        body.categoryBitMask = (type == .brick) ? PhysicsCategory.brick : PhysicsCategory.sandbag
        body.collisionBitMask = PhysicsCategory.none
        body.contactTestBitMask = PhysicsCategory.playerBullet | PhysicsCategory.enemyBullet
        self.physicsBody = body
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Applies damage; returns true if the tile is completely destroyed.
    @discardableResult
    func applyDamage(_ amount: Int = 1) -> Bool {
        hitPoints -= amount
        if hitPoints <= 0 {
            return true
        }
        updateDamageVisual()
        run(SKAction.sequence([
            SKAction.colorize(with: .white, colorBlendFactor: 0.45, duration: 0.04),
            SKAction.colorize(withColorBlendFactor: 0.0, duration: 0.07)
        ]))
        return false
    }

    private func updateDamageVisual() {
        if tileType == .brick {
            if hitPoints == 2 {
                texture = AssetManager.shared.tileTexture(named: "tile_brick_damaged")
            } else if hitPoints == 1 {
                texture = AssetManager.shared.tileTexture(named: "tile_brick_critical")
            }
        } else if tileType == .sandbag {
            alpha = max(0.65, CGFloat(hitPoints) / CGFloat(maxHitPoints))
        }
    }
}

// MARK: - Indestructible Steel Barrier

final class SteelTileNode: SKSpriteNode {
    let gridCoord: GridCoord

    init(coord: GridCoord, tileSize: CGFloat) {
        self.gridCoord = coord
        let texture = AssetManager.shared.tileTexture(named: "tile_steel")
        super.init(texture: texture, color: .clear, size: CGSize(width: tileSize, height: tileSize))
        self.zPosition = 12
        self.name = "steel_\(coord.col)_\(coord.row)"

        let body = SKPhysicsBody(rectangleOf: CGSize(width: tileSize - 1, height: tileSize - 1))
        body.isDynamic = false
        body.categoryBitMask = PhysicsCategory.steel
        body.collisionBitMask = PhysicsCategory.none
        body.contactTestBitMask = PhysicsCategory.playerBullet | PhysicsCategory.enemyBullet
        self.physicsBody = body
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

// MARK: - Canal Waterway (Blocks Tanks, Shells Fly Over)

final class WaterTileNode: SKSpriteNode {
    let gridCoord: GridCoord

    init(coord: GridCoord, tileSize: CGFloat) {
        self.gridCoord = coord
        let texture = AssetManager.shared.tileTexture(named: "tile_water")
        super.init(texture: texture, color: .clear, size: CGSize(width: tileSize, height: tileSize))
        self.zPosition = 4
        self.name = "water_\(coord.col)_\(coord.row)"

        let body = SKPhysicsBody(rectangleOf: CGSize(width: tileSize - 2, height: tileSize - 2))
        body.isDynamic = false
        body.categoryBitMask = PhysicsCategory.water
        body.collisionBitMask = PhysicsCategory.none
        body.contactTestBitMask = PhysicsCategory.none
        self.physicsBody = body

        // Subtle water surface shimmer
        let shimmer = SKAction.sequence([
            SKAction.fadeAlpha(to: 0.88, duration: Double.random(in: 1.0...1.6)),
            SKAction.fadeAlpha(to: 1.0, duration: Double.random(in: 1.0...1.6))
        ])
        run(SKAction.repeatForever(shimmer))
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

// MARK: - Camouflage Bush Net (Semi-transparent Cover)

final class BushTileNode: SKSpriteNode {
    let gridCoord: GridCoord

    init(coord: GridCoord, tileSize: CGFloat) {
        self.gridCoord = coord
        let texture = AssetManager.shared.tileTexture(named: "tile_bush")
        super.init(texture: texture, color: .clear, size: CGSize(width: tileSize, height: tileSize))
        self.zPosition = 55 // Above tanks so vehicles pass underneath
        self.name = "bush_\(coord.col)_\(coord.row)"
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setVehicleUnderneath(_ covered: Bool) {
        let targetAlpha: CGFloat = covered ? 0.38 : 0.94
        if abs(alpha - targetAlpha) > 0.05 {
            removeAction(forKey: "bushFade")
            run(SKAction.fadeAlpha(to: targetAlpha, duration: 0.14), withKey: "bushFade")
        }
    }
}

// MARK: - Allied Command HQ Eagle Bunker

final class HQTileNode: SKSpriteNode {
    let gridCoord: GridCoord
    private(set) var isDestroyed: Bool = false

    init(coord: GridCoord, tileSize: CGFloat) {
        self.gridCoord = coord
        let texture = AssetManager.shared.tileTexture(named: "tile_hq_eagle")
        super.init(texture: texture, color: .clear, size: CGSize(width: tileSize, height: tileSize))
        self.zPosition = 14
        self.name = "hq_eagle"

        let body = SKPhysicsBody(rectangleOf: CGSize(width: tileSize - 2, height: tileSize - 2))
        body.isDynamic = false
        body.categoryBitMask = PhysicsCategory.hq
        body.collisionBitMask = PhysicsCategory.none
        body.contactTestBitMask = PhysicsCategory.enemyBullet | PhysicsCategory.playerBullet
        self.physicsBody = body
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func markDestroyed() {
        guard !isDestroyed else { return }
        isDestroyed = true
        texture = AssetManager.shared.tileTexture(named: "tile_hq_destroyed")
        physicsBody?.categoryBitMask = PhysicsCategory.none
    }
}
