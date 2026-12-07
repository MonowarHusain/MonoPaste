#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Generates a multi-layer depth-shaded 1024x1024 macOS squircle icon with subtle
// top rim highlight, minimalist clipboard glyph, and #007AFF System Blue accent,
// then compiles Resources/AppIcon.icns via iconutil.

let fileManager = FileManager.default
let currentDir = URL(fileURLWithPath: fileManager.currentDirectoryPath)
let resourcesDir = currentDir.appendingPathComponent("Resources", isDirectory: true)
let iconsetDir = resourcesDir.appendingPathComponent("AppIcon.iconset", isDirectory: true)
let icnsURL = resourcesDir.appendingPathComponent("AppIcon.icns")

try? fileManager.removeItem(at: iconsetDir)
try fileManager.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

func renderIconPNG(pixelSize: Int) -> Data? {
    let size = CGFloat(pixelSize)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: pixelSize * 4,
        bitsPerPixel: 32
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    guard let nsContext = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.current = nsContext
    let ctx = nsContext.cgContext

    let scale = size / 1024.0
    ctx.scaleBy(x: scale, y: scale)

    // macOS standard icon safe inset (~84px margin on 1024x1024 canvas)
    let iconRect = CGRect(x: 84, y: 84, width: 856, height: 856)
    let cornerRadius: CGFloat = 192
    let squirclePath = CGPath(
        roundedRect: iconRect,
        cornerWidth: cornerRadius,
        cornerHeight: cornerRadius,
        transform: nil
    )

    // Layer 1: Multi-stop obsidian depth gradient
    ctx.saveGState()
    ctx.addPath(squirclePath)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        CGColor(red: 0x1A / 255.0, green: 0x1A / 255.0, blue: 0x20 / 255.0, alpha: 1.0),
        CGColor(red: 0x0B / 255.0, green: 0x0B / 255.0, blue: 0x0D / 255.0, alpha: 1.0)
    ] as CFArray
    if let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            bgGradient,
            start: CGPoint(x: 512, y: 940),
            end: CGPoint(x: 512, y: 84),
            options: []
        )
    }

    // Layer 2: Subtle top ambient radial glow
    let glowColors = [
        CGColor(red: 0.0, green: 0x7A / 255.0, blue: 1.0, alpha: 0.16),
        CGColor(red: 0.0, green: 0x7A / 255.0, blue: 1.0, alpha: 0.0)
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            glow,
            startCenter: CGPoint(x: 512, y: 840),
            startRadius: 20,
            endCenter: CGPoint(x: 512, y: 740),
            endRadius: 520,
            options: []
        )
    }
    ctx.restoreGState()

    // Layer 3: Outer hairline border + top specular rim highlight
    ctx.setStrokeColor(red: 1, green: 1, blue: 1, alpha: 0.15)
    ctx.setLineWidth(6)
    ctx.addPath(squirclePath)
    ctx.strokePath()

    ctx.saveGState()
    let innerRimRect = iconRect.insetBy(dx: 4, dy: 4)
    let innerRimPath = CGPath(roundedRect: innerRimRect, cornerWidth: cornerRadius - 4, cornerHeight: cornerRadius - 4, transform: nil)
    ctx.addPath(innerRimPath)
    ctx.setStrokeColor(red: 1, green: 1, blue: 1, alpha: 0.24)
    ctx.setLineWidth(4)
    ctx.clip(to: CGRect(x: 84, y: 760, width: 856, height: 185))
    ctx.addPath(innerRimPath)
    ctx.strokePath()
    ctx.restoreGState()

    // Layer 4: Elevated Clipboard Card
    let boardRect = CGRect(x: 274, y: 204, width: 476, height: 564)
    let boardPath = CGPath(roundedRect: boardRect, cornerWidth: 70, cornerHeight: 70, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: CGColor(gray: 0, alpha: 0.55))
    ctx.setFillColor(red: 0x16 / 255.0, green: 0x16 / 255.0, blue: 0x1B / 255.0, alpha: 1.0)
    ctx.addPath(boardPath)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.setStrokeColor(red: 1, green: 1, blue: 1, alpha: 0.90)
    ctx.setLineWidth(26)
    ctx.addPath(boardPath)
    ctx.strokePath()

    // Layer 5: Top System Blue Clasp (#007AFF) with subtle top shine
    let claspRect = CGRect(x: 392, y: 722, width: 240, height: 96)
    let claspPath = CGPath(roundedRect: claspRect, cornerWidth: 36, cornerHeight: 36, transform: nil)
    ctx.saveGState()
    ctx.addPath(claspPath)
    ctx.clip()
    let claspColors = [
        CGColor(red: 0.16, green: 0.58, blue: 1.0, alpha: 1.0),
        CGColor(red: 0.0, green: 0x7A / 255.0, blue: 1.0, alpha: 1.0)
    ] as CFArray
    if let claspGrad = CGGradient(colorsSpace: colorSpace, colors: claspColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            claspGrad,
            start: CGPoint(x: 512, y: 818),
            end: CGPoint(x: 512, y: 722),
            options: []
        )
    }
    ctx.restoreGState()

    // Layer 6: Minimalist Content Lines
    ctx.setLineCap(.round)

    // Active selection line in System Blue
    ctx.setStrokeColor(red: 0.0, green: 0x7A / 255.0, blue: 1.0, alpha: 1.0)
    ctx.setLineWidth(38)
    ctx.move(to: CGPoint(x: 368, y: 586))
    ctx.addLine(to: CGPoint(x: 656, y: 586))
    ctx.strokePath()

    // Line 2
    ctx.setStrokeColor(red: 1, green: 1, blue: 1, alpha: 0.78)
    ctx.setLineWidth(32)
    ctx.move(to: CGPoint(x: 368, y: 468))
    ctx.addLine(to: CGPoint(x: 598, y: 468))
    ctx.strokePath()

    // Line 3
    ctx.setStrokeColor(red: 1, green: 1, blue: 1, alpha: 0.44)
    ctx.setLineWidth(32)
    ctx.move(to: CGPoint(x: 368, y: 350))
    ctx.addLine(to: CGPoint(x: 530, y: 350))
    ctx.strokePath()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let iconSpecs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (filename, px) in iconSpecs {
    guard let data = renderIconPNG(pixelSize: px) else {
        fputs("Failed to render \(filename)\n", stderr)
        exit(1)
    }
    let outURL = iconsetDir.appendingPathComponent(filename)
    try data.write(to: outURL, options: .atomic)
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetDir.path, "-o", icnsURL.path]
try process.run()
process.waitUntilExit()

if process.terminationStatus != 0 {
    fputs("iconutil failed with exit code \(process.terminationStatus)\n", stderr)
    exit(process.terminationStatus)
}

try? fileManager.removeItem(at: iconsetDir)
print("Generated \(icnsURL.path)")
