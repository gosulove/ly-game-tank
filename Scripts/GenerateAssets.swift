#!/usr/bin/env swift
//
//  GenerateAssets.swift
//  LYGameTank
//
//  Offscreen CoreGraphics 2.5D Realistic Military Tactical Isometric asset renderer.
//  Run on macOS to regenerate default @1x/@2x/@3x PNG textures into GameAssets/:
//    xcrun --sdk macosx swift Scripts/GenerateAssets.swift GameAssets
//

import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// MARK: - Military Tactical Palette
struct Palette {
    static let oliveDark   = CGColor(red: 0.19, green: 0.24, blue: 0.16, alpha: 1)
    static let oliveBase   = CGColor(red: 0.243, green: 0.294, blue: 0.212, alpha: 1) // #3E4B36
    static let oliveLight  = CGColor(red: 0.34, green: 0.41, blue: 0.29, alpha: 1)

    static let steelDark   = CGColor(red: 0.09, green: 0.11, blue: 0.13, alpha: 1)
    static let steelBase   = CGColor(red: 0.137, green: 0.161, blue: 0.173, alpha: 1) // #23292C
    static let steelLight  = CGColor(red: 0.28, green: 0.32, blue: 0.35, alpha: 1)
    static let steelHi     = CGColor(red: 0.45, green: 0.50, blue: 0.54, alpha: 1)

    static let brickDark   = CGColor(red: 0.38, green: 0.18, blue: 0.11, alpha: 1)
    static let brickBase   = CGColor(red: 0.545, green: 0.290, blue: 0.184, alpha: 1) // #8B4A2F
    static let brickLight  = CGColor(red: 0.68, green: 0.39, blue: 0.26, alpha: 1)
    static let mortar      = CGColor(red: 0.24, green: 0.21, blue: 0.19, alpha: 1)

    static let desertDark  = CGColor(red: 0.46, green: 0.38, blue: 0.26, alpha: 1)
    static let desertBase  = CGColor(red: 0.608, green: 0.510, blue: 0.357, alpha: 1) // #9B825B
    static let desertLight = CGColor(red: 0.74, green: 0.64, blue: 0.47, alpha: 1)
    static let desertHi    = CGColor(red: 0.85, green: 0.77, blue: 0.60, alpha: 1)

    static let orangeAlert = CGColor(red: 0.902, green: 0.318, blue: 0.0, alpha: 1)   // #E65100
    static let orangeBright = CGColor(red: 1.0, green: 0.55, blue: 0.10, alpha: 1)
    static let medGreen    = CGColor(red: 0.18, green: 0.62, blue: 0.30, alpha: 1)
    static let medGreenHi  = CGColor(red: 0.34, green: 0.82, blue: 0.45, alpha: 1)
    static let waterDeep   = CGColor(red: 0.09, green: 0.22, blue: 0.30, alpha: 1)
    static let waterMid    = CGColor(red: 0.14, green: 0.33, blue: 0.43, alpha: 1)
    static let waterFoam   = CGColor(red: 0.38, green: 0.58, blue: 0.68, alpha: 0.65)
    static let gold        = CGColor(red: 0.90, green: 0.72, blue: 0.22, alpha: 1)
    static let white       = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
    static let shadow      = CGColor(red: 0, green: 0, blue: 0, alpha: 0.42)
}

func makeContext(width: Int, height: Int) -> CGContext {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
    guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace, bitmapInfo: bitmapInfo) else {
        fatalError("Unable to create CGContext")
    }
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high
    return ctx
}

func savePNG(_ ctx: CGContext, to url: URL) {
    guard let image = ctx.makeImage() else { fatalError("Failed to make CGImage") }
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fatalError("Failed to create PNG destination at \(url.path)")
    }
    CGImageDestinationAddImage(dest, image, nil)
    if !CGImageDestinationFinalize(dest) {
        fatalError("Failed to write PNG at \(url.path)")
    }
}

