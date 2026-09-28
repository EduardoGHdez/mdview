// Draws the mdview app icon and writes Resources/AppIcon.icns.
// Run from the repo root: swift scripts/make-icon.swift
import AppKit

// Everything is laid out on Apple's 1024pt macOS icon grid and scaled per size.
func drawIcon(in ctx: CGContext) {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(colorSpace: space, components: [
            CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255,
            CGFloat(hex & 0xFF) / 255, alpha,
        ])!
    }

    // Background tile: 824pt rounded square with the standard drop shadow.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 20, color: color(0x000000, 0.3))
    ctx.addPath(tilePath)
    ctx.setFillColor(color(0x2B3A67))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()
    let background = CGGradient(colorsSpace: space,
                                colors: [color(0x4F7CF7), color(0x2B3A9E)] as CFArray,
                                locations: [0, 1])!
    ctx.drawLinearGradient(background, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    ctx.restoreGState()

    // Page with a folded top-right corner.
    let page = CGRect(x: 262, y: 190, width: 500, height: 640)
    let fold: CGFloat = 130
    let pagePath = CGMutablePath()
    pagePath.move(to: CGPoint(x: page.minX, y: page.minY))
    pagePath.addLine(to: CGPoint(x: page.maxX, y: page.minY))
    pagePath.addLine(to: CGPoint(x: page.maxX, y: page.maxY - fold))
    pagePath.addLine(to: CGPoint(x: page.maxX - fold, y: page.maxY))
    pagePath.addLine(to: CGPoint(x: page.minX, y: page.maxY))
    pagePath.closeSubpath()

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 36, color: color(0x0B1240, 0.45))
    ctx.addPath(pagePath)
    ctx.setFillColor(color(0xFFFFFF))
    ctx.fillPath()
    ctx.restoreGState()

    let flap = CGMutablePath()
    flap.move(to: CGPoint(x: page.maxX - fold, y: page.maxY))
    flap.addLine(to: CGPoint(x: page.maxX - fold, y: page.maxY - fold))
    flap.addLine(to: CGPoint(x: page.maxX, y: page.maxY - fold))
    flap.closeSubpath()
    ctx.addPath(flap)
    ctx.setFillColor(color(0xC9D3F2))
    ctx.fillPath()

    // Faint text lines below the mark, so the page reads as a document.
    ctx.setFillColor(color(0xDDE3F3))
    for (i, width) in [360.0, 300.0, 340.0].enumerated() {
        let y = 260 + CGFloat(i) * 62
        ctx.addPath(CGPath(roundedRect: CGRect(x: page.minX + 70, y: y, width: width, height: 26),
                           cornerWidth: 13, cornerHeight: 13, transform: nil))
    }
    ctx.fillPath()

    // The Markdown mark ("M↓"), from its 208x128 SVG, flipped to y-up and centred on the page.
    let points: [[(CGFloat, CGFloat)]] = [
        [(30, 98), (30, 30), (50, 30), (70, 55), (90, 30), (110, 30), (110, 98),
         (90, 98), (90, 59), (70, 84), (50, 59), (50, 98)],
        [(155, 98), (125, 65), (145, 65), (145, 30), (165, 30), (165, 65), (185, 65)],
    ]
    let scale: CGFloat = 2.35
    let markWidth = (185 - 30) * scale
    let origin = CGPoint(x: page.midX - markWidth / 2 - 30 * scale, y: 480 + 98 * scale)
    let mark = CGMutablePath()
    for shape in points {
        mark.addLines(between: shape.map { CGPoint(x: origin.x + $0.0 * scale, y: origin.y - $0.1 * scale) })
        mark.closeSubpath()
    }
    ctx.addPath(mark)
    ctx.setFillColor(color(0x2B3A9E))
    ctx.fillPath()
}

func png(size: Int) -> Data {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    drawIcon(in: ctx)
    return NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
}

let fm = FileManager.default
let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? fm.removeItem(at: iconset)
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try png(size: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try png(size: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try iconutil.run()
iconutil.waitUntilExit()
try png(size: 1024).write(to: URL(fileURLWithPath: "Resources/AppIcon.png"))
print("Wrote Resources/AppIcon.icns")
