// Renders Selkie's app icon: Rime's pastel squircle, with a white trackpad that has the sun on its left edge
// and the tide on its right. Run from the project folder: swift scripts/render-icon.swift
import AppKit

let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: rgb, components: [CGFloat((hex >> 16) & 255) / 255, CGFloat((hex >> 8) & 255) / 255, CGFloat(hex & 255) / 255, a])!
}
func gradient(_ colors: [CGColor]) -> CGGradient { CGGradient(colorsSpace: rgb, colors: colors as CFArray, locations: nil)! }
func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath { CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil) }

let ctx = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let squircle = rounded(body, 185)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 36, color: color(0x0B0D13, 0.3))
ctx.addPath(squircle); ctx.setFillColor(color(0xE6ECF8)); ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(squircle); ctx.clip()
ctx.drawLinearGradient(gradient([color(0xFBDCC9), color(0xEAE6F3), color(0xC9D8F8)]), start: CGPoint(x: 100, y: 924), end: CGPoint(x: 924, y: 100), options: [])
let sheen = gradient([color(0xFFFFFF, 0.6), color(0xFFFFFF, 0)])
ctx.drawRadialGradient(sheen, startCenter: CGPoint(x: 420, y: 900), startRadius: 0, endCenter: CGPoint(x: 420, y: 900), endRadius: 560, options: [])

// The trackpad.
let pad = CGRect(x: 192, y: 292, width: 640, height: 440)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 44, color: color(0x3A4A7A, 0.28))
ctx.addPath(rounded(pad, 74)); ctx.setFillColor(color(0xFFFFFF)); ctx.fillPath()
ctx.restoreGState()

let strip: CGFloat = 124, gap: CGFloat = 26, radius: CGFloat = 50
// Left: the sun coming up.
let left = CGRect(x: pad.minX + gap, y: pad.minY + gap, width: strip, height: pad.height - gap * 2)
ctx.saveGState()
ctx.addPath(rounded(left, radius)); ctx.clip()
ctx.drawLinearGradient(gradient([color(0xA9B9EE), color(0xF6BFA0), color(0xFBD9C0)]), start: CGPoint(x: 0, y: left.maxY), end: CGPoint(x: 0, y: left.minY), options: [])
let sun = CGPoint(x: left.midX, y: left.minY + 236)
ctx.drawRadialGradient(gradient([color(0xFFF3D6, 0.95), color(0xFFF3D6, 0)]), startCenter: sun, startRadius: 0, endCenter: sun, endRadius: 130, options: [])
ctx.setFillColor(color(0xFFFBF0)); ctx.fillEllipse(in: CGRect(x: sun.x - 36, y: sun.y - 36, width: 72, height: 72))
ctx.restoreGState()

// Right: the tide coming in.
let right = CGRect(x: pad.maxX - gap - strip, y: left.minY, width: strip, height: left.height)
ctx.saveGState()
ctx.addPath(rounded(right, radius)); ctx.clip()
ctx.setFillColor(color(0xE7ECF7)); ctx.fill(right)
func wave(_ level: CGFloat, _ height: CGFloat, _ phase: CGFloat) -> CGPath {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: right.minX - 4, y: right.minY - 4))
    for step in 0...60 {
        let x = right.minX - 4 + (strip + 8) * CGFloat(step) / 60
        path.addLine(to: CGPoint(x: x, y: right.minY + right.height * level + sin((x - right.minX) / strip * .pi * 2 + phase) * height))
    }
    path.addLine(to: CGPoint(x: right.maxX + 4, y: right.minY - 4)); path.closeSubpath()
    return path
}
ctx.addPath(wave(0.70, 13, 2.4)); ctx.setFillColor(color(0x6D97EC, 0.45)); ctx.fillPath()
ctx.saveGState()
ctx.addPath(wave(0.645, 13, 0)); ctx.clip()
ctx.drawLinearGradient(gradient([color(0x8FB2F6), color(0x6D97EC), color(0x4470CF)]), start: CGPoint(x: 0, y: right.minY + right.height * 0.69), end: CGPoint(x: 0, y: right.minY), options: [.drawsBeforeStartLocation])
ctx.restoreGState()
ctx.restoreGState()

// A finger's worth of glass in the middle stays empty: the rest is a normal trackpad.
var seed: UInt32 = 0x9E3779B9
func next() -> UInt32 { seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5; return seed }
for _ in 0..<60_000 {
    let x = CGFloat(next() % 824) + 100, y = CGFloat(next() % 824) + 100
    if pad.contains(CGPoint(x: x, y: y)) { continue }
    ctx.setFillColor(color(0xFFFFFF, CGFloat(next() % 100) / 100 * 0.3))
    ctx.fill(CGRect(x: x, y: y, width: 1.6, height: 1.6))
}
ctx.restoreGState()
ctx.addPath(rounded(body.insetBy(dx: 1, dy: 1), 184)); ctx.setStrokeColor(color(0xFFFFFF, 0.55)); ctx.setLineWidth(2); ctx.strokePath()

let image = ctx.makeImage()!
let out = URL(fileURLWithPath: "Selkie/Assets.xcassets/AppIcon.appiconset")
for (name, px) in [("16x16@1x", 16), ("16x16@2x", 32), ("32x32@1x", 32), ("32x32@2x", 64), ("128x128@1x", 128), ("128x128@2x", 256),
                   ("256x256@1x", 256), ("256x256@2x", 512), ("512x512@1x", 512), ("512x512@2x", 1024)] {
    let small = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    small.interpolationQuality = .high
    small.draw(image, in: CGRect(x: 0, y: 0, width: px, height: px))
    try! NSBitmapImageRep(cgImage: small.makeImage()!).representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent("icon_\(name).png"))
}