func fillRoundedRect(_ ctx: CGContext, _ rect: CGRect, radius: CGFloat, color: CGColor) {
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.setFillColor(color)
    ctx.addPath(path)
    ctx.fillPath()
}

func strokeRoundedRect(_ ctx: CGContext, _ rect: CGRect, radius: CGFloat, color: CGColor, lineWidth: CGFloat) {
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.setStrokeColor(color)
    ctx.setLineWidth(lineWidth)
    ctx.addPath(path)
    ctx.strokePath()
}

func renderMultiScale(baseDir: URL, name: String, baseSize: CGSize, draw: (CGContext, CGSize) -> Void) {
    let scales: [(String, CGFloat)] = [("", 1), ("@2x", 2), ("@3x", 3)]
    for (suffix, scale) in scales {
        let w = Int(baseSize.width * scale)
        let h = Int(baseSize.height * scale)
        let ctx = makeContext(width: w, height: h)
        ctx.scaleBy(x: scale, y: scale)
        draw(ctx, baseSize)
        let fileURL = baseDir.appendingPathComponent("\(name)\(suffix).png")
        savePNG(ctx, to: fileURL)
    }
}

// MARK: - Vehicle Renderers (Facing North / +Y in CGContext)

func drawTracks(_ ctx: CGContext, rect: CGRect, treadCount: Int) {
    fillRoundedRect(ctx, rect, radius: 3, color: Palette.steelDark)
    let step = rect.height / CGFloat(treadCount)
    ctx.setFillColor(Palette.steelLight)
    for i in 0..<treadCount {
        let y = rect.minY + CGFloat(i) * step + 1
        ctx.fill(CGRect(x: rect.minX + 1.5, y: y, width: rect.width - 3, height: max(1.2, step * 0.42)))
    }
    strokeRoundedRect(ctx, rect, radius: 3, color: Palette.steelBase, lineWidth: 1)
}

func drawPlayerDesertTank(_ ctx: CGContext, size: CGSize) {
    let w = size.width, h = size.height
    // Ground contact shadow (2.5D offset)
    fillRoundedRect(ctx, CGRect(x: w * 0.16, y: h * 0.08, width: w * 0.72, height: h * 0.72), radius: 8, color: Palette.shadow)

    // Left & Right Armored Tracks
    drawTracks(ctx, rect: CGRect(x: w * 0.13, y: h * 0.12, width: w * 0.17, height: h * 0.68), treadCount: 9)
    drawTracks(ctx, rect: CGRect(x: w * 0.70, y: h * 0.12, width: w * 0.17, height: h * 0.68), treadCount: 9)

    // Hull base (2.5D side bevel)
    fillRoundedRect(ctx, CGRect(x: w * 0.24, y: h * 0.14, width: w * 0.52, height: h * 0.64), radius: 6, color: Palette.desertDark)
    // Hull top deck
    fillRoundedRect(ctx, CGRect(x: w * 0.26, y: h * 0.18, width: w * 0.48, height: h * 0.58), radius: 5, color: Palette.desertBase)
    // Sloped glacis highlight
    fillRoundedRect(ctx, CGRect(x: w * 0.29, y: h * 0.56, width: w * 0.42, height: h * 0.18), radius: 3, color: Palette.desertLight)

    // Rear engine louvers
    ctx.setFillColor(Palette.steelDark)
    for i in 0..<3 {
        ctx.fill(CGRect(x: w * 0.32, y: h * (0.21 + CGFloat(i) * 0.045), width: w * 0.36, height: 2.2))
    }

    // Tactical orange front chevron stripe
    ctx.setFillColor(Palette.orangeAlert)
    ctx.fill(CGRect(x: w * 0.31, y: h * 0.70, width: w * 0.38, height: 3.0))

    // Dual 30mm Autocannons (Option 02 signature)
    for bx in [w * 0.41, w * 0.55] {
        ctx.setFillColor(Palette.steelDark)
        ctx.fill(CGRect(x: bx - 1.5, y: h * 0.55, width: 5.5, height: h * 0.40))
        ctx.setFillColor(Palette.steelLight)
        ctx.fill(CGRect(x: bx - 0.5, y: h * 0.56, width: 2.5, height: h * 0.36))
        // Muzzle brake
        ctx.setFillColor(Palette.steelHi)
        ctx.fill(CGRect(x: bx - 2.2, y: h * 0.90, width: 6.8, height: 4.5))
    }

    // Turret shadow + turret body
    fillRoundedRect(ctx, CGRect(x: w * 0.31, y: h * 0.31, width: w * 0.40, height: h * 0.32), radius: 7, color: Palette.shadow)
    fillRoundedRect(ctx, CGRect(x: w * 0.30, y: h * 0.34, width: w * 0.40, height: h * 0.31), radius: 7, color: Palette.desertDark)
    fillRoundedRect(ctx, CGRect(x: w * 0.32, y: h * 0.37, width: w * 0.36, height: h * 0.25), radius: 6, color: Palette.desertLight)
    strokeRoundedRect(ctx, CGRect(x: w * 0.30, y: h * 0.34, width: w * 0.40, height: h * 0.31), radius: 7, color: Palette.desertHi, lineWidth: 1)

    // Commander cupola hatch
    ctx.setFillColor(Palette.steelBase)
    ctx.fillEllipse(in: CGRect(x: w * 0.42, y: h * 0.43, width: w * 0.16, height: h * 0.14))
    ctx.setStrokeColor(Palette.desertHi)
    ctx.setLineWidth(1.2)
    ctx.strokeEllipse(in: CGRect(x: w * 0.42, y: h * 0.43, width: w * 0.16, height: h * 0.14))
}

