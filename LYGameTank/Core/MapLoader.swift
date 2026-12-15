import Foundation

/// Loads free-coordinate unified 45° isometric JSON maps from `GameAssets/Maps/` (with Documents override and embedded fallback).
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
            worldWidth: 2200,
            worldHeight: 1760,
            playerSpawn: WorldPoint(x: 1310, y: 698),
            hqPosition: WorldPoint(x: 1545, y: 563),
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
                    RoadSegmentConfig(startX: 104, startY: 245, endX: 2096, endY: 1395, width: 178),
                    RoadSegmentConfig(startX: 104, startY: 1395, endX: 2096, endY: 245, width: 178),
                    RoadSegmentConfig(startX: 780, startY: 1565, endX: 1620, endY: 1080, width: 156)
                ],
                crosswalks: [
                    CrosswalkConfig(x: 970, y: 745, angleDeg: 30.0, width: 162),
                    CrosswalkConfig(x: 1230, y: 895, angleDeg: 30.0, width: 162),
                    CrosswalkConfig(x: 970, y: 895, angleDeg: -30.0, width: 162),
                    CrosswalkConfig(x: 1230, y: 745, angleDeg: -30.0, width: 162)
                ]
            ),
            canal: CanalConfig(
                originX: 728,
                originY: 1035,
                angleDeg: 30.0,
                length: 2800,
                width: 132,
                bridges: [
                    BridgeSpanConfig(offsetAlongCanal: 0, width: 204),
                    BridgeSpanConfig(offsetAlongCanal: 560, width: 184)
                ]
            ),
            craters: [
                CraterPlacement(x: 860, y: 650, scale: 1.10),
                CraterPlacement(x: 1325, y: 970, scale: 1.00),
                CraterPlacement(x: 1085, y: 615, scale: 1.05),
                CraterPlacement(x: 1095, y: 1035, scale: 1.15)
            ],
            barrels: [
                WorldPoint(x: 965, y: 570),
                WorldPoint(x: 1245, y: 1055)
            ],
            structures: [
                StructurePlacement(type: "brick_ruin", x: 1415, y: 430, hp: 3),
                StructurePlacement(type: "brick_ruin", x: 1690, y: 645, hp: 3),
                StructurePlacement(type: "sandbag", x: 1440, y: 625, hp: 2),
                StructurePlacement(type: "brick_ruin", x: 1100, y: 530, hp: 3),
                StructurePlacement(type: "brick_ruin", x: 1100, y: 1110, hp: 3),
                StructurePlacement(type: "hedgehog", x: 635, y: 925, hp: 999),
                StructurePlacement(type: "bush", x: 720, y: 685, hp: 0)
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
                scoutRatio: 0.56,
                hpKitDropChance: 0.34,
                bombCrateDropChance: 0.18,
                hpKitHealAmount: 25,
                hpKitMaxBonus: 25,
                enemies: EnemySetConfig(
                    scout: EnemyUnitConfig(
                        asset: "enemy_scout",
                        maxHealth: 46,
                        moveSpeed: 188,
                        fireCooldown: 1.75,
                        bulletSpeed: 490,
                        bulletDamage: 12,
                        scoreValue: 150
                    ),
                    medium: EnemyUnitConfig(
                        asset: "enemy_medium",
                        maxHealth: 98,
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
                maxHealth: 1000,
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
