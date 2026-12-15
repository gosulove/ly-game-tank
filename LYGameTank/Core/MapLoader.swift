import Foundation

/// Loads free-coordinate JSON stage maps from `GameAssets/Maps/` (with Documents override and embedded fallback).
final class MapLoader {
    static let shared = MapLoader()
    private init() {}

    func loadStage(named fileName: String = "stage_1_1") -> StageMapData {
        let decoder = JSONDecoder()

        if let docsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            let overrideURL = docsURL
                .appendingPathComponent("GameAssets/Maps", isDirectory: true)
                .appendingPathComponent("\(fileName).json")
            if let data = try? Data(contentsOf: overrideURL),
               let parsed = try? decoder.decode(StageMapData.self, from: data),
               parsed.worldWidth > 400, parsed.worldHeight > 400 {
                return parsed
            }
        }

        if let bundleURL = Bundle.main.url(
            forResource: fileName,
            withExtension: "json",
            subdirectory: "GameAssets/Maps"
        ),
           let data = try? Data(contentsOf: bundleURL),
           let parsed = try? decoder.decode(StageMapData.self, from: data),
           parsed.worldWidth > 400, parsed.worldHeight > 400 {
            return parsed
        }

        return Self.fallbackOperationCrossing()
    }

    static func fallbackOperationCrossing() -> StageMapData {
        StageMapData(
            stageId: "1-1",
            stageName: "STAGE 1-1",
            subtitle: "OPERATION CROSSING",
            bossTriggerSeconds: 45.0,
            worldWidth: 1600,
            worldHeight: 1320,
            playerSpawn: WorldPoint(x: 800, y: 370),
            hqPosition: WorldPoint(x: 800, y: 185),
            bossSpawn: WorldPoint(x: 800, y: 1190),
            enemySpawns: [
                WorldPoint(x: 300, y: 1185),
                WorldPoint(x: 800, y: 1185),
                WorldPoint(x: 1300, y: 1185)
            ],
            roads: RoadNetworkConfig(
                intersectionCenter: WorldPoint(x: 800, y: 580),
                laneWidth: 136,
                segments: [
                    RoadSegmentConfig(startX: 180, startY: 115, endX: 1420, endY: 1045, width: 136),
                    RoadSegmentConfig(startX: 1420, startY: 115, endX: 180, endY: 1045, width: 136),
                    RoadSegmentConfig(startX: 800, startY: 580, endX: 800, endY: 1280, width: 144)
                ],
                crosswalks: [
                    CrosswalkConfig(x: 688, y: 496, angleDeg: 36.87, width: 124),
                    CrosswalkConfig(x: 912, y: 664, angleDeg: 36.87, width: 124),
                    CrosswalkConfig(x: 912, y: 496, angleDeg: -36.87, width: 124),
                    CrosswalkConfig(x: 688, y: 664, angleDeg: -36.87, width: 124)
                ]
            ),
            canal: CanalConfig(
                centerY: 945,
                height: 112,
                bridges: [
                    BridgeSpanConfig(x: 315, width: 168),
                    BridgeSpanConfig(x: 800, width: 186),
                    BridgeSpanConfig(x: 1285, width: 168)
                ]
            ),
            craters: [
                CraterPlacement(x: 540, y: 420, scale: 1.05),
                CraterPlacement(x: 1065, y: 440, scale: 0.95),
                CraterPlacement(x: 640, y: 745, scale: 1.15),
                CraterPlacement(x: 975, y: 775, scale: 0.90)
            ],
            structures: [
                StructurePlacement(type: "brick_ruin", x: 655, y: 240, hp: 3),
                StructurePlacement(type: "brick_ruin", x: 945, y: 240, hp: 3),
                StructurePlacement(type: "sandbag", x: 800, y: 282, hp: 2),
                StructurePlacement(type: "brick_ruin", x: 530, y: 580, hp: 3),
                StructurePlacement(type: "brick_ruin", x: 1070, y: 580, hp: 3),
                StructurePlacement(type: "hedgehog", x: 680, y: 1045, hp: 999),
                StructurePlacement(type: "hedgehog", x: 920, y: 1045, hp: 999),
                StructurePlacement(type: "bush", x: 295, y: 595, hp: 0),
                StructurePlacement(type: "bush", x: 1305, y: 595, hp: 0)
            ],
            playerConfig: PlayerStageConfig(
                vehicleAsset: "player_desert_tank",
                vehicleName: "DESERT LIGHT ASSAULT",
                initialArmor: 100,
                maxArmorCap: 250,
                initialBombs: 2,
                maxBombs: 5,
                moveSpeed: 215,
                fireCooldown: 0.20,
                bulletSpeed: 620,
                bulletDamage: 22
            ),
            waveConfig: WaveStageConfig(
                spawnIntervalSeconds: 3.0,
                minSpawnIntervalSeconds: 2.0,
                maxConcurrentEnemies: 6,
                scoutRatio: 0.58,
                hpKitDropChance: 0.30,
                bombCrateDropChance: 0.16,
                hpKitHealAmount: 25,
                hpKitMaxBonus: 25,
                enemies: EnemySetConfig(
                    scout: EnemyUnitConfig(
                        asset: "enemy_scout",
                        maxHealth: 42,
                        moveSpeed: 152,
                        fireCooldown: 1.85,
                        bulletSpeed: 420,
                        bulletDamage: 12,
                        scoreValue: 150
                    ),
                    medium: EnemyUnitConfig(
                        asset: "enemy_medium",
                        maxHealth: 92,
                        moveSpeed: 106,
                        fireCooldown: 2.15,
                        bulletSpeed: 400,
                        bulletDamage: 20,
                        scoreValue: 300
                    )
                )
            ),
            bossConfig: BossStageConfig(
                name: "IRON BEHEMOTH",
                asset: "boss_iron_behemoth",
                maxHealth: 950,
                moveSpeed: 72,
                spreadCooldown: 2.35,
                heavyChargeDuration: 1.35,
                heavyCooldown: 5.4,
                spreadBulletDamage: 18,
                heavyBulletDamage: 36,
                scoreValue: 2500
            )
        )
    }
}
