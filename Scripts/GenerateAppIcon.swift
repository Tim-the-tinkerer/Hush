#!/usr/bin/env swift
import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

func renderIcon(size: Int) -> CGImage? {
    let s = CGFloat(size)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: size * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    let margin = s * 0.08
    let corner = s * 0.22
    let rect = CGRect(x: margin, y: margin, width: s - margin * 2, height: s - margin * 2)
    let path = CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil)

    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()

    let colors = [
        CGColor(srgbRed: 0.16, green: 0.20, blue: 0.24, alpha: 1),
        CGColor(srgbRed: 0.08, green: 0.10, blue: 0.13, alpha: 1),
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0, 1]) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: rect.minX, y: rect.maxY),
            end: CGPoint(x: rect.maxX, y: rect.minY),
            options: []
        )
    }

    if size >= 32 {
        let pill = CGRect(x: rect.midX - s * 0.22, y: rect.midY - s * 0.055, width: s * 0.44, height: s * 0.13)
        let pillPath = CGPath(roundedRect: pill, cornerWidth: pill.height / 2, cornerHeight: pill.height / 2, transform: nil)
        ctx.addPath(pillPath)
        ctx.setFillColor(CGColor(srgbRed: 0.45, green: 0.62, blue: 0.72, alpha: 1))
        ctx.fillPath()

        ctx.setStrokeColor(CGColor(srgbRed: 0.93, green: 0.94, blue: 0.95, alpha: 0.95))
        ctx.setLineWidth(max(2, s * 0.045))
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: rect.midX - s * 0.16, y: rect.midY + s * 0.16))
        ctx.addLine(to: CGPoint(x: rect.midX + s * 0.16, y: rect.midY - s * 0.16))
        ctx.strokePath()
    }

    ctx.restoreGState()

    ctx.setStrokeColor(CGColor(srgbRed: 0.55, green: 0.73, blue: 0.82, alpha: 0.7))
    ctx.setLineWidth(max(1, s * 0.012))
    ctx.addPath(path)
    ctx.strokePath()

    return ctx.makeImage()
}

func writePNG(_ image: CGImage, to url: URL) -> Bool {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        return false
    }
    CGImageDestinationAddImage(dest, image, nil)
    return CGImageDestinationFinalize(dest)
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let assets = root.appendingPathComponent("Assets")
let iconset = assets.appendingPathComponent("AppIcon.iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

let sizes: [(Int, String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png"),
]

for (size, name) in sizes {
    guard let image = renderIcon(size: size) else {
        fputs("Failed to render \(size)px\n", stderr)
        exit(1)
    }
    let url = iconset.appendingPathComponent(name)
    if !writePNG(image, to: url) {
        fputs("Failed to write \(name)\n", stderr)
        exit(1)
    }
}

if let master = renderIcon(size: 1024) {
    let url = assets.appendingPathComponent("AppIcon-1024.png")
    if !writePNG(master, to: url) {
        fputs("Failed to write AppIcon-1024.png\n", stderr)
        exit(1)
    }
}

let icns = assets.appendingPathComponent("AppIcon.icns")
let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconset.path, "-o", icns.path]
try proc.run()
proc.waitUntilExit()
if proc.terminationStatus != 0 {
    fputs("iconutil failed\n", stderr)
    exit(1)
}

print("Wrote \(icns.path)")