func drawEnemyScout(_ ctx: CGContext, size: CGSize) {
    let w = size.width, h = size.height
    fillRoundedRect(ctx, CGRect(x: w * 0.18, y: h * 0.10, width: w * 0.66, height: h * 0.68), radius: 7, color: Palette.shadow)
    drawTracks(ctx, rect: CGRect(x: w * 0.17, y: h * 0.14, width: w * 0.15, height: h * 0.64), treadCount: 8)
    drawTracks(ctx, rect: CGRect(x: w * 0.68, y: h * 0.14, width: w * 0.15, height: h * 0.64), treadCount: 8)

    fillRoundedRect(ctx, CGRect(x: w * 0.27, y: h * 0.16, width: w * 0.46, height: h * 0.60), radius: 6, color: Palette.steelDark)
    fillRoundedRect(ctx, CGRect(x: w * 0.29, y: h * 0.20, width: w * 0.42, height: h * 0.54), radius: 5, color: Palette.steelBase)
    fillRoundedRect(ctx, CGRect(x: w * 0.32, y: h * 0.56, width: w * 0.36, height: h * 0.15), radius: 3, color: Palette.steelLight)

    // Single rapid light barrel
    ctx.setFillColor(Palette.steelDark)
    ctx.fill(CGRect(x: w * 0.465, y: h * 0.55, width: w * 0.07, height: h * 0.38))
    ctx.setFillColor(Palette.steelHi)
    ctx.fill(CGRect(x: w * 0.48, y: h * 0.57, width: w * 0.025, height: h * 0.34))

    // Angular recon turret
    fillRoundedRect(ctx, CGRect(x: w * 0.34, y: h * 0.34, width: w * 0.32, height: h * 0.28), radius: 6, color: Palette.oliveDark)
    fillRoundedRect(ctx, CGRect(x: w * 0.36, y: h * 0.37, width: w * 0.28, height: h * 0.22), radius: 5, color: Palette.oliveLight)

    // Hostile red-orange sensor stripe
    ctx.setFillColor(Palette.orangeAlert)
    ctx.fill(CGRect(x: w * 0.39, y: h * 0.46, width: w * 0.22, height: 3.5))
}

