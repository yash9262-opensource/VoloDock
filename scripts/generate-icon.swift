import AppKit
import CoreGraphics
import Foundation

// Renders the exact VoloDock squircle icon (1024x1024 master) into VoloDock.iconset
// and converts it to AppIcon.icns via `iconutil`.

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "build"
let iconsetPath = "\(outDir)/VoloDock.iconset"
let icnsPath = "\(outDir)/AppIcon.icns"

let fm = FileManager.default
try? fm.removeItem(atPath: iconsetPath)
try fm.createDirectory(atPath: iconsetPath, withIntermediateDirectories: true)

func renderIcon(pixelSize: Int) -> Data? {
    let size = CGFloat(pixelSize)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    // Flip Y to match top-left SVG coordinates (0..512)
    ctx.translateBy(x: 0, y: size)
    ctx.scaleBy(x: 1, y: -1)

    // macOS icon padding so dock silhouette matches native apps
    let pad = size * 0.088
    let iconSize = size - pad * 2
    let s = iconSize / 512.0

    ctx.saveGState()
    ctx.translateBy(x: pad, y: pad)

    // Squircle clip path (rx=115 in 512x512 space)
    let squircleRect = CGRect(x: 0, y: 0, width: iconSize, height: iconSize)
    let squirclePath = CGPath(roundedRect: squircleRect, cornerWidth: 115 * s, cornerHeight: 115 * s, transform: nil)

    // Outer subtle drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 14 * s), blur: 24 * s, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.45))
    ctx.setFillColor(CGColor(red: 0.08, green: 0.09, blue: 0.13, alpha: 1))
    ctx.addPath(squirclePath)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.addPath(squirclePath)
    ctx.clip()

    // Background vertical metallic navy-charcoal gradient
    let bgColors = [
        CGColor(red: 30 / 255, green: 36 / 255, blue: 49 / 255, alpha: 1),
        CGColor(red: 20 / 255, green: 24 / 255, blue: 34 / 255, alpha: 1),
        CGColor(red: 15 / 255, green: 18 / 255, blue: 25 / 255, alpha: 1)
    ] as CFArray
    if let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.52, 1.0]) {
        ctx.drawLinearGradient(bgGrad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: iconSize), options: [])
    }

    // Inner ambient radial glow
    let ambColors = [
        CGColor(red: 168 / 255, green: 85 / 255, blue: 247 / 255, alpha: 0.24),
        CGColor(red: 34 / 255, green: 211 / 255, blue: 238 / 255, alpha: 0.09),
        CGColor(red: 15 / 255, green: 18 / 255, blue: 25 / 255, alpha: 0.0)
    ] as CFArray
    if let ambGrad = CGGradient(colorsSpace: colorSpace, colors: ambColors, locations: [0.0, 0.55, 1.0]) {
        let center = CGPoint(x: 256 * s, y: 246 * s)
        ctx.drawRadialGradient(ambGrad, startCenter: center, startRadius: 0, endCenter: center, endRadius: 235 * s, options: [])
    }

    // Bold gradient V stroke (cyan -> purple -> orange)
    let vPath = CGMutablePath()
    vPath.move(to: CGPoint(x: 140 * s, y: 132 * s))
    vPath.addLine(to: CGPoint(x: 256 * s, y: 382 * s))
    vPath.addLine(to: CGPoint(x: 372 * s, y: 132 * s))

    let vColors = [
        CGColor(red: 34 / 255, green: 211 / 255, blue: 238 / 255, alpha: 1),
        CGColor(red: 168 / 255, green: 85 / 255, blue: 247 / 255, alpha: 1),
        CGColor(red: 251 / 255, green: 146 / 255, blue: 60 / 255, alpha: 1)
    ] as CFArray

    if let vGrad = CGGradient(colorsSpace: colorSpace, colors: vColors, locations: [0.0, 0.5, 1.0]) {
        // Glow pass
        ctx.saveGState()
        ctx.setAlpha(0.42)
        ctx.setShadow(offset: .zero, blur: 18 * s, color: CGColor(red: 168 / 255, green: 85 / 255, blue: 247 / 255, alpha: 0.85))
        ctx.addPath(vPath)
        ctx.setLineWidth(64 * s)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.replacePathWithStrokedPath()
        ctx.clip()
        ctx.drawLinearGradient(vGrad, start: CGPoint(x: 82 * s, y: 61 * s), end: CGPoint(x: 450 * s, y: 143 * s), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()

        // Crisp V pass
        ctx.saveGState()
        ctx.addPath(vPath)
        ctx.setLineWidth(62 * s)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.replacePathWithStrokedPath()
        ctx.clip()
        ctx.drawLinearGradient(vGrad, start: CGPoint(x: 82 * s, y: 61 * s), end: CGPoint(x: 450 * s, y: 143 * s), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    // Recessed diagonal fader groove
    ctx.saveGState()
    ctx.setAlpha(0.62)
    ctx.move(to: CGPoint(x: 158 * s, y: 170 * s))
    ctx.addLine(to: CGPoint(x: 229 * s, y: 324 * s))
    ctx.setStrokeColor(CGColor(red: 11 / 255, green: 13 / 255, blue: 18 / 255, alpha: 1))
    ctx.setLineWidth(13 * s)
    ctx.setLineCap(.round)
    ctx.strokePath()
    ctx.restoreGState()

    // Glowing audio waveform across the right arm
    let xStart = 264.0
    let xEnd = 426.0
    let centerY = 238.0
    let points = 60
    let wavePath = CGMutablePath()
    for i in 0...points {
        let u = Double(i) / Double(points)
        let x = xStart + (xEnd - xStart) * u
        let env = pow(sin(u * .pi), 1.3)
        let w = sin(u * .pi * 6.5 - 1.2) + sin(u * .pi * 13.0 + 0.8) * 0.34
        let y = centerY + w * 24.0 * env
        let pt = CGPoint(x: x * s, y: y * s)
        if i == 0 { wavePath.move(to: pt) } else { wavePath.addLine(to: pt) }
    }

    if let wGrad = CGGradient(colorsSpace: colorSpace, colors: vColors, locations: [0.0, 0.48, 1.0]) {
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 10 * s, color: CGColor(red: 251 / 255, green: 146 / 255, blue: 60 / 255, alpha: 0.75))
        ctx.addPath(wavePath)
        ctx.setLineWidth(9.5 * s)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.replacePathWithStrokedPath()
        ctx.clip()
        ctx.drawLinearGradient(wGrad, start: CGPoint(x: xStart * s, y: centerY * s), end: CGPoint(x: xEnd * s, y: centerY * s), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    // Crisp white waveform core
    ctx.saveGState()
    ctx.addPath(wavePath)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.92))
    ctx.setLineWidth(2.6 * s)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.strokePath()
    ctx.restoreGState()

    // Tactile silver-white fader knob
    ctx.saveGState()
    ctx.translateBy(x: 194 * s, y: 247 * s)
    ctx.rotate(by: -24.8 * .pi / 180.0)
    let knobRect = CGRect(x: -34 * s, y: -15 * s, width: 68 * s, height: 30 * s)
    let knobPath = CGPath(roundedRect: knobRect, cornerWidth: 15 * s, cornerHeight: 15 * s, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 5 * s), blur: 8 * s, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.65))
    ctx.addPath(knobPath)
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(knobPath)
    ctx.clip()
    let knobColors = [
        CGColor(red: 1, green: 1, blue: 1, alpha: 1),
        CGColor(red: 226 / 255, green: 232 / 255, blue: 240 / 255, alpha: 1),
        CGColor(red: 148 / 255, green: 163 / 255, blue: 184 / 255, alpha: 1)
    ] as CFArray
    if let kGrad = CGGradient(colorsSpace: colorSpace, colors: knobColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(kGrad, start: CGPoint(x: 0, y: -15 * s), end: CGPoint(x: 0, y: 15 * s), options: [])
    }
    ctx.restoreGState()

    ctx.addPath(knobPath)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.85))
    ctx.setLineWidth(1.4 * s)
    ctx.strokePath()

    let notchRect = CGRect(x: -14 * s, y: -2.2 * s, width: 28 * s, height: 4.4 * s)
    let notchPath = CGPath(roundedRect: notchRect, cornerWidth: 2.2 * s, cornerHeight: 2.2 * s, transform: nil)
    ctx.addPath(notchPath)
    ctx.setFillColor(CGColor(red: 71 / 255, green: 85 / 255, blue: 105 / 255, alpha: 0.65))
    ctx.fillPath()
    ctx.restoreGState()

    // Subtle glass top highlight overlay
    let glassColors = [
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.14),
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.02),
        CGColor(red: 0, green: 0, blue: 0, alpha: 0.0),
        CGColor(red: 0, green: 0, blue: 0, alpha: 0.25)
    ] as CFArray
    if let gGrad = CGGradient(colorsSpace: colorSpace, colors: glassColors, locations: [0.0, 0.22, 0.5, 1.0]) {
        ctx.drawLinearGradient(gGrad, start: .zero, end: CGPoint(x: 0, y: iconSize), options: [])
    }

    // Inner crisp border
    ctx.addPath(squirclePath)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.16))
    ctx.setLineWidth(2.2 * s)
    ctx.strokePath()

    ctx.restoreGState()

    guard let cgImage = ctx.makeImage() else { return nil }
    let rep = NSBitmapImageRep(cgImage: cgImage)
    return rep.representation(using: .png, properties: [:])
}

let sizes: [(String, Int)] = [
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

for (filename, px) in sizes {
    guard let png = renderIcon(pixelSize: px) else {
        fputs("Failed to render \(filename)\n", stderr)
        exit(1)
    }
    try png.write(to: URL(fileURLWithPath: "\(iconsetPath)/\(filename)"))
}

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconsetPath, "-o", icnsPath]
try proc.run()
proc.waitUntilExit()
guard proc.terminationStatus == 0 else {
    fputs("iconutil failed with status \(proc.terminationStatus)\n", stderr)
    exit(1)
}
print("Generated \(icnsPath)")
