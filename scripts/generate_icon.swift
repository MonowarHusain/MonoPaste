#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Generates a 1024x1024 minimalist utilitarian macOS squircle clipboard icon
// in #0B0B0D (dark obsidian) and #007AFF (System Blue), then compiles AppIcon.icns.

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

    // Flip/scale to a normalized 1024x1024 coordinate space
    let scale = size / 1024.0
    ctx.scaleBy(x: scale, y: scale)

    // macOS standard icon safe inset (~100px on 1024 canvas)
    let iconRect = CGRect(x: 84, y: 84, width: 856, height: 856)
    let cornerRadius: CGFloat = 192

    // Background squircle (#0B0B0D)
    let squirclePath = CGPath(
        roundedRect: iconRect,
        cornerWidth: cornerRadius,
        cornerHeight: cornerRadius,
        transform: nil
    )
    ctx.setFillColor(red: 0x0B / 255.0, green: 0x0B / 255.0, blue: 0x0D / 255.0, alpha: 1.0)
    ctx.addPath(squirclePath)
    ctx.fillPath()

    // Subtle 1px-equivalent hairline border
    ctx.setStrokeColor(red: 1, green: 1, blue: 1, alpha: 0.14)
    ctx.setLineWidth(6)
    ctx.addPath(squirclePath)
    ctx.strokePath()

    // Clipboard body (#141417 with crisp white stroke)
    let boardRect = CGRect(x: 276, y: 210, width: 472, height: 560)
    let boardPath = CGPath(roundedRect: boardRect, cornerWidth: 68, cornerHeight: 68, transform: nil)
    ctx.setFillColor(red: 0x14 / 255.0, green: 0x14 / 255.0, blue: 0x17 / 255.0, alpha: 1.0)
    ctx.addPath(boardPath)
    ctx.fillPath()

    ctx.setStrokeColor(red: 1, green: 1, blue: 1, alpha: 0.90)
    ctx.setLineWidth(28)
    ctx.addPath(boardPath)
    ctx.strokePath()

    // Top clip clasp in macOS System Blue (#007AFF)
    let claspRect = CGRect(x: 392, y: 726, width: 240, height: 96)
    let claspPath = CGPath(roundedRect: claspRect, cornerWidth: 36, cornerHeight: 36, transform: nil)
    ctx.setFillColor(red: 0.0, green: 0x7A / 255.0, blue: 1.0, alpha: 1.0)
    ctx.addPath(claspPath)
    ctx.fillPath()

    // Minimalist clip lines (top bar in System Blue, lower bars in crisp gray)
    ctx.setLineCap(.round)

    // Line 1 (Active selection accent)
    ctx.setStrokeColor(red: 0.0, green: 0x7A / 255.0, blue: 1.0, alpha: 1.0)
    ctx.setLineWidth(36)
    ctx.move(to: CGPoint(x: 368, y: 590))
    ctx.addLine(to: CGPoint(x: 656, y: 590))
    ctx.strokePath()

    // Line 2
    ctx.setStrokeColor(red: 1, green: 1, blue: 1, alpha: 0.72)
    ctx.setLineWidth(32)
    ctx.move(to: CGPoint(x: 368, y: 472))
    ctx.addLine(to: CGPoint(x: 596, y: 472))
    ctx.strokePath()

    // Line 3
    ctx.setStrokeColor(red: 1, green: 1, blue: 1, alpha: 0.42)
    ctx.setLineWidth(32)
    ctx.move(to: CGPoint(x: 368, y: 354))
    ctx.addLine(to: CGPoint(x: 528, y: 354))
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
