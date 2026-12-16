import Foundation
import SpriteKit
import UIKit

/// Hot-swappable 2.5D Isometric Asset Loader for `GameAssets/Vehicles/` and `GameAssets/Tiles/`.
/// Supports 16-direction multi-angle isometric sprites (e.g. `player_desert_tank_hull_00` .. `_15`),
/// Retina @3x/@2x/@1x auto-selection, Documents/GameAssets override, and CoreGraphics runtime fallback.
final class AssetManager {
    static let shared = AssetManager()

    enum AssetFolder: String {
        case vehicles = "GameAssets/Vehicles"
        case tiles    = "GameAssets/Tiles"
        case stage2   = "GameAssets/Stage2"
    }

    private var textureCache: [String: SKTexture] = [:]
    private let lock = NSLock()

    private init() {}

    func clearCache() {
        lock.lock()
        textureCache.removeAll()
        lock.unlock()
    }

    /// Loads the 8-direction realistic player tank textures (`player_tank_n` .. `player_tank_nw`).
    func player8DirectionTextures(fallbackSize: CGSize = CGSize(width: 148, height: 148)) -> [Direction8: SKTexture] {
        var dict: [Direction8: SKTexture] = [:]
        for dir in Direction8.allCases {
            dict[dir] = vehicleTexture(named: "player_tank_\(dir.assetSuffix)", fallbackSize: fallbackSize)
        }
        return dict
    }

    /// Loads a 16-direction 2.5D isometric vehicle texture set (`<prefix>_00` .. `<prefix>_15`).
    func directionalVehicleTextures(prefix: String, fallbackSize: CGSize = CGSize(width: 92, height: 92)) -> [SKTexture] {
        (0..<16).map { idx in
            let name = String(format: "%@_%02d", prefix, idx)
            return vehicleTexture(named: name, fallbackSize: fallbackSize)
        }
    }

    func vehicleTexture(named name: String, fallbackSize: CGSize = CGSize(width: 92, height: 92)) -> SKTexture {
        loadTexture(named: name, folders: [.vehicles, .stage2], fallbackSize: fallbackSize)
    }

    func tileTexture(named name: String, fallbackSize: CGSize = CGSize(width: 96, height: 96)) -> SKTexture {
        loadTexture(named: name, folders: [.tiles, .stage2], fallbackSize: fallbackSize)
    }

    func stage2Texture(named name: String, fallbackSize: CGSize = CGSize(width: 128, height: 128)) -> SKTexture {
        loadTexture(named: name, folders: [.stage2, .tiles, .vehicles], fallbackSize: fallbackSize)
    }

    func explosionTextures() -> [SKTexture] {
        (0..<6).map { idx in
            tileTexture(named: "fx_explosion_\(idx)", fallbackSize: CGSize(width: 112, height: 112))
        }
    }

    private func loadTexture(named name: String, folders: [AssetFolder], fallbackSize: CGSize) -> SKTexture {
        let primaryFolder = folders.first ?? .tiles
        let cacheKey = "\(primaryFolder.rawValue)/\(name)"
        lock.lock()
        if let cached = textureCache[cacheKey] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let suffixes = scaleSuffixOrder()
        var loadedImage: UIImage?

        // 1. Optional runtime hot-swap override inside Documents/GameAssets/
        if let docsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            outerDocs: for folder in folders {
                let folderURL = docsURL.appendingPathComponent(folder.rawValue, isDirectory: true)
                for (suffix, scale) in suffixes {
                    let candidate = folderURL.appendingPathComponent("\(name)\(suffix).png")
                    if let data = try? Data(contentsOf: candidate),
                       let img = UIImage(data: data, scale: scale) {
                        loadedImage = img
                        break outerDocs
                    }
                }
            }
        }

        // 2. App Bundle GameAssets folder references
        if loadedImage == nil {
            outerBundle: for folder in folders {
                for (suffix, scale) in suffixes {
                    if let url = Bundle.main.url(
                        forResource: "\(name)\(suffix)",
                        withExtension: "png",
                        subdirectory: folder.rawValue
                    ),
                       let data = try? Data(contentsOf: url),
                       let img = UIImage(data: data, scale: scale) {
                        loadedImage = img
                        break outerBundle
                    }
                }
            }
        }

        // 3. Runtime CoreGraphics fallback (never crashes even if PNGs are missing)
        let finalImage = loadedImage ?? renderProceduralFallback(named: name, size: fallbackSize)
        let texture = SKTexture(image: finalImage)
        texture.filteringMode = .linear

