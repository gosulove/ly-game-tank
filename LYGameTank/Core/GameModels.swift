import Foundation
import CoreGraphics
import SwiftUI

// MARK: - 360° Isometric Angle Helpers

enum IsoAngleMath {
    /// Converts a standard velocity/aim vector (dx, dy) in SpriteKit world coordinates
    /// into a 16-direction clockwise-from-North index (0 = North, 4 = East, 8 = South, 12 = West).
    static func directionIndex16(dx: CGFloat, dy: CGFloat) -> Int {
        guard hypot(dx, dy) > 0.001 else { return 0 }
        let cwFromNorth = atan2(dx, dy) // 0 at +Y, +pi/2 at +X, +-pi at -Y, -pi/2 at -X
        let positive = cwFromNorth < 0 ? (cwFromNorth + 2.0 * .pi) : cwFromNorth
        return Int((positive / (2.0 * .pi) * 16.0).rounded()) % 16
    }

    /// Converts a standard math angle (0 = East, +pi/2 = North) into a 16-direction index.
    static func directionIndex16(mathAngle: CGFloat) -> Int {
        directionIndex16(dx: cos(mathAngle), dy: sin(mathAngle))
    }

    /// Shortest signed angular delta from `current` to `target` in [-pi, pi].
    static func shortestAngleDelta(from current: CGFloat, to target: CGFloat) -> CGFloat {
        var diff = (target - current).truncatingRemainder(dividingBy: 2.0 * .pi)
        if diff > .pi { diff -= 2.0 * .pi }
        if diff < -.pi { diff += 2.0 * .pi }
        return diff
    }

    /// Dynamic 2.5D depth sorting: lower Y (closer to camera) renders in front.
    static func dynamicZ(forY y: CGFloat, bias: CGFloat = 0) -> CGFloat {
        2200.0 - y * 0.5 + bias
    }
}

// MARK: - 8-Direction Realistic 2.5D Tank Compass & Calibrated Muzzle Tips

enum Direction8: Int, CaseIterable {
    case n = 0
    case ne
    case e
    case se
    case s
    case sw
    case w
    case nw

    var assetSuffix: String {
        switch self {
        case .n:  return "n"
        case .ne: return "ne"
        case .e:  return "e"
        case .se: return "se"
        case .s:  return "s"
        case .sw: return "sw"
        case .w:  return "w"
        case .nw: return "nw"
        }
    }

    /// Maps any continuous math angle (0 = East, +pi/2 = North) to the nearest 8-way compass direction.
    static func from(mathAngle: CGFloat) -> Direction8 {
        let cwFromNorth = atan2(cos(mathAngle), sin(mathAngle))
        let positive = cwFromNorth < 0 ? (cwFromNorth + 2.0 * .pi) : cwFromNorth
        let idx = Int((positive / (2.0 * .pi) * 8.0).rounded()) % 8
        return Direction8(rawValue: idx) ?? .sw
    }

    /// Pixel-calibrated dual-30mm barrel muzzle tip local offsets on a 148x148 pt SpriteKit node.
    var dualMuzzleOffsets: (left: CGPoint, right: CGPoint) {
        switch self {
        case .n:  return (CGPoint(x: -6.0,  y:  49.0), CGPoint(x: -1.5,  y:  49.0))
        case .ne: return (CGPoint(x: 36.0,  y:  44.5), CGPoint(x: 41.5,  y:  40.5))
        case .e:  return (CGPoint(x: 56.0,  y:  15.5), CGPoint(x: 56.0,  y:  10.5))
        case .se: return (CGPoint(x: 46.0,  y:  -5.0), CGPoint(x: 41.5,  y:  -9.5))
        case .s:  return (CGPoint(x:  2.0,  y: -21.5), CGPoint(x: -3.5,  y: -21.5))
        case .sw: return (CGPoint(x: -41.5, y:  -9.5), CGPoint(x: -46.5, y:  -5.0))
        case .w:  return (CGPoint(x: -59.0, y:  12.5), CGPoint(x: -59.0, y:  17.0))
        case .nw: return (CGPoint(x: -44.0, y:  38.5), CGPoint(x: -39.0, y:  43.0))
        }
    }
}

// MARK: - Physics Categories (Continuous Rigid Body)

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
    static let fuelPipeline: UInt32 = 1 << 12

    static let tankPhysicalObstacles: UInt32 = brick | steel | sandbag | water | hq | worldBorder | fuelPipeline
}