func drawEnemyMedium(_ ctx: CGContext, size: CGSize) {
    let w = size.width, h = size.height
    fillRoundedRect(ctx, CGRect(x: w * 0.13, y: h * 0.07, width: w * 0.76, height: h * 0.74), radius: 7, color: Palette.shadow)
    drawTracks(ctx, rect: CGRect(x: w * 0.12, y: h * 0.11, width: w * 0.19, height: h * 0.70), treadCount: 10)
    drawTracks(ctx, rect: CGRect(x: w * 0.69, y: h * 0.11, width: w * 0.19, height: h * 0.70), treadCount: 10)

    fillRoundedRect(ctx, CGRect(x: w * 0.24, y: h * 0.13, width: w * 0.52, height: h * 0.66), radius: 5, color: Palette.oliveDark)
    fillRoundedRect(ctx, CGRect(x: w * 0.27, y: h * 0.17, width: w * 0.46, height: h * 0.59), radius: 4, color: Palette.oliveBase)
    fillRoundedRect(ctx, CGRect(x: w * 0.30, y: h * 0.58, width: w * 0.40, height: h * 0.16), radius: 3, color: Palette.oliveLight)

    // Heavy main gun
    ctx.setFillColor(Palette.steelDark)
    ctx.fill(CGRect(x: w * 0.445, y: h * 0.56, width: w * 0.11, height: h * 0.39))
    ctx.setFillColor(Palette.steelLight)
    ctx.fill(CGRect(x: w * 0.47, y: h * 0.58, width: w * 0.04, height: h * 0.34))
    ctx.setFillColor(Palette.steelHi)
    ctx.fill(CGRect(x: w * 0.43, y: h * 0.90, width: w * 0.14, height: 5.5))

    // Armored turret
    fillRoundedRect(ctx, CGRect(x: w * 0.28, y: h * 0.32, width: w * 0.44, height: h * 0.33), radius: 8, color: Palette.steelDark)
    fillRoundedRect(ctx, CGRect(x: w * 0.30, y: h * 0.35, width: w * 0.40, height: h * 0.28), radius: 7, color: Palette.oliveLight)
    ctx.setFillColor(Palette.orangeAlert)
    ctx.fill(CGRect(x: w * 0.35, y: h * 0.46, width: w * 0.30, height: 4.0))
}

