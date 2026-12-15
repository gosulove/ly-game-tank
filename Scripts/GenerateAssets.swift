#!/usr/bin/env swift
//
//  GenerateAssets.swift
//  LYGameTank
//
//  macOS CoreGraphics fallback generator for 16-direction 2.5D isometric military PNGs.
//  Usage: xcrun --sdk macosx swift Scripts/GenerateAssets.swift GameAssets
//

import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

func makeContext(width: Int, height: Int) -> CGContext {
    let cs = CGColorSpaceCreateDeviceRGB()
    let info = CGImageAlphaInfo.premultipliedLast.rawValue
    guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: info) else {
        fatalError("Unable to create CGContext")
    }
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    return ctx
}

func savePNG(_ ctx: CGContext, to url: URL) {
    guard let image = ctx.makeImage() else { fatalError("Failed to create CGImage") }
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fatalError("Failed to create destination at \(url.path)")
    }
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}

func renderMultiScale(dir: URL, name: String, size: CGSize, draw: (CGContext, CGSize) -> Void) {
    for (suffix, scale) in [("", 1.0), ("@2x", 2.0), ("@3x", 3.0)] {
        let ctx = makeContext(width: Int(size.width * scale), height: Int(size.height * scale))
        ctx.scaleBy(x: scale, y: scale)
        draw(ctx, size)
        savePNG(ctx, to: dir.appendingPathComponent("\(name)\(suffix).png"))
    }
}

func drawIsoTank(_ ctx: CGContext, size: CGSize, angleRad: CGFloat, hull: CGColor, accent: CGColor, dual: Bool, isBoss: Bool) {
    let cx = size.width * 0.5
    let cy = size.height * 0.5
    ctx.saveGState()
    ctx.translateBy(x: cx, y: cy)
    ctx.scaleBy(x: 1.0, y: 0.72) // Isometric vertical foreshortening
    ctx.rotate(by: -angleRad)

    let hw = size.width * (isBoss ? 0.34 : 0.24)
    let hl = size.height * (isBoss ? 0.38 : 0.30)
    ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.35))
    ctx.fill(CGRect(x: -hw + 5, y: -hl - 5, width: hw * 2, height: hl * 2))

    ctx.setFillColor(hull)
    ctx.fill(CGRect(x: -hw, y: -hl, width: hw * 2, height: hl * 2))
    ctx.setFillColor(accent)
    ctx.fill(CGRect(x: -hw * 0.7, y: hl * 0.35, width: hw * 1.4, height: hl * 0.25))

    ctx.setFillColor(CGColor(red: 0.24, green: 0.28, blue: 0.32, alpha: 1))
    if dual {
        ctx.fill(CGRect(x: -hw * 0.35, y: 0, width: hw * 0.22, height: hl * 1.35))
        ctx.fill(CGRect(x: hw * 0.13, y: 0, width: hw * 0.22, height: hl * 1.35))
    } else {
        ctx.fill(CGRect(x: -hw * 0.16, y: 0, width: hw * 0.32, height: hl * 1.4))
    }
    ctx.restoreGState()
}

let args = CommandLine.arguments
let outRoot = URL(fileURLWithPath: args.count > 1 ? args[1] : "GameAssets")
let vehiclesDir = outRoot.appendingPathComponent("Vehicles")
let tilesDir = outRoot.appendingPathComponent("Tiles")

let desert = CGColor(red: 0.65, green: 0.55, blue: 0.38, alpha: 1)
let orange = CGColor(red: 0.90, green: 0.32, blue: 0.0, alpha: 1)
let scoutDark = CGColor(red: 0.18, green: 0.20, blue: 0.22, alpha: 1)
let crimson = CGColor(red: 0.72, green: 0.16, blue: 0.14, alpha: 1)
let olive = CGColor(red: 0.24, green: 0.30, blue: 0.21, alpha: 1)
let steel = CGColor(red: 0.19, green: 0.22, blue: 0.25, alpha: 1)

for i in 0..<16 {
    let idx = String(format: "%02d", i)
    let angle = CGFloat(i) * (.pi / 8.0)
    renderMultiScale(dir: vehiclesDir, name: "player_desert_tank_hull_\(idx)", size: CGSize(width: 92, height: 92)) {
        drawIsoTank($0, size: $1, angleRad: angle, hull: desert, accent: orange, dual: false, isBoss: false)
    }
    renderMultiScale(dir: vehiclesDir, name: "player_desert_tank_turret_\(idx)", size: CGSize(width: 92, height: 92)) {
        drawIsoTank($0, size: $1, angleRad: angle, hull: desert, accent: orange, dual: true, isBoss: false)
    }
    renderMultiScale(dir: vehiclesDir, name: "enemy_scout_\(idx)", size: CGSize(width: 84, height: 84)) {
        drawIsoTank($0, size: $1, angleRad: angle, hull: scoutDark, accent: crimson, dual: false, isBoss: false)
    }
    renderMultiScale(dir: vehiclesDir, name: "enemy_medium_\(idx)", size: CGSize(width: 94, height: 94)) {
        drawIsoTank($0, size: $1, angleRad: angle, hull: olive, accent: crimson, dual: false, isBoss: false)
    }
    renderMultiScale(dir: vehiclesDir, name: "boss_iron_behemoth_\(idx)", size: CGSize(width: 172, height: 172)) {
        drawIsoTank($0, size: $1, angleRad: angle, hull: steel, accent: orange, dual: true, isBoss: true)
    }
}

for (name, color) in [
    ("tile_ground", CGColor(red: 0.38, green: 0.34, blue: 0.27, alpha: 1)),
    ("prop_brick_ruin_full", CGColor(red: 0.56, green: 0.30, blue: 0.19, alpha: 1)),
    ("prop_brick_ruin_damaged", CGColor(red: 0.44, green: 0.23, blue: 0.14, alpha: 1)),
    ("prop_brick_ruin_critical", CGColor(red: 0.32, green: 0.17, blue: 0.11, alpha: 1)),
    ("prop_rubble", CGColor(red: 0.28, green: 0.24, blue: 0.20, alpha: 1)),
    ("prop_sandbag", desert),
    ("prop_hedgehog", steel),
    ("prop_bush", olive),
    ("prop_crater", CGColor(red: 0.14, green: 0.12, blue: 0.11, alpha: 1)),
    ("prop_hq_bunker", steel),
    ("prop_hq_destroyed", crimson)
] {
    renderMultiScale(dir: tilesDir, name: name, size: CGSize(width: 96, height: 96)) { ctx, sz in
        ctx.setFillColor(color)
        ctx.fill(CGRect(x: 10, y: 14, width: sz.width - 20, height: sz.height - 28))
    }
}
for f in 0..<4 {
    renderMultiScale(dir: tilesDir, name: "fx_explosion_\(f)", size: CGSize(width: 84, height: 84)) { ctx, sz in
        ctx.setFillColor(orange)
        ctx.fillEllipse(in: CGRect(x: 10, y: 10, width: sz.width - 20, height: sz.height - 20))
    }
}
print("Generated fallback 2.5D isometric PNG assets in \(outRoot.path)")