// MARK: - Free-Coordinate Stage JSON Schema (STAGE 1-1 & STAGE 1-2)

struct WorldPoint: Codable, Equatable {
    let x: Double
    let y: Double

    var cgPoint: CGPoint { CGPoint(x: x, y: y) }
}

struct RoadSegmentConfig: Codable {
    let startX: Double
    let startY: Double
    let endX: Double
    let endY: Double
    let width: Double
}

struct CrosswalkConfig: Codable {
    let x: Double
    let y: Double
    let angleDeg: Double
    let width: Double
}

struct RoadNetworkConfig: Codable {
    let intersectionCenter: WorldPoint
    let laneWidth: Double
    let segments: [RoadSegmentConfig]
    let crosswalks: [CrosswalkConfig]
}

struct BridgeSpanConfig: Codable {
    let offsetAlongCanal: Double
    let width: Double
}

struct CanalConfig: Codable {
    let originX: Double
    let originY: Double
    let angleDeg: Double
    let length: Double
    let width: Double
    let bridges: [BridgeSpanConfig]
}

struct CraterPlacement: Codable {
    let x: Double
    let y: Double
    let scale: Double
}

struct StructurePlacement: Codable {
    let type: String // "brick_ruin", "sandbag", "hedgehog", "bush", "snow_container", "fuel_pipeline", "dragon_teeth"
    let x: Double
    let y: Double
    let hp: Int
}

struct PlayerStageConfig: Codable {
    let vehicleAsset: String
    let vehicleName: String
    let initialArmor: Int
    let maxArmorCap: Int
    let initialBombs: Int
    let maxBombs: Int
    let moveSpeed: Double
    let fireCooldown: Double
    let bulletSpeed: Double
    let bulletDamage: Int
}

struct EnemyUnitConfig: Codable {
    let asset: String
    let maxHealth: Int
    let moveSpeed: Double
    let fireCooldown: Double
    let bulletSpeed: Double
    let bulletDamage: Int
    let scoreValue: Int
}

struct EnemySetConfig: Codable {
    let scout: EnemyUnitConfig
    let medium: EnemyUnitConfig
    let snowBuggy: EnemyUnitConfig?
    let flameTank: EnemyUnitConfig?
    let jammerTruck: EnemyUnitConfig?
    let rocketCarrier: EnemyUnitConfig?
    let flakHalftrack: EnemyUnitConfig?
}

struct WaveStageConfig: Codable {
    let spawnIntervalSeconds: Double
    let minSpawnIntervalSeconds: Double
    let maxConcurrentEnemies: Int
    let scoutRatio: Double
    let hpKitDropChance: Double
    let bombCrateDropChance: Double
    let weaponPowerDropChance: Double?
    let hpKitHealAmount: Int
    let hpKitMaxBonus: Int
    let enemies: EnemySetConfig
}

struct BossStageConfig: Codable {
    let name: String
    let asset: String
    let maxHealth: Int
    let moveSpeed: Double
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
    let theme: String?
    let bossTriggerSeconds: Double
    let worldWidth: Double
    let worldHeight: Double
    let hqMaxHealth: Int?
    let hqAsset: String?
    let hqDestroyedAsset: String?
    let groundTileAsset: String?
    let crosswalkTileAsset: String?
    let playerSpawn: WorldPoint
    let hqPosition: WorldPoint
    let bossSpawn: WorldPoint
    let enemySpawns: [WorldPoint]
    let roads: RoadNetworkConfig
    let railways: [RoadSegmentConfig]?
    let railCrossings: [WorldPoint]?
    let canal: CanalConfig?
    let craters: [CraterPlacement]
    let barrels: [WorldPoint]?
    let structures: [StructurePlacement]
    let playerConfig: PlayerStageConfig
    let waveConfig: WaveStageConfig
    let bossConfig: BossStageConfig

    var isFrostRefinery: Bool {
        theme == "frost_refinery" || stageId == "1-2"
    }

    var hasPolarRoster: Bool {
        waveConfig.enemies.snowBuggy != nil
    }
}

// MARK: - Gameplay Enums

enum EnemyArchetype: String, CaseIterable {
    case scout
    case medium
    case snowBuggy
    case flameTank
    case jammerTruck
    case rocketCarrier
    case flakHalftrack
}

enum PickupType {
    case hpKit
    case bombCrate
    case weaponPower

    var assetName: String {
        switch self {
        case .hpKit:       return "item_hp_kit"
        case .bombCrate:   return "item_bomb_crate"
        case .weaponPower: return "item_weapon_power"
        }
    }
}