func drawBossIronBehemoth(_ ctx: CGContext, size: CGSize) {
    let w = size.width, h = size.height
    // Massive shadow
    fillRoundedRect(ctx, CGRect(x: w * 0.06, y: h * 0.05, width: w * 0.90, height: h * 0.78), radius: 12, color: Palette.shadow)

    // Quad heavy armored tracks
    drawTracks(ctx, rect: CGRect(x: w * 0.06, y: h * 0.09, width: w * 0.16, height: h * 0.72), treadCount: 14)
    drawTracks(ctx, rect: CGRect(x: w * 0.78, y: h * 0.09, width: w * 0.16, height: h * 0.72), treadCount: 14)

    // Heavy fortress hull
    fillRoundedRect(ctx, CGRect(x: w * 0.18, y: h * 0.11, width: w * 0.64, height: h * 0.69), radius: 10, color: Palette.steelDark)
    fillRoundedRect(ctx, CGRect(x: w * 0.21, y: h * 0.15, width: w * 0.58, height: h * 0.62), radius: 8, color: Palette.steelBase)
    strokeRoundedRect(ctx, CGRect(x: w * 0.21, y: h * 0.15, width: w * 0.58, height: h * 0.62), radius: 8, color: Palette.steelLight, lineWidth: 2)

    // Hazard orange warning stripes
    ctx.setFillColor(Palette.orangeAlert)
    ctx.fill(CGRect(x: w * 0.24, y: h * 0.68, width: w * 0.52, height: 5))
    ctx.fill(CGRect(x: w * 0.24, y: h * 0.18, width: w * 0.52, height: 4))

    // Left & Right secondary autocannon turrets
    for sx in [w * 0.25, w * 0.63] {
        ctx.setFillColor(Palette.steelDark)
        ctx.fill(CGRect(x: sx + w * 0.04, y: h * 0.58, width: w * 0.05, height: h * 0.30))
        fillRoundedRect(ctx, CGRect(x: sx, y: h * 0.48, width: w * 0.12, height: h * 0.15), radius: 4, color: Palette.steelLight)
    }

    // Center colossal Siege Cannon
    ctx.setFillColor(Palette.steelDark)
    ctx.fill(CGRect(x: w * 0.44, y: h * 0.52, width: w * 0.12, height: h * 0.44))
    ctx.setFillColor(Palette.steelHi)
    ctx.fill(CGRect(x: w * 0.47, y: h * 0.54, width: w * 0.045, height: h * 0.39))
    ctx.setFillColor(Palette.orangeAlert)
    ctx.fill(CGRect(x: w * 0.42, y: h * 0.89, width: w * 0.16, height: 7))

    // Main central heavy turret
    fillRoundedRect(ctx, CGRect(x: w * 0.31, y: h * 0.28, width: w * 0.38, height: h * 0.34), radius: 10, color: Palette.steelDark)
    fillRoundedRect(ctx, CGRect(x: w * 0.34, y: h * 0.31, width: w * 0.32, height: h * 0.28), radius: 8, color: Palette.steelLight)
    ctx.setFillColor(Palette.orangeBright)
    ctx.fillEllipse(in: CGRect(x: w * 0.43, y: h * 0.39, width: w * 0.14, height: h * 0.12))
}

func drawPickupCrate(_ ctx: CGContext, size: CGSize, isHP: Bool) {
    let w = size.width, h = size.height
    fillRoundedRect(ctx, CGRect(x: w * 0.14, y: h * 0.10, width: w * 0.74, height: h * 0.74), radius: 8, color: Palette.shadow)
    fillRoundedRect(ctx, CGRect(x: w * 0.12, y: h * 0.14, width: w * 0.76, height: h * 0.74), radius: 7, color: Palette.steelDark)
    let baseColor = isHP ? Palette.medGreen : Palette.orangeAlert
    let hiColor = isHP ? Palette.medGreenHi : Palette.orangeBright
    fillRoundedRect(ctx, CGRect(x: w * 0.16, y: h * 0.20, width: w * 0.68, height: h * 0.64), radius: 5, color: baseColor)
    strokeRoundedRect(ctx, CGRect(x: w * 0.16, y: h * 0.20, width: w * 0.68, height: h * 0.64), radius: 5, color: hiColor, lineWidth: 2)

    if isHP {
        ctx.setFillColor(Palette.white)
        ctx.fill(CGRect(x: w * 0.43, y: h * 0.31, width: w * 0.14, height: h * 0.42))
        ctx.fill(CGRect(x: w * 0.29, y: h * 0.45, width: w * 0.42, height: h * 0.14))
    } else {
        ctx.setFillColor(Palette.steelDark)
        ctx.fillEllipse(in: CGRect(x: w * 0.31, y: h * 0.32, width: w * 0.38, height: h * 0.38))
        ctx.setFillColor(Palette.gold)
        ctx.fillEllipse(in: CGRect(x: w * 0.56, y: h * 0.62, width: w * 0.14, height: h * 0.14))
    }
}

// MARK: - Tile Renderers

