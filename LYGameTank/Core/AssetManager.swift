import Foundation
import SpriteKit
import UIKit

/// Unified hot-swappable asset loader for `GameAssets/Vehicles/` and `GameAssets/Tiles/`.
/// Automatically picks @3x / @2x / @1x PNGs from the bundle (or Documents/GameAssets override),
/// and provides a CoreGraphics procedural fallback so missing files never crash the game.
final class AssetManager {
    static let shared = AssetManager()

    enum AssetFolder: String {
        case vehicles = "GameAssets/Vehicles"
        case tiles    = "GameAssets/Tiles"
    }

    private var textureCache: [String: SKTexture] = [:]
    private let lock = NSLock()

    private init() {}

    func clearCache() {
        lock.lock()
        textureCache.removeAll()
        lock.unlock()
    }

    func vehicleTexture(named name: String, fallbackSize: CGSize = CGSize(width: 64, height: 64)) -> SKTexture {
        loadTexture(named: name, folder: .vehicles, fallbackSize: fallbackSize)
    }

    func tileTexture(named name: String, fallbackSize: CGSize = CGSize(width: 48, height: 48)) -> SKTexture {
        loadTexture(named: name, folder: .tiles, fallbackSize: fallbackSize)
    }

    func explosionTextures() -> [SKTexture] {
        (0..<4).map { idx in
            tileTexture(named: "fx_explosion_\(idx)", fallbackSize: CGSize(width: 64, height: 64))
        }
    }

    private func loadTexture(named name: String, folder: AssetFolder, fallbackSize: CGSize) -> SKTexture {
        let cacheKey = "\(folder.rawValue)/\(name)"
        lock.lock()
        if let cached = textureCache[cacheKey] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let preferredSuffixes = scaleSuffixOrder()
        var loadedImage: UIImage?

        // 1. Check Documents/GameAssets override (enables runtime drop-in skin testing)
        if let docsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            let folderURL = docsURL.appendingPathComponent(folder.rawValue, isDirectory: true)
            for (suffix, scale) in preferredSuffixes {
                let candidate = folderURL.appendingPathComponent("\(name)\(suffix).png")
                if let data = try? Data(contentsOf: candidate),
                   let img = UIImage(data: data, scale: scale) {
                    loadedImage = img
                    break
                }
            }
        }

        // 2. Load from App Bundle GameAssets folder reference (zero-code hot-swap)
        if loadedImage == nil {
            for (suffix, scale) in preferredSuffixes {
                if let url = Bundle.main.url(
                    forResource: "\(name)\(suffix)",
                    withExtension: "png",
                    subdirectory: folder.rawValue
                ),
                   let data = try? Data(contentsOf: url),
                   let img = UIImage(data: data, scale: scale) {
                    loadedImage = img
                    break
                }
            }
        }

        // 3. Fallback: Procedural CoreGraphics offscreen rendering (never crashes)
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

    // MARK: - Runtime Procedural Fallback Renderer

    private func renderProceduralFallback(named name: String, size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2.0
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)