/// Irreversible terminal outcome lock inside BattleScene so victory can NEVER be overwritten by defeat.
enum StageOutcome: Equatable {
    case victory
    case defeat(reason: String)
}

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

// MARK: - Isolated 15Hz Mini-Radar State (Prevents Full HUD Re-Renders)

@MainActor
final class RadarHUDState: ObservableObject {
    @Published var blips: [RadarBlip] = []
}

// MARK: - Shared HUD Observable State

@MainActor
final class GameHUDState: ObservableObject {
    @Published var stageId: String = "1-1"
    @Published var stageName: String = "STAGE 1-1"
    @Published var stageSubtitle: String = "OPERATION CROSSING"
    @Published var selectedStageFile: String = "stage_1_1"
    @Published var isShowingBriefing: Bool = true
    @Published var isFrostStage: Bool = false

    @Published var score: Int = 0
    @Published var armor: Int = 100
    @Published var maxArmor: Int = 100
    @Published var baseArmor: Int = 100
    @Published var bombs: Int = 2
    @Published var maxBombs: Int = 5

    @Published var weaponLevel: Int = 1
    @Published var hqHealth: Int = 250
    @Published var hqMaxHealth: Int = 250
    @Published var hqUnderAttackFlash: Bool = false

    @Published var bossCountdown: Double = 45.0
    @Published var isBossWarningActive: Bool = false
    @Published var isBossActive: Bool = false
    @Published var isBossEnraged: Bool = false
    @Published var bossName: String = "IRON BEHEMOTH"
    @Published var bossHealth: Int = 3000
    @Published var bossMaxHealth: Int = 3000

    @Published var enemiesDestroyed: Int = 0
    @Published var elapsedSeconds: Double = 0.0
    @Published var outcome: MissionOutcome = .playing

    @Published var isMuted: Bool = false
    @Published var isDebugEnabled: Bool = false

    /// Separate observable object updated at 15 Hz so only MiniRadarView invalidates.
    let radarState = RadarHUDState()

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
        stageId = stage.stageId
        stageName = stage.stageName
        stageSubtitle = stage.subtitle
        selectedStageFile = (stage.stageId == "1-2") ? "stage_1_2" : "stage_1_1"
        isFrostStage = stage.isFrostRefinery
        score = 0
        armor = stage.playerConfig.initialArmor
        maxArmor = stage.playerConfig.initialArmor
        baseArmor = stage.playerConfig.initialArmor
        bombs = stage.playerConfig.initialBombs
        maxBombs = stage.playerConfig.maxBombs
        weaponLevel = 1
        let hqMax = stage.hqMaxHealth ?? 250
        hqHealth = hqMax
        hqMaxHealth = hqMax
        hqUnderAttackFlash = false
        bossCountdown = stage.bossTriggerSeconds
        isBossWarningActive = false
        isBossActive = false
        isBossEnraged = false
        bossName = stage.bossConfig.name
        bossHealth = stage.bossConfig.maxHealth
        bossMaxHealth = stage.bossConfig.maxHealth
        enemiesDestroyed = 0
        elapsedSeconds = 0.0
        outcome = .playing
        radarState.blips = []
    }
}

// MARK: - Tactical Military Palette (SwiftUI)

enum TacticalPalette {
    static let oliveGreen  = Color(red: 62 / 255, green: 75 / 255, blue: 54 / 255)   // #3E4B36
    static let armorSteel  = Color(red: 35 / 255, green: 41 / 255, blue: 44 / 255)   // #23292C
    static let steelDeep   = Color(red: 17 / 255, green: 21 / 255, blue: 24 / 255)
    static let steelBorder = Color(red: 86 / 255, green: 98 / 255, blue: 106 / 255)
    static let rustBrick   = Color(red: 139 / 255, green: 74 / 255, blue: 47 / 255)  // #8B4A2F
    static let desertSand  = Color(red: 155 / 255, green: 130 / 255, blue: 91 / 255) // #9B825B
    static let alertOrange = Color(red: 230 / 255, green: 81 / 255, blue: 0 / 255)   // #E65100
    static let fireRed     = Color(red: 204 / 255, green: 34 / 255, blue: 26 / 255)
    static let medGreen    = Color(red: 46 / 255, green: 186 / 255, blue: 88 / 255)
    static let hudCream    = Color(red: 238 / 255, green: 232 / 255, blue: 218 / 255)
}
