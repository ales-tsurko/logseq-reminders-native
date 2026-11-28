#!/usr/bin/env swift
import AppKit
import Foundation

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
let macosRoot = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let resources = macosRoot.appendingPathComponent("Resources", isDirectory: true)
let icnsURL = resources.appendingPathComponent("AppIcon.icns")
let iconsetURL = FileManager.default.temporaryDirectory
    .appendingPathComponent("LogseqReminders-\(UUID().uuidString).iconset", isDirectory: true)

let variants: [(name: String, pixels: Int)] = [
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

func color(_ hex: String, alpha: CGFloat = 1) -> NSColor {
    let value = UInt64(hex, radix: 16) ?? 0
    return NSColor(
        calibratedRed: CGFloat((value >> 16) & 0xFF) / 255,
        green: CGFloat((value >> 8) & 0xFF) / 255,
        blue: CGFloat(value & 0xFF) / 255,
        alpha: alpha
    )
}

func drawIcon(in context: NSGraphicsContext, pixels: Int) {
    let scale = CGFloat(pixels) / 1024
    let cg = context.cgContext
    cg.saveGState()
    cg.scaleBy(x: scale, y: scale)
    cg.setShouldAntialias(true)

    let canvas = NSRect(x: 100, y: 100, width: 824, height: 824)
    let background = NSBezierPath(roundedRect: canvas, xRadius: 185, yRadius: 185)

    NSGradient(starting: color("F8F4EC"), ending: color("ECE5D8"))?.draw(in: background, angle: 90)

    context.saveGraphicsState()
    background.addClip()
    let topGlow = NSBezierPath(ovalIn: NSRect(x: 190, y: 560, width: 700, height: 520))
    NSGradient(
        starting: color("FFFFFF", alpha: 0.45),
        ending: color("FFFFFF", alpha: 0)
    )?.draw(in: topGlow, relativeCenterPosition: .zero)
    context.restoreGraphicsState()

    let border = NSBezierPath(
        roundedRect: canvas.insetBy(dx: 2, dy: 2),
        xRadius: 183,
        yRadius: 183
    )
    color("D8CFC0").setStroke()
    border.lineWidth = 3
    border.stroke()

    let bell = NSBezierPath()
    bell.move(to: NSPoint(x: 300, y: 340))
    bell.curve(
        to: NSPoint(x: 360, y: 530),
        controlPoint1: NSPoint(x: 330, y: 410),
        controlPoint2: NSPoint(x: 350, y: 480)
    )
    bell.curve(
        to: NSPoint(x: 402, y: 650),
        controlPoint1: NSPoint(x: 368, y: 580),
        controlPoint2: NSPoint(x: 380, y: 620)
    )
    bell.curve(
        to: NSPoint(x: 512, y: 735),
        controlPoint1: NSPoint(x: 428, y: 705),
        controlPoint2: NSPoint(x: 465, y: 735)
    )
    bell.curve(
        to: NSPoint(x: 622, y: 650),
        controlPoint1: NSPoint(x: 559, y: 735),
        controlPoint2: NSPoint(x: 596, y: 705)
    )
    bell.curve(
        to: NSPoint(x: 664, y: 530),
        controlPoint1: NSPoint(x: 644, y: 620),
        controlPoint2: NSPoint(x: 656, y: 580)
    )
    bell.curve(
        to: NSPoint(x: 724, y: 340),
        controlPoint1: NSPoint(x: 674, y: 480),
        controlPoint2: NSPoint(x: 694, y: 410)
    )
    bell.close()

    let knob = NSBezierPath(
        roundedRect: NSRect(x: 488, y: 714, width: 48, height: 72),
        xRadius: 24,
        yRadius: 24
    )
    let rim = NSBezierPath(
        roundedRect: NSRect(x: 280, y: 296, width: 464, height: 52),
        xRadius: 26,
        yRadius: 26
    )
    let clapper = NSBezierPath(ovalIn: NSRect(x: 474, y: 214, width: 76, height: 76))

    cg.setShadow(
        offset: CGSize(width: 0, height: -12),
        blur: 24,
        color: color("000000", alpha: 0.14).cgColor
    )

    color("212422").setFill()
    knob.fill()

    context.saveGraphicsState()
    bell.addClip()
    NSGradient(starting: color("2B2E2C"), ending: color("1B1D1C"))?.draw(in: bell, angle: -90)
    context.restoreGraphicsState()

    for shape in [rim, clapper] {
        color("212422").setFill()
        shape.fill()
    }
    cg.setShadow(offset: .zero, blur: 0, color: nil)

    let badgeCenter = NSPoint(x: 736, y: 736)
    let ring = NSBezierPath(
        ovalIn: NSRect(
            x: badgeCenter.x - 90,
            y: badgeCenter.y - 90,
            width: 180,
            height: 180
        )
    )
    color("F4EFE6").setFill()
    ring.fill()

    let dot = NSBezierPath(
        ovalIn: NSRect(
            x: badgeCenter.x - 64,
            y: badgeCenter.y - 64,
            width: 128,
            height: 128
        )
    )
    color("C07C33").setFill()
    dot.fill()

    cg.restoreGState()
}

try? FileManager.default.removeItem(at: iconsetURL)
try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

for variant in variants {
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: variant.pixels,
        pixelsHigh: variant.pixels,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
        fatalError("Could not create \(variant.pixels)px bitmap")
    }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    drawIcon(in: context, pixels: variant.pixels)
    NSGraphicsContext.restoreGraphicsState()

    guard let png = bitmap.representation(using: .png, properties: [:]) else {
        fatalError("Could not encode \(variant.name)")
    }
    try png.write(to: iconsetURL.appendingPathComponent(variant.name))
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconsetURL.path, "-o", icnsURL.path]
try iconutil.run()
iconutil.waitUntilExit()

try? FileManager.default.removeItem(at: iconsetURL)

guard iconutil.terminationStatus == 0 else {
    fatalError("iconutil failed with status \(iconutil.terminationStatus)")
}

print("Built \(icnsURL.path)")