func drawGroundTile(_ ctx: CGContext, size: CGSize) {
    let w = size.width, h = size.height
    ctx.setFillColor(CGColor(red: 0.31, green: 0.28, blue: 0.22, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    ctx.setStrokeColor(CGColor(red: 0.25, green: 0.22, blue: 0.17, alpha: 0.45))
    ctx.setLineWidth(1)
    ctx.stroke(CGRect(x: 0.5, y: 0.5, width: w - 1, height: h - 1))
}

func drawBrickTile(_ ctx: CGContext, size: CGSize, damageLevel: Int) {
    let w = size.width, h = size.height
    ctx.setFillColor(Palette.mortar)
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    let rows = 4, cols = 2
    let rh = h / CGFloat(rows), cw = w / CGFloat(cols)
    for r in 0..<rows {
        let offset: CGFloat = (r % 2 == 1) ? cw * 0.5 : 0
        for c in -1...cols {
            if damageLevel >= 2 && (r + c) % 3 == 0 { continue }
            let bx = CGFloat(c) * cw + offset + 1.5
            let by = CGFloat(r) * rh + 1.5
            let rect = CGRect(x: bx, y: by, width: cw - 3, height: rh - 3)
            ctx.setFillColor(damageLevel == 0 ? Palette.brickBase : Palette.brickDark)
            ctx.fill(rect)
            ctx.setFillColor(Palette.brickLight)
            ctx.fill(CGRect(x: rect.minX, y: rect.maxY - 2.5, width: rect.width, height: 2.5))
        }
    }
    if damageLevel >= 1 {
        ctx.setStrokeColor(Palette.steelDark)
        ctx.setLineWidth(2.2)
        ctx.move(to: CGPoint(x: w * 0.2, y: h * 0.85))
        ctx.addLine(to: CGPoint(x: w * 0.5, y: h * 0.5))
        ctx.addLine(to: CGPoint(x: w * 0.82, y: h * 0.2))
        ctx.strokePath()
    }
}

func drawSteelTile(_ ctx: CGContext, size: CGSize) {
    let w = size.width, h = size.height
    fillRoundedRect(ctx, CGRect(x: 1, y: 1, width: w - 2, height: h - 2), radius: 4, color: Palette.steelDark)
    fillRoundedRect(ctx, CGRect(x: 3, y: 5, width: w - 6, height: h - 8), radius: 3, color: Palette.steelBase)
    fillRoundedRect(ctx, CGRect(x: 7, y: 9, width: w - 14, height: h - 16), radius: 2, color: Palette.steelLight)
    // X anti-tank cross girder
    ctx.setStrokeColor(Palette.steelHi)
    ctx.setLineWidth(3)
    ctx.move(to: CGPoint(x: 8, y: 10)); ctx.addLine(to: CGPoint(x: w - 8, y: h - 8))
    ctx.move(to: CGPoint(x: w - 8, y: 10)); ctx.addLine(to: CGPoint(x: 8, y: h - 8))
    ctx.strokePath()
}

func drawSandbagTile(_ ctx: CGContext, size: CGSize) {
    let w = size.width, h = size.height
    let bagPositions: [CGRect] = [
        CGRect(x: w * 0.06, y: h * 0.10, width: w * 0.44, height: h * 0.34),
        CGRect(x: w * 0.50, y: h * 0.10, width: w * 0.44, height: h * 0.34),
        CGRect(x: w * 0.24, y: h * 0.38, width: w * 0.52, height: h * 0.34),
        CGRect(x: w * 0.10, y: h * 0.62, width: w * 0.42, height: h * 0.30),
        CGRect(x: w * 0.48, y: h * 0.62, width: w * 0.42, height: h * 0.30)
    ]
    for r in bagPositions {
        fillRoundedRect(ctx, r.offsetBy(dx: 0, dy: -2), radius: 6, color: Palette.desertDark)
        fillRoundedRect(ctx, r, radius: 6, color: Palette.desertBase)
        strokeRoundedRect(ctx, r, radius: 6, color: Palette.desertLight, lineWidth: 1)
    }
}

func drawWaterTile(_ ctx: CGContext, size: CGSize) {
    let w = size.width, h = size.height
    ctx.setFillColor(Palette.waterDeep)
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    ctx.setFillColor(Palette.waterMid)
    ctx.fill(CGRect(x: 2, y: 2, width: w - 4, height: h - 4))
    ctx.setStrokeColor(Palette.waterFoam)
    ctx.setLineWidth(2)
    for y in [h * 0.28, h * 0.55, h * 0.78] {
        ctx.move(to: CGPoint(x: w * 0.14, y: y))
        ctx.addQuadCurve(to: CGPoint(x: w * 0.86, y: y), control: CGPoint(x: w * 0.5, y: y + 4))
        ctx.strokePath()
    }
}

func drawBushTile(_ ctx: CGContext, size: CGSize) {
    let w = size.width, h = size.height
    let clusters: [(CGFloat, CGFloat, CGFloat, CGColor)] = [
        (0.28, 0.30, 0.26, Palette.oliveDark),
        (0.68, 0.32, 0.24, Palette.oliveDark),
        (0.48, 0.56, 0.30, Palette.oliveBase),
        (0.26, 0.68, 0.22, Palette.oliveBase),
        (0.72, 0.68, 0.22, Palette.oliveLight),
        (0.48, 0.42, 0.22, Palette.oliveLight)
    ]
    for (cx, cy, r, col) in clusters {
        ctx.setFillColor(col)
        ctx.fillEllipse(in: CGRect(x: (cx - r) * w, y: (cy - r) * h, width: r * 2 * w, height: r * 2 * h))
    }
}

func drawHQTile(_ ctx: CGContext, size: CGSize, destroyed: Bool) {
    let w = size.width, h = size.height
    fillRoundedRect(ctx, CGRect(x: 2, y: 2, width: w - 4, height: h - 4), radius: 6, color: Palette.steelDark)
    fillRoundedRect(ctx, CGRect(x: 5, y: 6, width: w - 10, height: h - 10), radius: 5, color: destroyed ? Palette.brickDark : Palette.steelBase)
    if destroyed {
        ctx.setStrokeColor(Palette.orangeAlert)
        ctx.setLineWidth(3)
        ctx.move(to: CGPoint(x: 10, y: 10)); ctx.addLine(to: CGPoint(x: w - 10, y: h - 10))
        ctx.move(to: CGPoint(x: w - 10, y: 10)); ctx.addLine(to: CGPoint(x: 10, y: h - 10))
        ctx.strokePath()
    } else {
        // Golden Eagle Emblem
        ctx.setFillColor(Palette.gold)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: w * 0.50, y: h * 0.82))
        path.addLine(to: CGPoint(x: w * 0.84, y: h * 0.56))
        path.addLine(to: CGPoint(x: w * 0.64, y: h * 0.46))
        path.addLine(to: CGPoint(x: w * 0.72, y: h * 0.20))
        path.addLine(to: CGPoint(x: w * 0.50, y: h * 0.30))
        path.addLine(to: CGPoint(x: w * 0.28, y: h * 0.20))
        path.addLine(to: CGPoint(x: w * 0.36, y: h * 0.46))
        path.addLine(to: CGPoint(x: w * 0.16, y: h * 0.56))
        path.closeSubpath()
        ctx.addPath(path)
        ctx.fillPath()
        strokeRoundedRect(ctx, CGRect(x: 5, y: 6, width: w - 10, height: h - 10), radius: 5, color: Palette.gold, lineWidth: 1.5)
    }
}

