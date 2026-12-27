import AppKit
import SkiInput

struct Metrics { var fps = 0.0, gpu = 0.0, hz = 0.0, latency: Double?, p95: Double? }

/// What the player is doing, and where they are in the menu.
final class GameState {
    enum Mode { case free, test, lesson(School) }
    var mode = Mode.free, running = false, showPanels = true
    var tab = 0, selected = 0                 // menu: 0 Free Ski, 1 Ski School
    var guided = GuidedTest(), learned = Set<String>()
    var school: School? { if case .lesson(let s) = mode { return s }; return nil }
}
enum MenuHit { case tab(Int), lesson(Int), start, test }

/// Draws the on-screen panels. Plain drawing, so screenshots and the live app share the same code.
final class HUD {
    static let blue = NSColor(srgbRed: 0.30, green: 0.58, blue: 1, alpha: 1), red = NSColor(srgbRed: 1, green: 0.32, blue: 0.32, alpha: 1)
    static let green = NSColor(srgbRed: 0.45, green: 0.95, blue: 0.65, alpha: 1)
    private(set) var hits: [(CGRect, MenuHit)] = []
    private var airShown: Float = -10
    private var trail: [[CGPoint]] = [[], []]
    private let dim = NSColor(white: 1, alpha: 0.72)
    private func color(_ s: Int) -> NSColor { s == 0 ? HUD.blue : HUD.red }

