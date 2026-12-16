import Foundation
import CoreGraphics

/// Loads free-coordinate unified 45° isometric JSON maps from `GameAssets/Maps/`
/// and strictly sanitizes all structure/crater/barrel placements against water canal,
/// asphalt road corridors, and mutual overlap so hot-swapped JSON maps never clip visually.
final class MapLoader {
    static let shared = MapLoader()
    private init() {}

    func loadStage(named fileName: String = "stage_1_1") -> StageMapData {
        let decoder = JSONDecoder()
        var loaded: StageMapData?

        if let docsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            let overrideURL = docsURL
                .appendingPathComponent("GameAssets/Maps", isDirectory: true)
                .appendingPathComponent("\(fileName).json")
            if let data = try? Data(contentsOf: overrideURL),
               let parsed = try? decoder.decode(StageMapData.self, from: data),
               parsed.worldWidth > 400, parsed.worldHeight > 400 {
                loaded = parsed
            }
        }

        if loaded == nil,
           let bundleURL = Bundle.main.url(
               forResource: fileName,
               withExtension: "json",
               subdirectory: "GameAssets/Maps"
           ),
           let data = try? Data(contentsOf: bundleURL),
           let parsed = try? decoder.decode(StageMapData.self, from: data),
           parsed.worldWidth > 400, parsed.worldHeight > 400 {
            loaded = parsed
        }

