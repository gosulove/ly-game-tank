import Foundation
import CoreGraphics
import SwiftUI

// MARK: - Direction

enum Direction: CaseIterable, Equatable {
    case up
    case down
    case left
    case right

    var vector: CGVector {
        switch self {
        case .up:    return CGVector(dx: 0, dy: 1)
        case .down:  return CGVector(dx: 0, dy: -1)
        case .left:  return CGVector(dx: -1, dy: 0)
        case .right: return CGVector(dx: 1, dy: 0)
        }
    }

    /// SpriteKit zRotation assuming base sprite faces UP (North).
    var zRotation: CGFloat {
        switch self {
        case .up:    return 0
        case .right: return -.pi / 2
        case .down:  return .pi
        case .left:  return .pi / 2
        }
    }

    var opposite: Direction {
        switch self {
        case .up:    return .down
        case .down:  return .up
        case .left:  return .right
        case .right: return .left
        }
    }
}

// MARK: - Tile Type

enum TileType: Int, Codable {
    case ground  = 0
    case brick   = 1
    case steel   = 2
    case sandbag = 3
    case water   = 4
    case bush    = 5
    case hqEagle = 9
}

// MARK: - Physics Categories

struct PhysicsCategory {
    static let none: UInt32         = 0
    static let player: UInt32       = 1 << 0
    static let enemy: UInt32        = 1 << 1
    static let boss: UInt32         = 1 << 2
    static let playerBullet: UInt32 = 1 << 3
    static let enemyBullet: UInt32  = 1 << 4
    static let brick: UInt32        = 1 << 5
    static let steel: UInt32        = 1 << 6
    static let sandbag: UInt32      = 1 << 7
    static let water: UInt32        = 1 << 8
    static let hq: UInt32           = 1 << 9
    static let pickup: UInt32       = 1 << 10
    static let worldBorder: UInt32  = 1 << 11

    static let tankBlockers: UInt32 = brick | steel | sandbag | water | hq | worldBorder
    static let bulletBlockers: UInt32 = brick | steel | sandbag | hq | worldBorder
}

// MARK: - Stage Map JSON Schema

struct GridCoord: Codable, Equatable {
    let col: Int
    let row: Int
}

struct PlayerStageConfig: Codable {
    let vehicleAsset: String
    let vehicleName: String
    let initialArmor: Int
    let maxArmorCap: Int
    let initialBombs: Int
    let maxBombs: Int
    let moveSpeedTilesPerSec: Double
    let fireCooldown: Double
    let bulletSpeedTilesPerSec: Double
    let bulletDamage: Int
}

struct EnemyUnitConfig: Codable {
    let asset: String
    let maxHealth: Int
    let moveSpeedTilesPerSec: Double
    let fireCooldown: Double
    let bulletSpeedTilesPerSec: Double
    let bulletDamage: Int
    let scoreValue: Int
}

struct EnemySetConfig: Codable {
    let scout: EnemyUnitConfig
    let medium: EnemyUnitConfig
}

struct WaveStageConfig: Codable {
    let spawnIntervalSeconds: Double
    let minSpawnIntervalSeconds: Double
    let maxConcurrentEnemies: Int
    let scoutRatio: Double
    let hpKitDropChance: Double
    let bombCrateDropChance: Double
    let hpKitHealAmount: Int
    let hpKitMaxBonus: Int
    let enemies: EnemySetConfig
}

struct BossStageConfig: Codable {
    let name: String
    let asset: String
    let maxHealth: Int
    let moveSpeedTilesPerSec: Double
    let spreadCooldown: Double
    let heavyChargeDuration: Double
    let heavyCooldown: Double
    let spreadBulletDamage: Int
    let heavyBulletDamage: Int
    let scoreValue: Int
}

struct StageMapData: Codable {
    let stageId: String
    let stageName: String
    let subtitle: String
    let bossTriggerSeconds: Double
    let gridColumns: Int
    let gridRows: Int
    let playerSpawn: GridCoord
    let hqPosition: GridCoord
    let enemySpawns: [GridCoord]
    let bossSpawn: GridCoord
    let playerConfig: PlayerStageConfig
    let waveConfig: WaveStageConfig
    let bossConfig: BossStageConfig
    let grid: [[Int]]
}