        return renderer.image { context in
            let cg = context.cgContext
            let rect = CGRect(origin: .zero, size: size)

            switch name {
            case "player_desert_tank":
                drawFallbackTank(cg, rect: rect, hull: UIColor(red: 0.61, green: 0.51, blue: 0.36, alpha: 1), accent: UIColor(red: 0.90, green: 0.32, blue: 0, alpha: 1), dualBarrel: true)
            case "enemy_scout":
                drawFallbackTank(cg, rect: rect, hull: UIColor(red: 0.24, green: 0.28, blue: 0.30, alpha: 1), accent: UIColor(red: 0.90, green: 0.32, blue: 0, alpha: 1), dualBarrel: false)
            case "enemy_medium":
                drawFallbackTank(cg, rect: rect, hull: UIColor(red: 0.24, green: 0.29, blue: 0.21, alpha: 1), accent: UIColor(red: 0.90, green: 0.32, blue: 0, alpha: 1), dualBarrel: false)
            case "boss_iron_behemoth":
                drawFallbackBoss(cg, rect: rect)
            case "item_hp_kit":
                drawFallbackCrate(cg, rect: rect, color: UIColor(red: 0.18, green: 0.65, blue: 0.32, alpha: 1), isCross: true)
            case "item_bomb_crate":
                drawFallbackCrate(cg, rect: rect, color: UIColor(red: 0.90, green: 0.32, blue: 0, alpha: 1), isCross: false)
            case "tile_brick_full", "tile_brick_damaged", "tile_brick_critical":
                drawFallbackBrick(cg, rect: rect, damaged: name != "tile_brick_full")
            case "tile_steel":
                drawFallbackSteel(cg, rect: rect)
            case "tile_sandbag":
                UIColor(red: 0.61, green: 0.51, blue: 0.36, alpha: 1).setFill()
                UIBezierPath(roundedRect: rect.insetBy(dx: 3, dy: 4), cornerRadius: 8).fill()
            case "tile_water":
                UIColor(red: 0.13, green: 0.32, blue: 0.43, alpha: 1).setFill()
                cg.fill(rect)
            case "tile_bush":
                UIColor(red: 0.24, green: 0.35, blue: 0.20, alpha: 0.85).setFill()
                cg.fillEllipse(in: rect.insetBy(dx: 3, dy: 3))
            case "tile_hq_eagle", "tile_hq_destroyed":
                drawFallbackHQ(cg, rect: rect, destroyed: name == "tile_hq_destroyed")
            case "tile_ground":
                UIColor(red: 0.30, green: 0.27, blue: 0.22, alpha: 1).setFill()
                cg.fill(rect)
            default:
                // Explosion or generic radial spark
                UIColor(red: 0.95, green: 0.45, blue: 0.05, alpha: 0.9).setFill()
                cg.fillEllipse(in: rect.insetBy(dx: 6, dy: 6))
                UIColor(red: 1.0, green: 0.85, blue: 0.25, alpha: 0.95).setFill()
                cg.fillEllipse(in: rect.insetBy(dx: 16, dy: 16))
            }
        }
    }

    private func drawFallbackTank(_ cg: CGContext, rect: CGRect, hull: UIColor, accent: UIColor, dualBarrel: Bool) {
        let w = rect.width, h = rect.height
        UIColor(red: 0.11, green: 0.13, blue: 0.15, alpha: 1).setFill()
        UIBezierPath(roundedRect: CGRect(x: w * 0.12, y: h * 0.18, width: w * 0.18, height: h * 0.68), cornerRadius: 3).fill()
        UIBezierPath(roundedRect: CGRect(x: w * 0.70, y: h * 0.18, width: w * 0.18, height: h * 0.68), cornerRadius: 3).fill()

        hull.setFill()
        UIBezierPath(roundedRect: CGRect(x: w * 0.24, y: h * 0.20, width: w * 0.52, height: h * 0.62), cornerRadius: 5).fill()

        UIColor(red: 0.25, green: 0.29, blue: 0.32, alpha: 1).setFill()
        if dualBarrel {
            cg.fill(CGRect(x: w * 0.40, y: h * 0.05, width: w * 0.06, height: h * 0.42))
            cg.fill(CGRect(x: w * 0.54, y: h * 0.05, width: w * 0.06, height: h * 0.42))
        } else {
            cg.fill(CGRect(x: w * 0.45, y: h * 0.05, width: w * 0.10, height: h * 0.42))
        }

        hull.withAlphaComponent(0.95).setFill()
        UIBezierPath(roundedRect: CGRect(x: w * 0.32, y: h * 0.36, width: w * 0.36, height: h * 0.30), cornerRadius: 6).fill()
        accent.setFill()
        cg.fill(CGRect(x: w * 0.36, y: h * 0.26, width: w * 0.28, height: h * 0.05))
    }

    private func drawFallbackBoss(_ cg: CGContext, rect: CGRect) {
        let w = rect.width, h = rect.height
        UIColor(red: 0.14, green: 0.16, blue: 0.17, alpha: 1).setFill()
        UIBezierPath(roundedRect: CGRect(x: w * 0.08, y: h * 0.14, width: w * 0.84, height: h * 0.74), cornerRadius: 8).fill()
        UIColor(red: 0.90, green: 0.32, blue: 0, alpha: 1).setFill()
        cg.fill(CGRect(x: w * 0.20, y: h * 0.20, width: w * 0.60, height: h * 0.05))
        UIColor(red: 0.35, green: 0.40, blue: 0.44, alpha: 1).setFill()
        cg.fill(CGRect(x: w * 0.44, y: h * 0.03, width: w * 0.12, height: h * 0.42))
        cg.fill(CGRect(x: w * 0.24, y: h * 0.10, width: w * 0.06, height: h * 0.30))
        cg.fill(CGRect(x: w * 0.70, y: h * 0.10, width: w * 0.06, height: h * 0.30))
        UIColor(red: 1.0, green: 0.55, blue: 0.10, alpha: 1).setFill()
        cg.fillEllipse(in: CGRect(x: w * 0.42, y: h * 0.44, width: w * 0.16, height: h * 0.16))
    }

    private func drawFallbackCrate(_ cg: CGContext, rect: CGRect, color: UIColor, isCross: Bool) {
        color.setFill()
        UIBezierPath(roundedRect: rect.insetBy(dx: 5, dy: 5), cornerRadius: 6).fill()
        UIColor.white.setFill()
        if isCross {
            cg.fill(CGRect(x: rect.width * 0.42, y: rect.height * 0.24, width: rect.width * 0.16, height: rect.height * 0.52))
            cg.fill(CGRect(x: rect.width * 0.24, y: rect.height * 0.42, width: rect.width * 0.52, height: rect.height * 0.16))
        } else {
            cg.fillEllipse(in: rect.insetBy(dx: rect.width * 0.28, dy: rect.height * 0.28))
        }
    }

    private func drawFallbackBrick(_ cg: CGContext, rect: CGRect, damaged: Bool) {
        UIColor(red: 0.55, green: 0.29, blue: 0.18, alpha: 1).setFill()
        cg.fill(rect.insetBy(dx: 1, dy: 1))
        if damaged {
            UIColor.black.setStroke()
            cg.setLineWidth(2)
            cg.move(to: CGPoint(x: 6, y: 6))
            cg.addLine(to: CGPoint(x: rect.width - 6, y: rect.height - 6))
            cg.strokePath()
        }
    }

    private func drawFallbackSteel(_ cg: CGContext, rect: CGRect) {
        UIColor(red: 0.25, green: 0.29, blue: 0.32, alpha: 1).setFill()
        cg.fill(rect.insetBy(dx: 2, dy: 2))
        UIColor(red: 0.52, green: 0.58, blue: 0.62, alpha: 1).setStroke()
        cg.setLineWidth(3)
        cg.move(to: CGPoint(x: 6, y: 6))
        cg.addLine(to: CGPoint(x: rect.width - 6, y: rect.height - 6))
        cg.move(to: CGPoint(x: rect.width - 6, y: 6))
        cg.addLine(to: CGPoint(x: 6, y: rect.height - 6))
        cg.strokePath()
    }

    private func drawFallbackHQ(_ cg: CGContext, rect: CGRect, destroyed: Bool) {
        UIColor(red: 0.14, green: 0.16, blue: 0.18, alpha: 1).setFill()
        UIBezierPath(roundedRect: rect.insetBy(dx: 2, dy: 2), cornerRadius: 5).fill()
        if destroyed {
            UIColor(red: 0.90, green: 0.32, blue: 0, alpha: 1).setStroke()
            cg.setLineWidth(3)
            cg.move(to: CGPoint(x: 8, y: 8))
            cg.addLine(to: CGPoint(x: rect.width - 8, y: rect.height - 8))
            cg.strokePath()
        } else {
            UIColor(red: 0.92, green: 0.74, blue: 0.22, alpha: 1).setFill()
            cg.fillEllipse(in: rect.insetBy(dx: 10, dy: 10))
        }
    }
}
