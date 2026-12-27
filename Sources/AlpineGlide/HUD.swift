import AppKit
import SkiInput

struct Metrics { var fps = 0.0, gpu = 0.0, hz = 0.0, latency: Double?, p95: Double? }

/// Draws the on-screen panels. Plain drawing, so screenshots and the live app share the same code.
final class HUD {
    var running = false, showPanels = true, note = ""
    static let cyan = NSColor(srgbRed: 0.30, green: 0.82, blue: 1, alpha: 1), orange = NSColor(srgbRed: 1, green: 0.52, blue: 0.24, alpha: 1)
    private var airShown: Float = -10
    private var trail: [[CGPoint]] = [[], []]

    private func text(_ s: String, _ p: CGPoint, _ size: CGFloat, _ w: NSFont.Weight = .regular, _ c: NSColor = .white, align: CGFloat = 0) {
        let sh = NSShadow(); sh.shadowColor = NSColor(srgbRed: 0.02, green: 0.04, blue: 0.09, alpha: 0.75); sh.shadowBlurRadius = size > 20 ? 10 : 4
        let a: [NSAttributedString.Key: Any] = [.shadow: sh, .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: w), .foregroundColor: c]
        let n = NSAttributedString(string: s, attributes: a)
        n.draw(at: CGPoint(x: p.x - n.size().width * align, y: p.y))
    }
    private func panel(_ r: CGRect, _ radius: CGFloat = 14) {
        let b = NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius)
        NSColor(srgbRed: 0.03, green: 0.05, blue: 0.09, alpha: 0.62).setFill(); b.fill()
    }
    private let dim = NSColor(white: 1, alpha: 0.72)

    func draw(_ size: CGSize, _ w: World, _ g: GuidedTest, _ m: Metrics) {
        let t = w.tracker, W = size.width, H = size.height
        for s in 0..<2 {
            if t.control.down[s] { trail[s].append(CGPoint(x: t.raw[s].x, y: t.raw[s].y)); if trail[s].count > 40 { trail[s].removeFirst() } } else { trail[s] = [] }
        }
        if !running { start(size); return }
        if showPanels { steps(CGPoint(x: 24, y: H - 24), g); pad(CGPoint(x: 24, y: 24), t); stats(CGPoint(x: W - 24, y: 24), w, m) }
        prompt(CGPoint(x: W / 2, y: H - 36), g)
        text("C  view     T  next trail     J  jumps     R  full test     N  skip     H  panels     Esc  pause", CGPoint(x: W - 24, y: H - 40), 11, .medium, dim, align: 1)
    }

    private func start(_ s: CGSize) {
        NSColor(srgbRed: 0.02, green: 0.03, blue: 0.06, alpha: 0.45).setFill(); CGRect(origin: .zero, size: s).fill()
        let c = CGPoint(x: s.width / 2, y: s.height / 2)
        text("Alpine Glide", CGPoint(x: c.x, y: c.y + 28), 58, .bold, .white, align: 0.5)
        text("Trackpad Lab", CGPoint(x: c.x, y: c.y - 4), 20, .medium, dim, align: 0.5)
        text("Press Space, then rest two fingers on the trackpad", CGPoint(x: c.x, y: c.y - 64), 17, .semibold, .white, align: 0.5)
        text("The pointer is hidden while you ski. Press Esc to get it back, or Command-Q to quit.", CGPoint(x: c.x, y: c.y - 90), 13, .regular, dim, align: 0.5)
    }

    private func prompt(_ p: CGPoint, _ g: GuidedTest) {
        let title: String, hint: String
        if g.done {
            title = g.passed == g.steps.count ? (g.isJumps ? "Jumps mastered" : "Trackpad test passed") : "Test finished: \(g.passed) of \(g.steps.count) passed"
            hint = "Results saved. Keep skiing. Press J for jump practice or R for the full control test."
        } else { title = g.steps[g.index].title; hint = g.steps[g.index].hint }
        text(title, CGPoint(x: p.x, y: p.y - 62), 32, .bold, .white, align: 0.5)
        text(hint, CGPoint(x: p.x, y: p.y - 86), 15, .medium, NSColor(white: 1, alpha: 0.9), align: 0.5)
        guard !g.done else { return }
        let r = CGRect(x: p.x - 110, y: p.y - 104, width: 220, height: 5)
        NSColor(white: 0, alpha: 0.35).setFill(); NSBezierPath(roundedRect: r, xRadius: 2.5, yRadius: 2.5).fill()
        let f = CGRect(x: r.minX, y: r.minY, width: max(5, r.width * g.progress), height: 5)
        NSColor.white.setFill(); NSBezierPath(roundedRect: f, xRadius: 2.5, yRadius: 2.5).fill()
    }

    private func steps(_ p: CGPoint, _ g: GuidedTest) {
        let h = CGFloat(g.steps.count) * 24 + 24
        panel(CGRect(x: p.x, y: p.y - h, width: 190, height: h))
        for (i, s) in g.steps.enumerated() {
            let y = p.y - 34 - CGFloat(i) * 24, ok = s.seconds != nil, cur = i == g.index
            let mark = CGRect(x: p.x + 15, y: y + 3, width: 10, height: 10)
            if ok {
                let b = NSBezierPath(); b.move(to: CGPoint(x: mark.minX, y: mark.midY)); b.line(to: CGPoint(x: mark.minX + 4, y: mark.minY + 1)); b.line(to: CGPoint(x: mark.maxX + 1, y: mark.maxY))
                b.lineWidth = 2; NSColor(srgbRed: 0.45, green: 0.95, blue: 0.65, alpha: 1).setStroke(); b.stroke()
            } else { let b = NSBezierPath(ovalIn: mark.insetBy(dx: 1.5, dy: 1.5)); b.lineWidth = 1.5; (cur ? NSColor.white : dim).setStroke(); b.stroke(); if cur { NSColor.white.setFill(); b.fill() } }
            text(s.title + (s.skipped ? " (skipped)" : ""), CGPoint(x: p.x + 36, y: y), 13, cur ? .semibold : .regular, cur || ok ? .white : dim)
        }
    }

    private func pad(_ p: CGPoint, _ t: SkiTracker) {
        let k = 2.3, pw = t.padSize.x * k, ph = t.padSize.y * k, r = CGRect(x: p.x, y: p.y, width: pw, height: ph)
        panel(r, 12); NSColor(white: 1, alpha: 0.28).setStroke()
        let b = NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: 12, yRadius: 12); b.stroke()
        func at(_ q: CGPoint) -> CGPoint { CGPoint(x: r.minX + q.x * k, y: r.minY + q.y * k) }
        if !t.control.down.contains(true) { text("Rest two fingers on the trackpad", CGPoint(x: r.midX, y: r.midY - 8), 13, .medium, dim, align: 0.5); return }
        for s in 0..<2 {
            let c = s == 0 ? HUD.cyan : HUD.orange, n = at(CGPoint(x: t.neutral[s].x, y: t.neutral[s].y))
            c.withAlphaComponent(0.45).setStroke(); let o = NSBezierPath(ovalIn: CGRect(x: n.x - 13, y: n.y - 13, width: 26, height: 26)); o.setLineDash([3, 3], count: 2, phase: 0); o.stroke()
            guard t.control.down[s] else { continue }
            if trail[s].count > 1 { let l = NSBezierPath(); l.move(to: at(trail[s][0])); trail[s].dropFirst().forEach { l.line(to: at($0)) }; l.lineWidth = 3; l.lineJoinStyle = .round; l.lineCapStyle = .round; c.withAlphaComponent(0.4).setStroke(); l.stroke() }
            let q = at(CGPoint(x: t.raw[s].x, y: t.raw[s].y))
            c.setFill(); NSBezierPath(ovalIn: CGRect(x: q.x - 12, y: q.y - 12, width: 24, height: 24)).fill()
            text(s == 0 ? "L" : "R", CGPoint(x: q.x, y: q.y - 8), 13, .bold, NSColor(white: 0, alpha: 0.85), align: 0.5)
        }
    }

    private func stats(_ p: CGPoint, _ w: World, _ m: Metrics) {
        text(String(format: "%.0f", w.motion.speed * 3.6), CGPoint(x: p.x - 48, y: p.y + 124), 64, .bold, .white, align: 1)
        if w.motion.airborne || w.time - airShown < 2.5 {
            let a = w.motion.airborne ? (w.motion.airTime, w.motion.peak) : (w.motion.lastAir ?? (0, 0))
            if w.motion.airborne { airShown = w.time }
            text(String(format: "Air %.1f s   %.1f m high", a.0, a.1), CGPoint(x: p.x, y: p.y + 206), 20, .bold, .white, align: 1)
        }
        text("km/h", CGPoint(x: p.x, y: p.y + 138), 16, .semibold, dim, align: 1)
        let ms = { (v: Double?) in v.map { String(format: "%.0f ms", $0 * 1000) } ?? "–" }
        let rows = [("Touch updates", String(format: "%.0f Hz", m.hz)), ("Touch to screen", ms(m.latency)), ("Slowest 5%", ms(m.p95)),
                    ("Frame rate", String(format: "%.0f fps", m.fps)), ("GPU per frame", String(format: "%.1f ms", m.gpu))]
        panel(CGRect(x: p.x - 210, y: p.y, width: 210, height: 118))
        for (i, r) in rows.enumerated() {
            let y = p.y + 92 - CGFloat(i) * 20
            text(r.0, CGPoint(x: p.x - 196, y: y), 12, .regular, dim); text(r.1, CGPoint(x: p.x - 14, y: y), 12, .semibold, .white, align: 1)
        }
    }
}