func drawExplosionFrame(_ ctx: CGContext, size: CGSize, frame: Int) {
    let w = size.width, h = size.height
    let progress = CGFloat(frame + 1) / 4.0
    let radius = min(w, h) * (0.20 + progress * 0.28)
    let center = CGPoint(x: w * 0.5, y: h * 0.5)

    ctx.setFillColor(CGColor(red: 0.90, green: 0.32, blue: 0.0, alpha: 0.85 - progress * 0.3))
    ctx.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    let inner = radius * 0.65
    ctx.setFillColor(CGColor(red: 1.0, green: 0.76, blue: 0.18, alpha: 0.95 - progress * 0.3))
    ctx.fillEllipse(in: CGRect(x: center.x - inner, y: center.y - inner, width: inner * 2, height: inner * 2))
    if frame < 2 {
        let core = radius * 0.32
        ctx.setFillColor(Palette.white)
        ctx.fillEllipse(in: CGRect(x: center.x - core, y: center.y - core, width: core * 2, height: core * 2))
    }
}

// MARK: - Main Entry
let args = CommandLine.arguments
let outRootPath = args.count > 1 ? args[1] : "GameAssets"
let outRoot = URL(fileURLWithPath: outRootPath)
let vehiclesDir = outRoot.appendingPathComponent("Vehicles")
let tilesDir = outRoot.appendingPathComponent("Tiles")