        lock.lock()
        textureCache[cacheKey] = texture
        lock.unlock()
        return texture
    }

    private func scaleSuffixOrder() -> [(String, CGFloat)] {
        let scale: CGFloat
        if Thread.isMainThread {
            let windowScene = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .first
            scale = windowScene?.screen.scale ?? 3.0
        } else {
            scale = 3.0
        }
        if scale >= 3.0 {
            return [("@3x", 3.0), ("@2x", 2.0), ("", 1.0)]
        } else if scale >= 2.0 {
            return [("@2x", 2.0), ("@3x", 3.0), ("", 1.0)]
        } else {
            return [("", 1.0), ("@2x", 2.0), ("@3x", 3.0)]
        }
    }

    private func renderProceduralFallback(named name: String, size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2.0
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)

        return renderer.image { context in
            let cg = context.cgContext
            let rect = CGRect(origin: .zero, size: size)

            if name.hasPrefix("player_desert_tank") || name.hasPrefix("player_tank") {
                UIColor(red: 0.65, green: 0.55, blue: 0.38, alpha: 1).setFill()
                UIBezierPath(roundedRect: rect.insetBy(dx: 16, dy: 20), cornerRadius: 8).fill()
            } else if name.hasPrefix("enemy_scout") {
                UIColor(red: 0.72, green: 0.16, blue: 0.14, alpha: 1).setFill()
                UIBezierPath(roundedRect: rect.insetBy(dx: 18, dy: 22), cornerRadius: 8).fill()
            } else if name.hasPrefix("enemy_medium") {
                UIColor(red: 0.24, green: 0.30, blue: 0.21, alpha: 1).setFill()
                UIBezierPath(roundedRect: rect.insetBy(dx: 14, dy: 18), cornerRadius: 8).fill()
            } else if name.hasPrefix("enemy_snow") || name.hasPrefix("enemy_flame") || name.hasPrefix("enemy_jammer") || name.hasPrefix("enemy_rocket") || name.hasPrefix("enemy_flak") {
                UIColor(red: 0.72, green: 0.78, blue: 0.84, alpha: 1).setFill()
                UIBezierPath(roundedRect: rect.insetBy(dx: 16, dy: 20), cornerRadius: 8).fill()
            } else if name.hasPrefix("boss_frost_colossus") {
                UIColor(red: 0.74, green: 0.82, blue: 0.90, alpha: 1).setFill()
                UIBezierPath(roundedRect: rect.insetBy(dx: 14, dy: 18), cornerRadius: 12).fill()
                UIColor(red: 0.18, green: 0.76, blue: 1.0, alpha: 1).setFill()
                cg.fillEllipse(in: rect.insetBy(dx: size.width * 0.35, dy: size.height * 0.35))
            } else if name.hasPrefix("boss_iron_behemoth") {
                UIColor(red: 0.18, green: 0.22, blue: 0.25, alpha: 1).setFill()
                UIBezierPath(roundedRect: rect.insetBy(dx: 16, dy: 20), cornerRadius: 12).fill()
                UIColor(red: 0.90, green: 0.32, blue: 0, alpha: 1).setFill()
                cg.fillEllipse(in: rect.insetBy(dx: size.width * 0.35, dy: size.height * 0.35))
            } else if name == "item_hp_kit" {
                UIColor(red: 0.18, green: 0.68, blue: 0.32, alpha: 1).setFill()
                UIBezierPath(roundedRect: rect.insetBy(dx: 8, dy: 8), cornerRadius: 6).fill()
            } else if name == "item_bomb_crate" {
                UIColor(red: 0.90, green: 0.32, blue: 0, alpha: 1).setFill()
                UIBezierPath(roundedRect: rect.insetBy(dx: 8, dy: 8), cornerRadius: 6).fill()
            } else if name == "item_weapon_power" {
                UIColor(red: 0.16, green: 0.72, blue: 1.0, alpha: 1).setFill()
                UIBezierPath(roundedRect: rect.insetBy(dx: 8, dy: 8), cornerRadius: 6).fill()
                UIColor(red: 0.94, green: 0.76, blue: 0.22, alpha: 1).setStroke()
                UIBezierPath(roundedRect: rect.insetBy(dx: 8, dy: 8), cornerRadius: 6).stroke()
            } else if name.hasPrefix("prop_brick_ruin") {
                UIColor(red: 0.56, green: 0.30, blue: 0.19, alpha: 1).setFill()
                UIBezierPath(roundedRect: rect.insetBy(dx: 12, dy: 12), cornerRadius: 6).fill()
            } else if name.hasPrefix("prop_snow_container") {
                UIColor(red: 0.36, green: 0.42, blue: 0.38, alpha: 1).setFill()
                UIBezierPath(roundedRect: rect.insetBy(dx: 10, dy: 14), cornerRadius: 6).fill()
            } else if name == "prop_fuel_pipeline" {
                UIColor(red: 0.52, green: 0.56, blue: 0.60, alpha: 1).setFill()
                UIBezierPath(roundedRect: rect.insetBy(dx: 10, dy: 14), cornerRadius: 8).fill()
            } else if name == "prop_dragon_teeth" {
                UIColor(red: 0.68, green: 0.70, blue: 0.72, alpha: 1).setFill()
                cg.fill(rect.insetBy(dx: 14, dy: 14))
            } else if name == "prop_sandbag" {
                UIColor(red: 0.61, green: 0.51, blue: 0.36, alpha: 1).setFill()
                UIBezierPath(roundedRect: rect.insetBy(dx: 10, dy: 16), cornerRadius: 8).fill()
            } else if name == "prop_hedgehog" {
                UIColor(red: 0.32, green: 0.36, blue: 0.40, alpha: 1).setFill()
                cg.fill(rect.insetBy(dx: 14, dy: 14))
            } else if name == "prop_bush" {
                UIColor(red: 0.24, green: 0.36, blue: 0.20, alpha: 0.88).setFill()
                cg.fillEllipse(in: rect.insetBy(dx: 8, dy: 12))
            } else if name == "tile_snow_ground" {
                UIColor(red: 0.76, green: 0.80, blue: 0.84, alpha: 1).setFill()
                cg.fill(rect)
            } else if name == "tile_ground" {
                UIColor(red: 0.38, green: 0.34, blue: 0.27, alpha: 1).setFill()
                cg.fill(rect)
            } else if name.hasPrefix("prop_snow_hq") || name.hasPrefix("prop_hq") {
                UIColor(red: 0.25, green: 0.28, blue: 0.30, alpha: 1).setFill()
                UIBezierPath(roundedRect: rect.insetBy(dx: 14, dy: 16), cornerRadius: 8).fill()
            } else {
                UIColor(red: 0.95, green: 0.45, blue: 0.05, alpha: 0.9).setFill()
                cg.fillEllipse(in: rect.insetBy(dx: 8, dy: 8))
            }
        }
    }
}