        return sanitizeNoBuildZones(loaded ?? Self.fallbackOperationCrossing())
    }

    // MARK: - Strict Water Canal & Asphalt Road Exclusion-Zone Validator

    private func sanitizeNoBuildZones(_ stage: StageMapData) -> StageMapData {
        let canal = stage.canal
        let canalRad = CGFloat(canal.angleDeg) * .pi / 180.0
        let canalNX = -sin(canalRad)
        let canalNY = cos(canalRad)
        let canalHalfW = CGFloat(canal.width) * 0.5

        func canalMargin(_ pt: CGPoint) -> CGFloat {
            let perp = abs((pt.x - CGFloat(canal.originX)) * canalNX + (pt.y - CGFloat(canal.originY)) * canalNY)
            return perp - canalHalfW
        }

        func minRoadMargin(_ pt: CGPoint) -> CGFloat {
            var best: CGFloat = .greatestFiniteMagnitude
            for seg in stage.roads.segments {
                let a = CGPoint(x: seg.startX, y: seg.startY)
                let b = CGPoint(x: seg.endX, y: seg.endY)
                let dx = b.x - a.x
                let dy = b.y - a.y
                let l2 = max(1.0, dx * dx + dy * dy)
                let t = max(0.0, min(1.0, ((pt.x - a.x) * dx + (pt.y - a.y) * dy) / l2))
                let proj = CGPoint(x: a.x + t * dx, y: a.y + t * dy)
                let d = hypot(pt.x - proj.x, pt.y - proj.y) - CGFloat(seg.width) * 0.5
                if d < best { best = d }
            }
            return best
        }

        var acceptedCircles: [(CGPoint, CGFloat)] = [
            (stage.hqPosition.cgPoint, 86),
            (stage.playerSpawn.cgPoint, 58)
        ]

        func isClear(_ pt: CGPoint, radius: CGFloat, canalPad: CGFloat, roadPad: CGFloat) -> Bool {
            if canalMargin(pt) < canalPad { return false }
            if minRoadMargin(pt) < roadPad { return false }
            for (otherPt, otherR) in acceptedCircles {
                if hypot(pt.x - otherPt.x, pt.y - otherPt.y) < (radius + otherR) * 0.72 {
                    return false
                }
            }
            return true
        }

        var cleanStructures: [StructurePlacement] = []
        for s in stage.structures {
            let pt = CGPoint(x: s.x, y: s.y)
            let r: CGFloat = (s.type == "brick_ruin") ? 92 : (s.type == "hedgehog" ? 50 : 60)
            if isClear(pt, radius: r, canalPad: r * 0.75, roadPad: r * 0.55) {
                cleanStructures.append(s)
                acceptedCircles.append((pt, r))
            }
        }

        var cleanCraters: [CraterPlacement] = []
        for c in stage.craters {
            let pt = CGPoint(x: c.x, y: c.y)
            if isClear(pt, radius: 52, canalPad: 62, roadPad: 46) {
                cleanCraters.append(c)
                acceptedCircles.append((pt, 52))
            }
        }

        var cleanBarrels: [WorldPoint] = []
        for b in stage.barrels ?? [] {
            let pt = b.cgPoint
            if isClear(pt, radius: 34, canalPad: 50, roadPad: 36) {
                cleanBarrels.append(b)
                acceptedCircles.append((pt, 34))
            }
        }

        return StageMapData(
            stageId: stage.stageId,
            stageName: stage.stageName,
            subtitle: stage.subtitle,
            bossTriggerSeconds: stage.bossTriggerSeconds,
            worldWidth: stage.worldWidth,
            worldHeight: stage.worldHeight,
            hqMaxHealth: stage.hqMaxHealth ?? 250,
            playerSpawn: stage.playerSpawn,
            hqPosition: stage.hqPosition,
            bossSpawn: stage.bossSpawn,
            enemySpawns: stage.enemySpawns,
            roads: stage.roads,
            canal: stage.canal,
            craters: cleanCraters,
            barrels: cleanBarrels,
            structures: cleanStructures,
            playerConfig: stage.playerConfig,
            waveConfig: stage.waveConfig,
            bossConfig: stage.bossConfig
        )
    }

    static func fallbackOperationCrossing() -> StageMapData {
        StageMapData(
            stageId: "1-1",
            stageName: "STAGE 1-1",
            subtitle: "OPERATION CROSSING",
            bossTriggerSeconds: 45.0,
            worldWidth: 2200,
            worldHeight: 1760,
            hqMaxHealth: 250,
            playerSpawn: WorldPoint(x: 1315, y: 696),
            hqPosition: WorldPoint(x: 1650, y: 502),
            bossSpawn: WorldPoint(x: 425, y: 1210),
            enemySpawns: [
                WorldPoint(x: 450, y: 1195),
                WorldPoint(x: 700, y: 1350),
                WorldPoint(x: 965, y: 1458)
            ],
            roads: RoadNetworkConfig(
                intersectionCenter: WorldPoint(x: 1100, y: 820),
                laneWidth: 178,
                segments: [
                    RoadSegmentConfig(startX: -285.6, startY: 20.0, endX: 2485.6, endY: 1620.0, width: 178),
                    RoadSegmentConfig(startX: -285.6, startY: 1620.0, endX: 1410.0, endY: 641.0, width: 178),
                    RoadSegmentConfig(startX: 346.9, startY: 1815.0, endX: 1585.2, endY: 1100.1, width: 156)
                ],
                crosswalks: [
                    CrosswalkConfig(x: 925, y: 719, angleDeg: 30.0, width: 164),
                    CrosswalkConfig(x: 1275, y: 921, angleDeg: 30.0, width: 164),
                    CrosswalkConfig(x: 925, y: 921, angleDeg: -30.0, width: 164),
                    CrosswalkConfig(x: 1275, y: 719, angleDeg: -30.0, width: 164)
                ]
            ),
            canal: CanalConfig(
                originX: 728,
                originY: 1035,
                angleDeg: 30.0,
                length: 4200,
                width: 132,
                bridges: [
                    BridgeSpanConfig(offsetAlongCanal: 0, width: 236),
                    BridgeSpanConfig(offsetAlongCanal: 560, width: 210)
                ]
            ),
            craters: [
                CraterPlacement(x: 925, y: 385, scale: 1.0),
                CraterPlacement(x: 1280, y: 380, scale: 0.95),
                CraterPlacement(x: 1545, y: 715, scale: 1.0)
            ],
            barrels: [
                WorldPoint(x: 980, y: 445),
                WorldPoint(x: 1510, y: 885)
            ],
            structures: [
                StructurePlacement(type: "sandbag", x: 1530, y: 572, hp: 3),
                StructurePlacement(type: "sandbag", x: 1515, y: 430, hp: 3),
                StructurePlacement(type: "sandbag", x: 1655, y: 655, hp: 3),
                StructurePlacement(type: "brick_ruin", x: 1100, y: 455, hp: 3),
                StructurePlacement(type: "brick_ruin", x: 1125, y: 1075, hp: 3),
                StructurePlacement(type: "hedgehog", x: 1245, y: 540, hp: 999),
                StructurePlacement(type: "bush", x: 1095, y: 245, hp: 0)
            ],
            playerConfig: PlayerStageConfig(
                vehicleAsset: "player_desert_tank",
                vehicleName: "DESERT LIGHT ASSAULT",
                initialArmor: 100,
                maxArmorCap: 250,
                initialBombs: 2,
                maxBombs: 5,
                moveSpeed: 275,
                fireCooldown: 0.18,
                bulletSpeed: 790,
                bulletDamage: 24
            ),
            waveConfig: WaveStageConfig(
                spawnIntervalSeconds: 2.7,
                minSpawnIntervalSeconds: 1.75,
                maxConcurrentEnemies: 6,
                scoutRatio: 0.54,
                hpKitDropChance: 0.30,
                bombCrateDropChance: 0.16,
                weaponPowerDropChance: 0.45,
                hpKitHealAmount: 25,
                hpKitMaxBonus: 25,
                enemies: EnemySetConfig(
                    scout: EnemyUnitConfig(
                        asset: "enemy_scout",
                        maxHealth: 82,
                        moveSpeed: 188,
                        fireCooldown: 1.75,
                        bulletSpeed: 490,
                        bulletDamage: 12,
                        scoreValue: 150
                    ),
                    medium: EnemyUnitConfig(
                        asset: "enemy_medium",
                        maxHealth: 220,
                        moveSpeed: 134,
                        fireCooldown: 2.05,
                        bulletSpeed: 470,
                        bulletDamage: 20,
                        scoreValue: 300
                    )
                )
            ),
            bossConfig: BossStageConfig(
                name: "IRON BEHEMOTH",
                asset: "boss_iron_behemoth",
                maxHealth: 3000,
                moveSpeed: 95,
                spreadCooldown: 2.25,
                heavyChargeDuration: 1.35,
                heavyCooldown: 5.2,
                spreadBulletDamage: 18,
                heavyBulletDamage: 36,
                scoreValue: 2500
            )
        )
    }
}
