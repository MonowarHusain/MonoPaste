#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Renders a crisp Retina DMG installer background (600x400pt at 2x -> 1200x800px)
// in Apple Utilitarian styling with a directional install arrow.

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_dmg_bg.swift <output_png_path>\n", stderr)
    exit(1)
}

let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
let pixelWidth = 1200
let pixelHeight = 800

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: pixelWidth,
    pixelsHigh: pixelHeight,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: pixelWidth * 4,
    bitsPerPixel: 32
) else {
    exit(1)
}

// Configure 72-DPI logical size 600x400 so Finder treats it as a 2x Retina background
rep.size = NSSize(width: 600, height: 400)

NSGraphicsContext.saveGraphicsState()
guard let nsContext = NSGraphicsContext(bitmapImageRep: rep) else { exit(1) }
NSGraphicsContext.current = nsContext
let ctx = nsContext.cgContext

// Draw in 600x400 logical coordinate space (2x scale handled by NSBitmapImageRep size)
let bgRect = CGRect(x: 0, y: 0, width: 600, height: 400)
let colorSpace = CGColorSpaceCreateDeviceRGB()
let bgColors = [
    CGColor(red: 0xFB / 255.0, green: 0xFB / 255.0, blue: 0xFD / 255.0, alpha: 1.0),
    CGColor(red: 0xF0 / 255.0, green: 0xF2 / 255.0, blue: 0xF6 / 255.0, alpha: 1.0)
] as CFArray
if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
    ctx.drawLinearGradient(grad, start: CGPoint(x: 300, y: 400), end: CGPoint(x: 300, y: 0), options: [])
}

// Header title
let titleAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 18, weight: .semibold),
    .foregroundColor: NSColor(white: 0.12, alpha: 1.0)
]
let subtitleAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .medium),
    .foregroundColor: NSColor(white: 0.45, alpha: 1.0)
]

let titleStr = "Install MonoPaste" as NSString
let titleSize = titleStr.size(withAttributes: titleAttrs)
titleStr.draw(at: NSPoint(x: (600 - titleSize.width) / 2, y: 344), withAttributes: titleAttrs)

let subStr = "Drag MonoPaste.app into Applications" as NSString
let subSize = subStr.size(withAttributes: subtitleAttrs)
subStr.draw(at: NSPoint(x: (600 - subSize.width) / 2, y: 322), withAttributes: subtitleAttrs)

// Directional arrow centered between x=165 and x=435 around y=195
ctx.setStrokeColor(red: 0.0, green: 0x7A / 255.0, blue: 1.0, alpha: 0.85)
ctx.setLineWidth(3.5)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)

let arrowY: CGFloat = 195
ctx.move(to: CGPoint(x: 255, y: arrowY))
ctx.addLine(to: CGPoint(x: 342, y: arrowY))
ctx.strokePath()

ctx.move(to: CGPoint(x: 328, y: arrowY + 12))
ctx.addLine(to: CGPoint(x: 344, y: arrowY))
ctx.addLine(to: CGPoint(x: 328, y: arrowY - 12))
ctx.strokePath()

// Subtle footer hint
let footerAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.monospacedSystemFont(ofSize: 10, weight: .regular),
    .foregroundColor: NSColor(white: 0.50, alpha: 1.0)
]
let footerStr = "v2.0.0 · Universal (arm64 + x86_64) · MIT Open Source" as NSString
let footerSize = footerStr.size(withAttributes: footerAttrs)
footerStr.draw(at: NSPoint(x: (600 - footerSize.width) / 2, y: 26), withAttributes: footerAttrs)

NSGraphicsContext.restoreGraphicsState()

guard let pngData = rep.representation(using: .png, properties: [:]) else {
    exit(1)
}
try pngData.write(to: outputURL, options: .atomic)
print("Generated DMG background at \(outputURL.path)")
