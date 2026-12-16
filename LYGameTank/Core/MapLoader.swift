import Foundation
import CoreGraphics

/// Loads free-coordinate unified 45° isometric JSON maps from `Levels/` or `GameAssets/Maps/`
/// and strictly sanitizes all structure/crater/barrel placements against water canals,
/// road corridors, freight rail lines, and mutual overlap so hot-swapped JSON maps never clip visually.
final class MapLoader {
    static let shared = MapLoader()
    private init() {}

    func loadStage(named fileName: String = "stage_1_1") -> StageMapData {
        let decoder = JSONDecoder()
        var loaded: StageMapData?

        let candidateDirs = ["Levels", "GameAssets/Maps"]

        if let docsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            for dir in candidateDirs {
                let overrideURL = docsURL
                    .appendingPathComponent(dir, isDirectory: true)
                    .appendingPathComponent("\(fileName).json")
                if let data = try? Data(contentsOf: overrideURL),
                   let parsed = try? decoder.decode(StageMapData.self, from: data),
                   parsed.worldWidth > 400, parsed.worldHeight > 400 {
                    loaded = parsed
                    break
                }
            }
        }

        if loaded == nil {
            for dir in candidateDirs {
                if let bundleURL = Bundle.main.url(
                    forResource: fileName,
                    withExtension: "json",
                    subdirectory: dir
                ),
                   let data = try? Data(contentsOf: bundleURL),
                   let parsed = try? decoder.decode(StageMapData.self, from: data),
                   parsed.worldWidth > 400, parsed.worldHeight > 400 {
                    loaded = parsed
                    break
                }
            }
        }