// MARK: - Pickup & Enemy Types

enum EnemyArchetype {
    case scout
    case medium
}

enum PickupType {
    case hpKit
    case bombCrate

    var assetName: String {
        switch self {
        case .hpKit:     return "item_hp_kit"
        case .bombCrate: return "item_bomb_crate"
        }
    }
}

// MARK: - Mission Status & Radar Blips

enum MissionOutcome: Equatable {
    case playing
    case paused
    case victory
    case defeat(reason: String)
}

enum RadarBlipKind {
    case player
    case hq
    case enemy
    case boss
    case pickup
}

struct RadarBlip: Identifiable {
    let id: String
    /// Normalized 0...1 coordinates where (0,0) is top-left and (1,1) is bottom-right.
    let normalizedX: CGFloat
    let normalizedY: CGFloat
    let kind: RadarBlipKind
}

// MARK: - Shared HUD Observable State

@MainActor
final class GameHUDState: ObservableObject {
    @Published var stageName: String = "STAGE 1-1"
    @Published var score: Int = 0
    @Published var armor: Int = 100
    @Published var maxArmor: Int = 100
    @Published var baseArmor: Int = 100
    @Published var bombs: Int = 2
    @Published var maxBombs: Int = 5

    @Published var bossCountdown: Double = 45.0
    @Published var isBossWarningActive: Bool = false
    @Published var isBossActive: Bool = false
    @Published var bossName: String = "IRON BEHEMOTH"
    @Published var bossHealth: Int = 900
    @Published var bossMaxHealth: Int = 900

    @Published var enemiesDestroyed: Int = 0
    @Published var elapsedSeconds: Double = 0.0
    @Published var outcome: MissionOutcome = .playing

    @Published var isMuted: Bool = false
    @Published var isDebugEnabled: Bool = false
    @Published var radarBlips: [RadarBlip] = []

    var formattedBossCountdown: String {
        let clamped = max(0, Int(ceil(bossCountdown)))
        let mins = clamped / 60
        let secs = clamped % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    var formattedScore: String {
        String(format: "%05d", score)
    }

    var formattedElapsedTime: String {
        let total = max(0, Int(elapsedSeconds))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    func reset(from stage: StageMapData) {
        stageName = stage.stageName
        score = 0
        armor = stage.playerConfig.initialArmor
        maxArmor = stage.playerConfig.initialArmor
        baseArmor = stage.playerConfig.initialArmor
        bombs = stage.playerConfig.initialBombs
        maxBombs = stage.playerConfig.maxBombs
        bossCountdown = stage.bossTriggerSeconds
        isBossWarningActive = false
        isBossActive = false
        bossName = stage.bossConfig.name
        bossHealth = stage.bossConfig.maxHealth
        bossMaxHealth = stage.bossConfig.maxHealth
        enemiesDestroyed = 0
        elapsedSeconds = 0.0
        outcome = .playing
        radarBlips = []
    }
}

// MARK: - Tactical Color Palette (SwiftUI)

enum TacticalPalette {
    static let oliveGreen  = Color(red: 62 / 255, green: 75 / 255, blue: 54 / 255)   // #3E4B36
    static let armorSteel  = Color(red: 35 / 255, green: 41 / 255, blue: 44 / 255)   // #23292C
    static let steelDeep   = Color(red: 19 / 255, green: 23 / 255, blue: 26 / 255)
    static let steelBorder = Color(red: 78 / 255, green: 90 / 255, blue: 98 / 255)
    static let rustBrick   = Color(red: 139 / 255, green: 74 / 255, blue: 47 / 255)  // #8B4A2F
    static let desertSand  = Color(red: 155 / 255, green: 130 / 255, blue: 91 / 255) // #9B825B
    static let alertOrange = Color(red: 230 / 255, green: 81 / 255, blue: 0 / 255)   // #E65100
    static let fireRed     = Color(red: 198 / 255, green: 36 / 255, blue: 28 / 255)
    static let medGreen    = Color(red: 48 / 255, green: 184 / 255, blue: 86 / 255)
    static let hudCream    = Color(red: 236 / 255, green: 230 / 255, blue: 214 / 255)
}