    @discardableResult
    private func text(_ s: String, _ p: CGPoint, _ size: CGFloat, _ w: NSFont.Weight = .regular, _ c: NSColor = .white, align: CGFloat = 0) -> CGFloat {
        let sh = NSShadow(); sh.shadowColor = NSColor(srgbRed: 0.02, green: 0.04, blue: 0.09, alpha: 0.75); sh.shadowBlurRadius = size > 20 ? 10 : 4
        let n = NSAttributedString(string: s, attributes: [.shadow: sh, .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: w), .foregroundColor: c])
        n.draw(at: CGPoint(x: p.x - n.size().width * align, y: p.y)); return n.size().width
    }
    private func panel(_ r: CGRect, _ radius: CGFloat = 14, _ alpha: CGFloat = 0.62) {
        NSColor(srgbRed: 0.03, green: 0.05, blue: 0.09, alpha: alpha).setFill(); NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill()
    }
    private func check(_ p: CGPoint) {
        let b = NSBezierPath(); b.move(to: CGPoint(x: p.x, y: p.y + 5)); b.line(to: CGPoint(x: p.x + 4, y: p.y + 1)); b.line(to: CGPoint(x: p.x + 11, y: p.y + 10))
        b.lineWidth = 2; b.lineCapStyle = .round; HUD.green.setStroke(); b.stroke()
    }

    func draw(_ size: CGSize, _ w: World, _ g: GameState, _ m: Metrics) {
        let t = w.tracker, W = size.width, H = size.height; hits = []
        for s in 0..<2 {
            if t.control.down[s] { trail[s].append(CGPoint(x: t.raw[s].x, y: t.raw[s].y)); if trail[s].count > 40 { trail[s].removeFirst() } } else { trail[s] = [] }
        }
        guard g.running else { menu(size, g, w.time); return }
        let top = CGPoint(x: W / 2, y: H - 36), keys: String
        switch g.mode {
        case .test:
            if g.showPanels { steps(CGPoint(x: 24, y: H - 24), g.guided) }
            prompt(top, g.guided); keys = "N  skip     R  restart     C  view     T  next trail     Esc  menu"
        case .free:
            popup(top, w); keys = "C  view     T  next trail     H  panels     Esc  menu"
            if w.tricks.score > 0 { text("Score", CGPoint(x: 24, y: H - 42), 13, .medium, dim); text("\(w.tricks.score.formatted())", CGPoint(x: 24, y: H - 80), 32, .bold) }
        case .lesson(let s):
            lesson(top, s); keys = s.phase == .demo ? "Space  my turn     N  next lesson     C  view     Esc  menu" : "Space  \(s.phase == .done ? "next lesson" : "watch again")     N  next lesson     C  view     Esc  menu"
        }
        text(keys, CGPoint(x: W - 24, y: H - 28), 11, .medium, dim, align: 1)
        if g.showPanels || g.school != nil { pad(CGPoint(x: 24, y: 24), t, g.school, Double(w.time)) }
        if g.showPanels && g.school == nil { stats(CGPoint(x: W - 24, y: 24), w, m) }
    }

    // MARK: menu
    private func menu(_ s: CGSize, _ g: GameState, _ time: Float) {
        NSColor(srgbRed: 0.02, green: 0.03, blue: 0.06, alpha: 0.58).setFill(); CGRect(origin: .zero, size: s).fill()
        let cx = s.width / 2, top = s.height / 2 + 330
        text("Alpine Glide", CGPoint(x: cx, y: top - 62), 54, .bold, align: 0.5)
        for (i, n) in ["Free Ski", "Ski School"].enumerated() {
            let r = CGRect(x: cx - 156 + CGFloat(i) * 158, y: top - 122, width: 154, height: 40), on = g.tab == i
            let b = NSBezierPath(roundedRect: r, xRadius: 20, yRadius: 20); (on ? NSColor.white : NSColor(white: 1, alpha: 0.14)).setFill(); b.fill()
            let a = NSAttributedString(string: n, attributes: [.font: NSFont.systemFont(ofSize: 16, weight: .semibold), .foregroundColor: on ? NSColor.black : NSColor.white])
            a.draw(at: CGPoint(x: r.midX - a.size().width / 2, y: r.midY - a.size().height / 2)); hits.append((r, .tab(i)))
        }
        if g.tab == 0 {
            text("Press Space to ski", CGPoint(x: cx, y: top - 262), 30, .bold, align: 0.5)
            text("Rest two fingers on the trackpad. Slide to carve, spread to brake, throw them forward to jump.", CGPoint(x: cx, y: top - 296), 15, .medium, dim, align: 0.5)
            hits.append((CGRect(x: cx - 200, y: top - 270, width: 400, height: 50), .start))
            let r = CGRect(x: cx - 80, y: top - 372, width: 160, height: 34); NSColor(white: 1, alpha: 0.14).setFill(); NSBezierPath(roundedRect: r, xRadius: 17, yRadius: 17).fill()
            text("Trackpad test", CGPoint(x: cx, y: r.minY + 9), 13, .medium, align: 0.5); hits.append((r, .test))
        } else {
            let cw: CGFloat = 156, ch: CGFloat = 132, gap: CGFloat = 12
            var y = top - 172
            for (title, list) in [("On the snow", Lesson.all.indices.filter { !Lesson.all[$0].trick.inAir }), ("In the air", Lesson.all.indices.filter { Lesson.all[$0].trick.inAir })] {
                text(title, CGPoint(x: cx, y: y), 15, .semibold, dim, align: 0.5)
                let w = CGFloat(list.count) * (cw + gap) - gap
                for (k, i) in list.enumerated() { card(CGRect(x: cx - w / 2 + CGFloat(k) * (cw + gap), y: y - ch - 10, width: cw, height: ch), i, g, time) }
                y -= ch + 52
            }
            let l = Lesson.all[g.selected]
            text(l.how, CGPoint(x: cx, y: y - 8), 18, .semibold, align: 0.5)
            text("\(g.learned.count) of \(Lesson.all.count) learned. Arrow keys to choose, Space to start.", CGPoint(x: cx, y: y - 34), 13, .regular, dim, align: 0.5)
        }
        text("Command-Q to quit", CGPoint(x: cx, y: 22), 12, .regular, dim, align: 0.5)
    }
    private func card(_ r: CGRect, _ i: Int, _ g: GameState, _ time: Float) {
        let l = Lesson.all[i], on = g.selected == i
        panel(r, 12, on ? 0.92 : 0.66)
        if on { NSColor.white.setStroke(); let b = NSBezierPath(roundedRect: r.insetBy(dx: 1, dy: 1), xRadius: 11, yRadius: 11); b.lineWidth = 2; b.stroke() }
        let k: CGFloat = 0.98, p = CGRect(x: r.midX - 121 * k / 2, y: r.maxY - 14 - 74 * k, width: 121 * k, height: 74 * k)
        NSColor(white: 1, alpha: 0.10).setFill(); NSBezierPath(roundedRect: p, xRadius: 6, yRadius: 6).fill()
        let air = l.trick == .jump
        guide(p, k, air ? Lesson.throwFrom : l.from, air ? Lesson.throwTo : l.to, l.move, on ? Double(time) : nil, small: true)
        let done = g.learned.contains(l.trick.rawValue)
        text(l.trick.name, CGPoint(x: r.midX + (done ? -8 : 0), y: r.minY + 13), 13, .semibold, align: 0.5)
        if done { check(CGPoint(x: r.maxX - 24, y: r.minY + 15)) }
        hits.append((r, .lesson(i)))
    }

    // MARK: finger guide
    /// Dotted lines from start to finish, blue for the left finger and red for the right, with a ring showing the timing.
    private func guide(_ r: CGRect, _ k: CGFloat, _ from: [SIMD2<Double>], _ to: [SIMD2<Double>], _ move: Lesson.Move, _ time: Double?, small: Bool = false) {
        func at(_ q: SIMD2<Double>) -> CGPoint { CGPoint(x: r.minX + q.x * k, y: r.minY + q.y * k) }
        let ring: CGFloat = small ? 5 : 13, width: CGFloat = small ? 2.4 : 5
        for s in 0..<2 {
            let c = color(s), a = at(from[s]), b = at(to[s]), dx = b.x - a.x, dy = b.y - a.y, len = hypot(dx, dy)
            c.setStroke(); c.setFill()
            let o = NSBezierPath(ovalIn: CGRect(x: a.x - ring, y: a.y - ring, width: ring * 2, height: ring * 2)); o.lineWidth = small ? 1.5 : 2.5
            if move == .lift {
                o.stroke()
                if s == 0 {     // the finger that lifts: a pulse spreading out
                    let f = time.map { CGFloat(($0 / 1.3).truncatingRemainder(dividingBy: 1)) } ?? 0.6, q = ring * (1 + 1.3 * f)
                    c.withAlphaComponent(1 - f).setStroke(); let p = NSBezierPath(ovalIn: CGRect(x: a.x - q, y: a.y - q, width: q * 2, height: q * 2)); p.lineWidth = width * 0.6
                    p.setLineDash([0.1, width * 1.7], count: 2, phase: 0); p.lineCapStyle = .round; p.stroke()
                    if !small { text("lift", CGPoint(x: a.x, y: a.y + 36), 14, .bold, c, align: 0.5) }
                } else { o.fill(); if !small { text("stay", CGPoint(x: a.x, y: a.y + 36), 14, .bold, c, align: 0.5) } }
                continue
            }
            o.stroke(); guard len > 1 else { continue }
            let ux = dx / len, uy = dy / len, head: CGFloat = small ? 6 : 14
            let l = NSBezierPath(); l.move(to: CGPoint(x: a.x + ux * (ring + width), y: a.y + uy * (ring + width))); l.line(to: CGPoint(x: b.x - ux * head, y: b.y - uy * head))
            l.lineWidth = width; l.lineCapStyle = .round; l.setLineDash([0.1, width * 1.8], count: 2, phase: 0); l.stroke()
            let h = NSBezierPath(); h.move(to: b); h.line(to: CGPoint(x: b.x - ux * head - uy * head * 0.62, y: b.y - uy * head + ux * head * 0.62))
            h.line(to: CGPoint(x: b.x - ux * head + uy * head * 0.62, y: b.y - uy * head - ux * head * 0.62)); h.close(); h.fill()
            if let time {
                let f = CGFloat(min(max((time / 1.5).truncatingRemainder(dividingBy: 1) * 2 - 0.4, 0), 1)), q = CGPoint(x: a.x + dx * f, y: a.y + dy * f), z = ring * 0.8
                NSColor.white.withAlphaComponent(0.9).setStroke(); c.withAlphaComponent(0.45).setFill()
                let g = NSBezierPath(ovalIn: CGRect(x: q.x - z, y: q.y - z, width: z * 2, height: z * 2)); g.lineWidth = small ? 1 : 2; g.fill(); g.stroke()
            }
        }
    }

    // MARK: play
    private func title(_ p: CGPoint, _ a: String, _ b: String) {
        text(a, CGPoint(x: p.x, y: p.y - 62), 32, .bold, align: 0.5)
        text(b, CGPoint(x: p.x, y: p.y - 88), 17, .semibold, NSColor(white: 1, alpha: 0.95), align: 0.5)
    }
    private func lesson(_ p: CGPoint, _ s: School) {
        let l = s.lesson, air = l.trick.inAir && l.trick != .jump
        switch s.phase {
        case .demo: title(p, l.trick.name, "Watch the skis and the dots. " + l.how)
        case .done: title(p, "\(l.trick.name) learned", "Press Space for the next lesson")
        case .practice:
            let next = s.showThrow ? (air ? "1. Throw both fingers forward and off" : l.how) : air ? "2. Fingers back down, then follow the dots" : l.how
            title(p, "Your turn: \(l.trick.name)", s.message.isEmpty ? next : s.message)
        }
        text(s.phase == .done ? "" : l.tip, CGPoint(x: p.x, y: p.y - 112), 13, .regular, dim, align: 0.5)
        guard s.phase != .demo else { return }
        for i in 0..<School.needed {
            let b = NSBezierPath(ovalIn: CGRect(x: p.x - 16 + CGFloat(i) * 20, y: p.y - 134, width: 12, height: 12))
            if i < s.wins { HUD.green.setFill(); b.fill() } else { NSColor.white.setStroke(); b.lineWidth = 1.5; b.stroke() }
        }
    }
    private func popup(_ p: CGPoint, _ w: World) {
        guard let t = w.lastTrick, w.time - t.time < 2.6 else { return }
        title(p, t.result.title, t.result.points == 0 ? "Finish the move before you land" : "+\(t.result.points.formatted())" + (t.result.sketchy ? "  sketchy landing" : t.result.tricks.count > 1 ? "  combo x\(t.result.tricks.count)" : ""))
    }
    private func prompt(_ p: CGPoint, _ g: GuidedTest) {
        if g.done {
            title(p, g.passed == g.steps.count ? "Trackpad test passed" : "Test finished: \(g.passed) of \(g.steps.count) passed", "Results saved. Press Esc for the menu")
            return
        }
        title(p, g.steps[g.index].title, g.steps[g.index].hint)
        let r = CGRect(x: p.x - 110, y: p.y - 106, width: 220, height: 5)
        NSColor(white: 0, alpha: 0.35).setFill(); NSBezierPath(roundedRect: r, xRadius: 2.5, yRadius: 2.5).fill()
        NSColor.white.setFill(); NSBezierPath(roundedRect: CGRect(x: r.minX, y: r.minY, width: max(5, r.width * g.progress), height: 5), xRadius: 2.5, yRadius: 2.5).fill()
    }
    private func steps(_ p: CGPoint, _ g: GuidedTest) {
        let h = CGFloat(g.steps.count) * 24 + 24
        panel(CGRect(x: p.x, y: p.y - h, width: 190, height: h))
        for (i, s) in g.steps.enumerated() {
            let y = p.y - 34 - CGFloat(i) * 24, ok = s.seconds != nil, cur = i == g.index
            if ok { check(CGPoint(x: p.x + 15, y: y + 3)) } else {
                let b = NSBezierPath(ovalIn: CGRect(x: p.x + 16.5, y: y + 4.5, width: 7, height: 7)); b.lineWidth = 1.5; (cur ? NSColor.white : dim).setStroke(); b.stroke(); if cur { NSColor.white.setFill(); b.fill() }
            }
            text(s.title + (s.skipped ? " (skipped)" : ""), CGPoint(x: p.x + 36, y: y), 13, cur ? .semibold : .regular, cur || ok ? .white : dim)
        }
    }

    private func pad(_ p: CGPoint, _ t: SkiTracker, _ school: School?, _ time: Double) {
        let k: CGFloat = school == nil ? 2.3 : 3.2, r = CGRect(x: p.x, y: p.y, width: t.padSize.x * k, height: t.padSize.y * k)
        panel(r, 12, school == nil ? 0.62 : 0.80); NSColor(white: 1, alpha: 0.28).setStroke()
        NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: 12, yRadius: 12).stroke()
        func at(_ q: CGPoint) -> CGPoint { CGPoint(x: r.minX + q.x * k, y: r.minY + q.y * k) }
        if let s = school {
            let l = s.lesson
            if s.phase != .done { guide(r, k, s.showThrow ? Lesson.throwFrom : l.from, s.showThrow ? Lesson.throwTo : l.to, s.showThrow ? .flick : l.move, s.phase == .practice ? time : nil) }
            let label = s.phase == .demo ? "Watch" : s.phase == .done ? "Learned" : !l.trick.inAir ? "Your turn" : s.showThrow ? "Your turn: throw" : "Now the trick"
            text(label, CGPoint(x: r.minX + 2, y: r.maxY + 26), 16, .bold)
            if l.move == .hold && !s.showThrow && s.phase != .done { text("then hold", CGPoint(x: r.midX, y: r.minY + 10), 13, .semibold, dim, align: 0.5) }
        } else if !t.control.down.contains(true) { text("Rest two fingers on the trackpad", CGPoint(x: r.midX, y: r.midY - 8), 13, .medium, dim, align: 0.5); return }
        for s in 0..<2 {
            let c = color(s)
            if school == nil {
                let n = at(CGPoint(x: t.neutral[s].x, y: t.neutral[s].y)); c.withAlphaComponent(0.5).setStroke()
                let o = NSBezierPath(ovalIn: CGRect(x: n.x - 13, y: n.y - 13, width: 26, height: 26)); o.setLineDash([3, 3], count: 2, phase: 0); o.stroke()
            }
            guard t.control.down[s] else { continue }
            if trail[s].count > 1 { let l = NSBezierPath(); l.move(to: at(trail[s][0])); trail[s].dropFirst().forEach { l.line(to: at($0)) }; l.lineWidth = 3; l.lineJoinStyle = .round; l.lineCapStyle = .round; c.withAlphaComponent(0.4).setStroke(); l.stroke() }
            let q = at(CGPoint(x: t.raw[s].x, y: t.raw[s].y)), z: CGFloat = school == nil ? 12 : 15, b = NSBezierPath(ovalIn: CGRect(x: q.x - z, y: q.y - z, width: z * 2, height: z * 2))
            c.setFill(); b.fill(); NSColor.white.setStroke(); b.lineWidth = 1.5; b.stroke()
            text(s == 0 ? "L" : "R", CGPoint(x: q.x, y: q.y - 8), 13, .bold, align: 0.5)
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