        let fallback = (fileName == "stage_1_2") ? Self.fallbackFrostboundRefinery() : Self.fallbackOperationCrossing()
        return sanitizeNoBuildZones(loaded ?? fallback)
    }

    // MARK: - Strict Water Canal, Railway & Road Exclusion-Zone Validator

    private func sanitizeNoBuildZones(_ stage: StageMapData) -> StageMapData {
        func canalMargin(_ pt: CGPoint) -> CGFloat {
            guard let canal = stage.canal else { return .greatestFiniteMagnitude }
            let canalRad = CGFloat(canal.angleDeg) * .pi / 180.0
            let canalNX = -sin(canalRad)
            let canalNY = cos(canalRad)
            let canalHalfW = CGFloat(canal.width) * 0.5
            let perp = abs((pt.x - CGFloat(canal.originX)) * canalNX + (pt.y - CGFloat(canal.originY)) * canalNY)
            return perp - canalHalfW
        }

        let corridorSegments: [RoadSegmentConfig] = stage.roads.segments + (stage.railways ?? [])

        func minCorridorMargin(_ pt: CGPoint) -> CGFloat {
            var best: CGFloat = .greatestFiniteMagnitude
            for seg in corridorSegments {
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
            (stage.hqPosition.cgPoint, 92),
            (stage.playerSpawn.cgPoint, 64)
        ]

        func isClear(_ pt: CGPoint, radius: CGFloat, canalPad: CGFloat, roadPad: CGFloat) -> Bool {
            if canalMargin(pt) < canalPad { return false }
            if minCorridorMargin(pt) < roadPad { return false }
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
            let r: CGFloat
            switch s.type {
            case "brick_ruin", "fuel_pipeline", "snow_container":
                r = 84
            case "dragon_teeth", "hedgehog":
                r = 56
            default:
                r = 60
            }
            if isClear(pt, radius: r, canalPad: r * 0.75, roadPad: r * 0.48) {
                cleanStructures.append(s)
                acceptedCircles.append((pt, r))
            }
        }

        var cleanCraters: [CraterPlacement] = []
        for c in stage.craters {
            let pt = CGPoint(x: c.x, y: c.y)
            if isClear(pt, radius: 52, canalPad: 62, roadPad: 42) {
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
            theme: stage.theme,
            bossTriggerSeconds: stage.bossTriggerSeconds,
            worldWidth: stage.worldWidth,
            worldHeight: stage.worldHeight,
            hqMaxHealth: stage.hqMaxHealth ?? 250,
            hqAsset: stage.hqAsset,
            hqDestroyedAsset: stage.hqDestroyedAsset,
            groundTileAsset: stage.groundTileAsset,
            crosswalkTileAsset: stage.crosswalkTileAsset,
            playerSpawn: stage.playerSpawn,
            hqPosition: stage.hqPosition,
            bossSpawn: stage.bossSpawn,
            enemySpawns: stage.enemySpawns,
            roads: stage.roads,
            railways: stage.railways,
            railCrossings: stage.railCrossings,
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
            theme: "urban_crossing",
            bossTriggerSeconds: 45.0,
            worldWidth: 2200,
            worldHeight: 1760,
            hqMaxHealth: 250,
            hqAsset: "prop_hq_bunker",
            hqDestroyedAsset: "prop_hq_destroyed",
            groundTileAsset: "tile_ground",
            crosswalkTileAsset: "tile_crosswalk_iso",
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
            railways: nil,
            railCrossings: nil,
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
                    ),
                    snowBuggy: nil,
                    flameTank: nil,
                    jammerTruck: nil,
                    rocketCarrier: nil,
                    flakHalftrack: nil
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

    static func fallbackFrostboundRefinery() -> StageMapData {
        let buggy = EnemyUnitConfig(asset: "enemy_snow_buggy", maxHealth: 110, moveSpeed: 225, fireCooldown: 1.45, bulletSpeed: 560, bulletDamage: 10, scoreValue: 180)
        let flame = EnemyUnitConfig(asset: "enemy_flame_tank", maxHealth: 285, moveSpeed: 128, fireCooldown: 2.15, bulletSpeed: 370, bulletDamage: 14, scoreValue: 340)
        let jammer = EnemyUnitConfig(asset: "enemy_jammer_truck", maxHealth: 195, moveSpeed: 142, fireCooldown: 2.50, bulletSpeed: 480, bulletDamage: 12, scoreValue: 380)
        let rocket = EnemyUnitConfig(asset: "enemy_rocket_carrier", maxHealth: 235, moveSpeed: 104, fireCooldown: 3.40, bulletSpeed: 440, bulletDamage: 24, scoreValue: 360)
        let flak = EnemyUnitConfig(asset: "enemy_flak_halftrack", maxHealth: 215, moveSpeed: 148, fireCooldown: 1.85, bulletSpeed: 540, bulletDamage: 11, scoreValue: 320)

        return StageMapData(
            stageId: "1-2",
            stageName: "STAGE 1-2",
            subtitle: "FROSTBOUND REFINERY",
            theme: "frost_refinery",
            bossTriggerSeconds: 50.0,
            worldWidth: 2200,
            worldHeight: 1760,
            hqMaxHealth: 280,
            hqAsset: "prop_snow_hq",
            hqDestroyedAsset: "prop_snow_hq_destroyed",
            groundTileAsset: "tile_snow_ground",
            crosswalkTileAsset: "tile_snow_rail_cross",
            playerSpawn: WorldPoint(x: 1100, y: 485),
            hqPosition: WorldPoint(x: 1100, y: 265),
            bossSpawn: WorldPoint(x: 1100, y: 1540),
            enemySpawns: [
                WorldPoint(x: 455, y: 1445),
                WorldPoint(x: 850, y: 1555),
                WorldPoint(x: 1350, y: 1555),
                WorldPoint(x: 1745, y: 1445)
            ],
            roads: RoadNetworkConfig(
                intersectionCenter: WorldPoint(x: 1100, y: 920),
                laneWidth: 168,
                segments: [
                    RoadSegmentConfig(startX: -220.0, startY: 157.9, endX: 2420.0, endY: 1682.1, width: 168),
                    RoadSegmentConfig(startX: -220.0, startY: 1682.1, endX: 2420.0, endY: 157.9, width: 168)
                ],
                crosswalks: []
            ),
            railways: [
                RoadSegmentConfig(startX: -220.0, startY: 497.9, endX: 2420.0, endY: 2022.1, width: 118),
                RoadSegmentConfig(startX: -220.0, startY: 2022.1, endX: 2420.0, endY: 497.9, width: 118)
            ],
            railCrossings: [
                WorldPoint(x: 1100, y: 920),
                WorldPoint(x: 806, y: 1090),
                WorldPoint(x: 1394, y: 1090),
                WorldPoint(x: 1100, y: 1260)
            ],
            canal: nil,
            craters: [
                CraterPlacement(x: 760, y: 420, scale: 1.0),
                CraterPlacement(x: 1440, y: 420, scale: 1.0)
            ],
            barrels: [],
            structures: [
                StructurePlacement(type: "fuel_pipeline", x: 345, y: 730, hp: 999),
                StructurePlacement(type: "fuel_pipeline", x: 1855, y: 730, hp: 999),
                StructurePlacement(type: "dragon_teeth", x: 915, y: 350, hp: 999),
                StructurePlacement(type: "dragon_teeth", x: 1285, y: 350, hp: 999),
                StructurePlacement(type: "snow_container", x: 1100, y: 695, hp: 3),
                StructurePlacement(type: "snow_container", x: 765, y: 545, hp: 3),
                StructurePlacement(type: "snow_container", x: 1435, y: 545, hp: 3)
            ],
            playerConfig: PlayerStageConfig(
                vehicleAsset: "player_desert_tank",
                vehicleName: "DESERT LIGHT ASSAULT",
                initialArmor: 110,
                maxArmorCap: 260,
                initialBombs: 2,
                maxBombs: 5,
                moveSpeed: 280,
                fireCooldown: 0.18,
                bulletSpeed: 790,
                bulletDamage: 24
            ),
            waveConfig: WaveStageConfig(
                spawnIntervalSeconds: 2.55,
                minSpawnIntervalSeconds: 1.65,
                maxConcurrentEnemies: 7,
                scoutRatio: 0.40,
                hpKitDropChance: 0.28,
                bombCrateDropChance: 0.16,
                weaponPowerDropChance: 0.46,
                hpKitHealAmount: 25,
                hpKitMaxBonus: 25,
                enemies: EnemySetConfig(
                    scout: buggy,
                    medium: flame,
                    snowBuggy: buggy,
                    flameTank: flame,
                    jammerTruck: jammer,
                    rocketCarrier: rocket,
                    flakHalftrack: flak
                )
            ),
            bossConfig: BossStageConfig(
                name: "FROST COLOSSUS",
                asset: "boss_frost_colossus",
                maxHealth: 3800,
                moveSpeed: 98,
                spreadCooldown: 2.35,
                heavyChargeDuration: 1.20,
                heavyCooldown: 5.0,
                spreadBulletDamage: 18,
                heavyBulletDamage: 42,
                scoreValue: 3500
            )
        )
    }
}
