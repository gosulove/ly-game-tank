import Foundation

/// Loads stage JSON maps from `GameAssets/Maps/` (or Documents override),
/// with an embedded Stage 1-1 fallback so missing JSON never prevents launch.
final class MapLoader {
    static let shared = MapLoader()
    private init() {}

    func loadStage(named fileName: String = "stage_1_1") -> StageMapData {
        let decoder = JSONDecoder()

        // 1. Optional runtime override inside Documents/GameAssets/Maps/
        if let docsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            let overrideURL = docsURL
                .appendingPathComponent("GameAssets/Maps", isDirectory: true)
                .appendingPathComponent("\(fileName).json")
            if let data = try? Data(contentsOf: overrideURL),
               let parsed = try? decoder.decode(StageMapData.self, from: data),
               isValid(parsed) {
                return parsed
            }
        }

        // 2. Load from App Bundle GameAssets/Maps/
        if let bundleURL = Bundle.main.url(
            forResource: fileName,
            withExtension: "json",
            subdirectory: "GameAssets/Maps"
        ),
           let data = try? Data(contentsOf: bundleURL),
           let parsed = try? decoder.decode(StageMapData.self, from: data),
           isValid(parsed) {
            return parsed
        }

        return Self.fallbackStage1_1()
    }

    private func isValid(_ stage: StageMapData) -> Bool {
        guard stage.gridRows > 0, stage.gridColumns > 0 else { return false }
        guard stage.grid.count == stage.gridRows else { return false }
        return stage.grid.allSatisfy { $0.count == stage.gridColumns }
    }

    static func fallbackStage1_1() -> StageMapData {
        StageMapData(
            stageId: "1-1",
            stageName: "STAGE 1-1",
            subtitle: "IRON FRONTIER",
            bossTriggerSeconds: 45.0,
            gridColumns: 13,
            gridRows: 15,
            playerSpawn: GridCoord(col: 4, row: 14),
            hqPosition: GridCoord(col: 6, row: 14),
            enemySpawns: [
                GridCoord(col: 1, row: 0),
                GridCoord(col: 6, row: 0),
                GridCoord(col: 11, row: 0)
            ],
            bossSpawn: GridCoord(col: 6, row: 1),
            playerConfig: PlayerStageConfig(
                vehicleAsset: "player_desert_tank",
                vehicleName: "DESERT LIGHT ASSAULT",
                initialArmor: 100,
                maxArmorCap: 250,
                initialBombs: 2,
                maxBombs: 5,
                moveSpeedTilesPerSec: 3.55,
                fireCooldown: 0.22,
                bulletSpeedTilesPerSec: 10.5,
                bulletDamage: 22
            ),
            waveConfig: WaveStageConfig(
                spawnIntervalSeconds: 3.1,
                minSpawnIntervalSeconds: 2.1,
                maxConcurrentEnemies: 5,
                scoutRatio: 0.58,
                hpKitDropChance: 0.28,
                bombCrateDropChance: 0.16,
                hpKitHealAmount: 25,
                hpKitMaxBonus: 25,
                enemies: EnemySetConfig(
                    scout: EnemyUnitConfig(
                        asset: "enemy_scout",
                        maxHealth: 40,
                        moveSpeedTilesPerSec: 2.85,
                        fireCooldown: 1.75,
                        bulletSpeedTilesPerSec: 7.6,
                        bulletDamage: 12,
                        scoreValue: 150
                    ),
                    medium: EnemyUnitConfig(
                        asset: "enemy_medium",
                        maxHealth: 88,
                        moveSpeedTilesPerSec: 1.95,
                        fireCooldown: 2.1,
                        bulletSpeedTilesPerSec: 7.2,
                        bulletDamage: 20,
                        scoreValue: 300
                    )
                )
            ),
            bossConfig: BossStageConfig(
                name: "IRON BEHEMOTH",
                asset: "boss_iron_behemoth",
                maxHealth: 900,
                moveSpeedTilesPerSec: 1.15,
                spreadCooldown: 2.4,
                heavyChargeDuration: 1.35,
                heavyCooldown: 5.5,
                spreadBulletDamage: 18,
                heavyBulletDamage: 36,
                scoreValue: 2500
            ),
            grid: [
                [0, 0, 0, 0, 2, 0, 0, 0, 2, 0, 0, 0, 0],
                [0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0],
                [0, 1, 1, 0, 3, 0, 0, 0, 3, 0, 1, 1, 0],
                [0, 0, 0, 0, 1, 1, 0, 1, 1, 0, 0, 0, 0],
                [5, 5, 1, 0, 0, 0, 0, 0, 0, 0, 1, 5, 5],
                [0, 0, 1, 2, 0, 3, 2, 3, 0, 2, 1, 0, 0],
                [4, 4, 0, 0, 0, 0, 0, 0, 0, 0, 0, 4, 4],
                [0, 0, 0, 1, 1, 5, 5, 5, 1, 1, 0, 0, 0],
                [0, 3, 0, 1, 0, 0, 0, 0, 0, 1, 0, 3, 0],
                [0, 1, 0, 0, 0, 2, 0, 2, 0, 0, 0, 1, 0],
                [5, 1, 1, 0, 3, 0, 0, 0, 3, 0, 1, 1, 5],
                [0, 0, 0, 0, 1, 0, 1, 0, 1, 0, 0, 0, 0],
                [0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0],
                [0, 0, 0, 0, 0, 1, 1, 1, 0, 0, 0, 0, 0],
                [0, 0, 0, 0, 0, 1, 9, 1, 0, 0, 0, 0, 0]
            ]
        )
    }
}
