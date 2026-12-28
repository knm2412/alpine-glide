// Draws the app icon: swift docs/icon.swift <folder>, then iconutil -c icns <folder>/AppIcon.iconset
import AppKit

let S = 1024.0, space = CGColorSpace(name: CGColorSpace.sRGB)!
func rgb(_ h: Int, _ a: Double = 1) -> CGColor { CGColor(srgbRed: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255, alpha: a) }
func shade(_ c: CGContext, _ colors: [CGColor], _ at: [CGFloat], _ a: CGPoint, _ b: CGPoint) {
    c.drawLinearGradient(CGGradient(colorsSpace: space, colors: colors as CFArray, locations: at)!, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}
func glow(_ c: CGContext, _ p: CGPoint, _ r: Double, _ colors: [CGColor], _ at: [CGFloat]) {
    c.drawRadialGradient(CGGradient(colorsSpace: space, colors: colors as CFArray, locations: at)!, startCenter: p, startRadius: 0, endCenter: p, endRadius: r, options: [])
}
func poly(_ p: [(Double, Double)]) -> CGPath { let q = CGMutablePath(); q.addLines(between: p.map { CGPoint(x: $0.0, y: $0.1) }); q.closeSubpath(); return q }

func draw(_ c: CGContext) {
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
    c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -12), blur: 26, color: rgb(0x000000, 0.38)); c.addPath(tile); c.setFillColor(rgb(0x2A1560)); c.fillPath(); c.restoreGState()
    c.saveGState(); c.addPath(tile); c.clip()
    // Sunset sky and a big low sun.
    shade(c, [rgb(0x140B45), rgb(0x5A1E9C), rgb(0xF0407A), rgb(0xFFA24A)], [0, 0.36, 0.70, 1], CGPoint(x: 512, y: 924), CGPoint(x: 512, y: 350))
    let sun = CGPoint(x: 492, y: 735)
    glow(c, sun, 420, [rgb(0xFFE08A, 0.75), rgb(0xFF8A5A, 0.28), rgb(0xFF8A5A, 0)], [0, 0.45, 1])
    c.setFillColor(rgb(0xFFF0B8)); c.fillEllipse(in: CGRect(x: sun.x - 118, y: sun.y - 118, width: 236, height: 236))
    for (x, y, r) in [(210.0, 830.0, 5.0), (330, 880, 3.5), (660, 850, 4.5), (740, 885, 3.5), (170, 700, 3.5), (840, 820, 5)] { c.setFillColor(rgb(0xFFFFFF, 0.85)); c.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }
    // Far range.
    c.addPath(poly([(100, 440), (200, 540), (270, 480), (350, 560), (700, 420), (790, 535), (850, 480), (924, 560), (924, 100), (100, 100)])); c.setFillColor(rgb(0x7B2C9E)); c.fillPath()
    c.saveGState(); c.translateBy(x: -125, y: 60)
    // The peak: a shaded side, a sunlit side, and rock showing through.
    let top = (430.0, 730.0)
    c.saveGState(); c.addPath(poly([top, (372, 640), (330, 610), (250, 480), (100, 330), (100, 0), (520, 0), (470, 400), (500, 500), (440, 600)])); c.clip()
    shade(c, [rgb(0x8FA6FF), rgb(0x3A3FB8)], [0, 1], CGPoint(x: 420, y: 730), CGPoint(x: 300, y: 260)); c.restoreGState()
    c.saveGState(); c.addPath(poly([top, (440, 600), (500, 500), (470, 400), (520, 0), (1060, 0), (1060, 200), (924, 300), (700, 440), (610, 540), (560, 560), (500, 660)])); c.clip()
    shade(c, [rgb(0xFFFFFF), rgb(0xFFD9D2), rgb(0xFF9FA8)], [0, 0.45, 1], CGPoint(x: 440, y: 730), CGPoint(x: 700, y: 330)); c.restoreGState()
    c.setFillColor(rgb(0x2B2A86, 0.75))
    for p in [[(372.0, 640.0), (392, 560), (350, 520), (330, 610)], [(300, 545), (330, 470), (270, 420), (250, 480)]] { c.addPath(poly(p)); c.fillPath() }
    c.setFillColor(rgb(0xB5508F, 0.55))
    for p in [[(560.0, 560.0), (548, 500), (590, 470), (610, 540)], [(500, 660), (482, 600), (520, 570), (530, 612)]] { c.addPath(poly(p)); c.fillPath() }
    c.restoreGState()
    // The slope in front.
    let hill = CGMutablePath(); hill.move(to: CGPoint(x: 100, y: 390)); hill.addCurve(to: CGPoint(x: 924, y: 250), control1: CGPoint(x: 360, y: 400), control2: CGPoint(x: 640, y: 250)); hill.addLine(to: CGPoint(x: 924, y: 100)); hill.addLine(to: CGPoint(x: 100, y: 100)); hill.closeSubpath()
    c.saveGState(); c.addPath(hill); c.clip(); shade(c, [rgb(0xFFFFFF), rgb(0xC9D6FF), rgb(0x8FA2F2)], [0, 0.5, 1], CGPoint(x: 460, y: 390), CGPoint(x: 560, y: 100)); c.restoreGState()
    c.restoreGState()

    // Two skis in the air, blue and red.
    c.saveGState(); c.addPath(tile); c.clip()
    func ski(_ at: CGPoint, _ light: Int, _ dark: Int) {
        c.saveGState(); c.translateBy(x: at.x, y: at.y); c.rotate(by: -0.86)      // the tip points up and to the right
        let L = 330.0, w = 47.0, p = CGMutablePath()
        p.move(to: CGPoint(x: -w * 0.86, y: -L)); p.addQuadCurve(to: CGPoint(x: w * 0.86, y: -L), control: CGPoint(x: 0, y: -L - 34))
        p.addCurve(to: CGPoint(x: w * 1.10, y: L - 80), control1: CGPoint(x: w * 0.66, y: -L * 0.3), control2: CGPoint(x: w * 0.66, y: L * 0.3))
        p.addCurve(to: CGPoint(x: 0, y: L + 62), control1: CGPoint(x: w * 1.22, y: L - 5), control2: CGPoint(x: w * 0.60, y: L + 50))
        p.addCurve(to: CGPoint(x: -w * 1.10, y: L - 80), control1: CGPoint(x: -w * 0.60, y: L + 50), control2: CGPoint(x: -w * 1.22, y: L - 5))
        p.addCurve(to: CGPoint(x: -w * 0.86, y: -L), control1: CGPoint(x: -w * 0.66, y: L * 0.3), control2: CGPoint(x: -w * 0.66, y: -L * 0.3)); p.closeSubpath()
        c.saveGState(); c.setShadow(offset: CGSize(width: 10, height: -26), blur: 24, color: rgb(0x14083A, 0.45)); c.addPath(p); c.setFillColor(rgb(dark)); c.fillPath(); c.restoreGState()
        c.saveGState(); c.addPath(p); c.clip()
        shade(c, [rgb(light), rgb(dark)], [0.25, 1], CGPoint(x: -w, y: 0), CGPoint(x: w, y: 0))
        c.setFillColor(rgb(0xFFFFFF, 0.95)); for y in [L - 128, L - 172] { c.addPath(poly([(-80, y - 40), (0, y + 10), (80, y - 40), (80, y - 62), (0, y - 12), (-80, y - 62)])); c.fillPath() }      // chevrons
        c.setFillColor(rgb(0xFFFFFF, 0.95)); c.fill(CGRect(x: -80, y: -L + 44, width: 160, height: 26))
        c.restoreGState()
        c.addPath(p); c.setStrokeColor(rgb(0xFFFFFF, 0.55)); c.setLineWidth(5); c.strokePath()
        // Binding.
        for (y, h) in [(-92.0, 70.0), (34, 58)] {
            let b = CGPath(roundedRect: CGRect(x: -33, y: y, width: 66, height: h), cornerWidth: 15, cornerHeight: 15, transform: nil)
            c.addPath(b); c.setFillColor(rgb(0x17142E)); c.fillPath(); c.setFillColor(rgb(0xFFC93C)); c.fill(CGRect(x: -20, y: y + h / 2 - 5, width: 40, height: 10))
        }
        c.restoreGState()
    }
    // Powder thrown up behind them.
    var seed = 7.0; func rnd() -> Double { seed = (seed * 16807).truncatingRemainder(dividingBy: 2147483647); return seed / 2147483647 }
    for _ in 0..<26 { let t = rnd(), p = CGPoint(x: 150 + t * 210 + rnd() * 70, y: 215 + rnd() * 90 + t * 60), r = 34 + rnd() * 44; glow(c, p, r, [rgb(0xFFFFFF, 0.55), rgb(0xFFFFFF, 0)], [0, 1]) }
    ski(CGPoint(x: 478, y: 512), 0x35A8FF, 0x0A4FE0)
    ski(CGPoint(x: 598, y: 382), 0xFF5A5F, 0xD8102F)
    for _ in 0..<34 { let t = rnd(), r = 3 + rnd() * 9; c.setFillColor(rgb(0xFFFFFF, 0.95)); c.fillEllipse(in: CGRect(x: 135 + t * 260 + rnd() * 60, y: 190 + rnd() * 190, width: r * 2, height: r * 2)) }
    // A soft light along the top edge.
    c.addPath(tile); c.setStrokeColor(rgb(0xFFFFFF, 0.22)); c.setLineWidth(8); c.strokePath()
    c.restoreGState()
}
let out = CommandLine.arguments[1] + "/AppIcon.iconset"; try! FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for (n, k) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let px = n * k, c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high; c.scaleBy(x: Double(px) / S, y: Double(px) / S); draw(c)
    try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/icon_\(n)x\(n)\(k == 2 ? "@2x" : "").png"))
}