renderMultiScale(baseDir: vehiclesDir, name: "player_desert_tank", baseSize: CGSize(width: 64, height: 64), draw: drawPlayerDesertTank)
renderMultiScale(baseDir: vehiclesDir, name: "enemy_scout", baseSize: CGSize(width: 64, height: 64), draw: drawEnemyScout)
renderMultiScale(baseDir: vehiclesDir, name: "enemy_medium", baseSize: CGSize(width: 64, height: 64), draw: drawEnemyMedium)
renderMultiScale(baseDir: vehiclesDir, name: "boss_iron_behemoth", baseSize: CGSize(width: 128, height: 128), draw: drawBossIronBehemoth)
renderMultiScale(baseDir: vehiclesDir, name: "item_hp_kit", baseSize: CGSize(width: 48, height: 48)) { drawPickupCrate($0, size: $1, isHP: true) }
renderMultiScale(baseDir: vehiclesDir, name: "item_bomb_crate", baseSize: CGSize(width: 48, height: 48)) { drawPickupCrate($0, size: $1, isHP: false) }

renderMultiScale(baseDir: tilesDir, name: "tile_ground", baseSize: CGSize(width: 48, height: 48), draw: drawGroundTile)
renderMultiScale(baseDir: tilesDir, name: "tile_brick_full", baseSize: CGSize(width: 48, height: 48)) { drawBrickTile($0, size: $1, damageLevel: 0) }
renderMultiScale(baseDir: tilesDir, name: "tile_brick_damaged", baseSize: CGSize(width: 48, height: 48)) { drawBrickTile($0, size: $1, damageLevel: 1) }
renderMultiScale(baseDir: tilesDir, name: "tile_brick_critical", baseSize: CGSize(width: 48, height: 48)) { drawBrickTile($0, size: $1, damageLevel: 2) }
renderMultiScale(baseDir: tilesDir, name: "tile_steel", baseSize: CGSize(width: 48, height: 48), draw: drawSteelTile)
renderMultiScale(baseDir: tilesDir, name: "tile_sandbag", baseSize: CGSize(width: 48, height: 48), draw: drawSandbagTile)
renderMultiScale(baseDir: tilesDir, name: "tile_water", baseSize: CGSize(width: 48, height: 48), draw: drawWaterTile)
renderMultiScale(baseDir: tilesDir, name: "tile_bush", baseSize: CGSize(width: 48, height: 48), draw: drawBushTile)
renderMultiScale(baseDir: tilesDir, name: "tile_hq_eagle", baseSize: CGSize(width: 48, height: 48)) { drawHQTile($0, size: $1, destroyed: false) }
renderMultiScale(baseDir: tilesDir, name: "tile_hq_destroyed", baseSize: CGSize(width: 48, height: 48)) { drawHQTile($0, size: $1, destroyed: true) }

for i in 0..<4 {
    renderMultiScale(baseDir: tilesDir, name: "fx_explosion_\(i)", baseSize: CGSize(width: 64, height: 64)) { drawExplosionFrame($0, size: $1, frame: i) }
}

print("Generated 2.5D military PNG assets in \(outRoot.path)")
