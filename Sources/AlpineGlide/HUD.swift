import AppKit
import SkiInput

struct Metrics { var fps = 0.0, gpu = 0.0, hz = 0.0, latency: Double?, p95: Double? }

/// What the player is doing, and where they are in the menu.
final class GameState {
    enum Mode { case free, test, lesson(School) }
    var mode = Mode.free, running = false, showPanels = true
    var pauseSettings = false            // settings opened from the pause screen
    var paused = false                   // stopped partway down, with the world held still
    enum Run { case free, hills, training, trail(Int), jump(Int), wing(Int) }
    var run = Run.free, grade = Grade.medium
    var editing = false                  // the ski maker is open
    var shelf = 0                        // the open tab in the ski shop
    var short = 0, shortSkin = -1        // coins missing for the skis last clicked
    var lastJump: [Double]?, lastWing: Int?      // the records before the attempt just finished
    var lastMetres = 0            // furthest in Training before this run
    var lastBest: Double?         // best time on this trail before the run just finished
    var title = true              // still on the title screen
    var page: Page?, lesson = 0               // the open menu page, and the last lesson taken
    var guided = GuidedTest(), profile = Profile()
    var school: School? { if case .lesson(let s) = mode { return s }; return nil }
}
/// Draws the on-screen panels. Plain drawing, so screenshots and the live app share the same code.
final class HUD {
    static let blue = NSColor(srgbRed: 0.30, green: 0.58, blue: 1, alpha: 1), red = NSColor(srgbRed: 1, green: 0.32, blue: 0.32, alpha: 1)
    static let gold = NSColor(srgbRed: 1, green: 0.80, blue: 0.30, alpha: 1), loss = NSColor(srgbRed: 1, green: 0.40, blue: 0.36, alpha: 1)
    static let green = NSColor(srgbRed: 0.45, green: 0.95, blue: 0.65, alpha: 1)
    var hits: [(rect: CGRect, id: String, hit: MenuHit)] = []
    var mouse: CGPoint?, focus: String?, heat: [String: CGFloat] = [:], lastMenu = 0.0
    var paid: (coins: Int, at: Double)?       // coins just taken from the coin shop
    var forceHover: String?, forceHeat: CGFloat = 1       // for screenshots
    var titleAt = CACurrentMediaTime(), forceTitle: Double?      // when the title appeared
    var skiPictures: [String: NSImage] = [:]
    var coachWay = 0
    var board = false        // wording and pictures for a snowboard
    func gear(_ skis: String, _ snowboard: String) -> String { board ? snowboard : skis }
    private var airShown: Float = -10
    private var trail: [[CGPoint]] = [[], []]
    let dim = NSColor(white: 1, alpha: 0.72)
    private func color(_ s: Int) -> NSColor { s == 0 ? HUD.blue : HUD.red }

    @discardableResult
    func text(_ s: String, _ p: CGPoint, _ size: CGFloat, _ w: NSFont.Weight = .regular, _ c: NSColor = .white, align: CGFloat = 0) -> CGFloat {
        let sh = NSShadow(); sh.shadowColor = NSColor(srgbRed: 0.02, green: 0.04, blue: 0.09, alpha: 0.75); sh.shadowBlurRadius = size > 20 ? 10 : 4
        let n = NSAttributedString(string: s, attributes: [.shadow: sh, .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: w), .foregroundColor: c])
        n.draw(at: CGPoint(x: p.x - n.size().width * align, y: p.y)); return n.size().width
    }
    func panel(_ r: CGRect, _ radius: CGFloat = 14, _ alpha: CGFloat = 0.62) {
        NSColor(srgbRed: 0.03, green: 0.05, blue: 0.09, alpha: alpha).setFill(); NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill()
    }
    func check(_ p: CGPoint) {
        let b = NSBezierPath(); b.move(to: CGPoint(x: p.x, y: p.y + 5)); b.line(to: CGPoint(x: p.x + 4, y: p.y + 1)); b.line(to: CGPoint(x: p.x + 11, y: p.y + 10))
        b.lineWidth = 2; b.lineCapStyle = .round; HUD.green.setStroke(); b.stroke()
    }

    var flagPictures: [String: NSImage] = [:]
    static let grey = NSColor(white: 0.80, alpha: 1)
    var inset: CGFloat = 0          // room for the notch at the top while skiing
    static let showFPS = true       // temporary: set to false to remove the counter at the bottom right
    var scroll: CGFloat = 0, scrollEnd: CGFloat = 0, scrolledTo: String?       // how far down the shop is scrolled, and how far it goes
    func draw(_ size: CGSize, _ w: World, _ g: GameState, _ m: Metrics) {
        board = g.profile.ride == 1
        let t = w.tracker, W = size.width, H = size.height
        for s in 0..<2 {
            if t.control.down[s] { trail[s].append(CGPoint(x: t.raw[s].x, y: t.raw[s].y)); if trail[s].count > 40 { trail[s].removeFirst() } } else { trail[s] = [] }
        }
        guard g.running else { if g.paused { pauseCard(size, w, g) } else if g.title { title(size, g) } else { menu(size, w, g) }; return }
        if let t = w.ride, let i = w.trail { lift(size, Mountain.all[i], CGFloat(t / World.rideTime), w.gondola); return }
        // A quick white-out hides the jump back to the start.
        let fade = 1 - CGFloat(w.time - w.restartedAt) / 0.45
        if fade > 0 { NSColor(srgbRed: 0.93, green: 0.96, blue: 1, alpha: fade * fade).setFill(); CGRect(origin: .zero, size: size).fill() }
        if w.offAt != nil { text("Space  skip", CGPoint(x: W - 24, y: H - 28 - inset), 11, .medium, dim, align: 1); return }
        wastedScreen(size, w); if w.wasted > 0.3 { return }        // nothing else on screen
        if w.sport != nil { sportHUD(size, w, g, m); return }
        catchRing(size, w, Double(w.time))
        let T = H - inset
        let top = CGPoint(x: W / 2, y: T - 36), keys: String
        switch g.mode {
        case .test:
            if g.showPanels { steps(CGPoint(x: 24, y: T - 24), g.guided) }
            prompt(top, g.guided); keys = "N  skip     R  restart     C  view     T  next sky     Esc  menu"
        case .free:
            popup(top, w, g); if case .hills = g.run { coach(size, w) }; keys = (w.trail != nil || Snow.lanes ? "P  restart     " : "") + "E  focus     " + gear("R  poles     ", "") + "C  view     T  next sky     H  panels     Esc  pause"
            if w.tricks.score > 0 { text("Score", CGPoint(x: 24, y: T - 42), 13, .medium, dim); text("\(w.tricks.score.formatted())", CGPoint(x: 24, y: T - 80), 32, .bold) }
            coins(g.profile.coins, CGPoint(x: 24, y: w.tricks.score > 0 ? T - 108 : T - 44), 16)
            focusBar(CGPoint(x: W / 2, y: 34), w); if w.motion.rail != nil && !w.motion.onRamp { balanceBar(CGPoint(x: W / 2, y: H * 0.24), w.motion.balance) }
            stack(CGPoint(x: 24, y: w.tricks.score > 0 ? T - 158 : T - 94), w)
        case .lesson(let s):
            lesson(top, s); keys = s.phase == .demo ? "Space  my turn     N  next lesson     C  view     Esc  menu" : "Space  \(s.phase == .done ? "next lesson" : "watch again")     N  next lesson     C  view     Esc  menu"
        }
        text(keys, CGPoint(x: W - 24, y: T - 28), 11, .medium, dim, align: 1)
        if g.showPanels || g.school != nil { pad(CGPoint(x: 24, y: 24), t, g.school, Double(w.time)) }
        if g.showPanels && g.school == nil { stats(CGPoint(x: W - 24, y: 24), w, m, numbers: g.profile.numbers == 1) }
    }

    /// Hills: which way the next gap between the mounds is, until a few turns have been linked.
    private func coach(_ s: CGSize, _ w: World) {
        guard w.moguls.best < 6, !w.motion.airborne, w.motion.crash == 0 else { return }
        let m = w.motion, x = s.width / 2, y = s.height * 0.40
        if w.time - w.restartedAt < 4 { title(CGPoint(x: x, y: y + 90), "Turn left, then right, then left", "Slide both fingers sideways and follow the arrows between the mounds. Every linked turn scores"); return }
        func high(_ side: Double) -> Double { [5.0, 7, 9].reduce(0) { $0 + Snow.mound(m.x + sin(m.heading) * $1 + side * 2.3, m.z - cos(m.heading) * $1) } }
        let l = high(-1), r = high(1); if abs(l - r) > 0.25 { coachWay = l < r ? -1 : 1 }; guard coachWay != 0 else { return }
        let c = coachWay < 0 ? color(0) : color(1), k = CGFloat(coachWay), b = NSBezierPath(), o = CGPoint(x: x + k * 90, y: y + 16)
        b.move(to: CGPoint(x: o.x + k * 46, y: o.y)); b.line(to: CGPoint(x: o.x, y: o.y + 30)); b.line(to: CGPoint(x: o.x, y: o.y + 12)); b.line(to: CGPoint(x: o.x - k * 40, y: o.y + 12)); b.line(to: CGPoint(x: o.x - k * 40, y: o.y - 12)); b.line(to: CGPoint(x: o.x, y: o.y - 12)); b.line(to: CGPoint(x: o.x, y: o.y - 30)); b.close()
        c.setFill(); b.fill(); NSColor.white.setStroke(); b.lineWidth = 3; b.stroke()
        text(coachWay < 0 ? "Left" : "Right", CGPoint(x: x - k * 30, y: y), 28, .black, align: 0.5)
    }

    // MARK: finger guide
    /// Dotted lines from start to finish, blue for the left finger and red for the right, with a ring showing the timing.
    func guide(_ r: CGRect, _ k: CGFloat, _ from: [SIMD2<Double>], _ to: [SIMD2<Double>], _ move: Lesson.Move, _ time: Double?, small: Bool = false) {
        func at(_ q: SIMD2<Double>) -> CGPoint { CGPoint(x: r.minX + q.x * k, y: r.minY + q.y * k) }
        let ring: CGFloat = small ? 5 : 13, width: CGFloat = small ? 2.4 : 5
        for s in 0..<2 {
            let c = color(s), a = at(from[s]), b = at(to[s]), dx = b.x - a.x, dy = b.y - a.y, len = hypot(dx, dy)
            c.setStroke(); c.setFill()
            let o = NSBezierPath(ovalIn: CGRect(x: a.x - ring, y: a.y - ring, width: ring * 2, height: ring * 2)); o.lineWidth = small ? 1.5 : 2.5
            if let lifts = move.lifts {
                o.stroke()
                if s == lifts {     // the finger that lifts: a pulse spreading out
                    let f = time.map { CGFloat(($0 / 1.3).truncatingRemainder(dividingBy: 1)) } ?? 0.6, q = ring * (1 + 1.3 * f)
                    c.withAlphaComponent(1 - f).setStroke(); let p = NSBezierPath(ovalIn: CGRect(x: a.x - q, y: a.y - q, width: q * 2, height: q * 2)); p.lineWidth = width * 0.6
                    p.setLineDash([0.1, width * 1.7], count: 2, phase: 0); p.lineCapStyle = .round; p.stroke()
                    if !small { text("lift", CGPoint(x: a.x + (board ? 44 : 0), y: a.y + (board ? -8 : 36)), 14, .bold, c, align: 0.5) }
                } else { o.fill(); if !small { text("stay", CGPoint(x: a.x + (board ? 44 : 0), y: a.y + (board ? -8 : 36)), 14, .bold, c, align: 0.5) } }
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

    /// Where to put both fingers down for a catch: targets with a ring closing on them.
    private func taps(_ r: CGRect, _ k: CGFloat, _ time: Double) {
        for s in 0..<2 {
            let c = CGPoint(x: r.minX + Lesson.hands(board: board).tap[s].x * k, y: r.minY + Lesson.hands(board: board).tap[s].y * k), f = CGFloat((time / 0.5).truncatingRemainder(dividingBy: 1))
            for (q, w, a) in [(CGFloat(17), CGFloat(3), CGFloat(1)), (17 + 24 * (1 - f), 5, f)] {
                let b = NSBezierPath(ovalIn: CGRect(x: c.x - q, y: c.y - q, width: q * 2, height: q * 2)); b.lineWidth = w; b.lineCapStyle = .round; b.setLineDash([0.1, 9], count: a == 1 ? 0 : 2, phase: 0)
                color(s).withAlphaComponent(a).setStroke(); b.stroke()
            }
        }
    }

    // MARK: play
    func title(_ p: CGPoint, _ a: String, _ b: String) {
        text(a, CGPoint(x: p.x, y: p.y - 62), 32, .bold, align: 0.5)
        text(b, CGPoint(x: p.x, y: p.y - 88), 17, .semibold, NSColor(white: 1, alpha: 0.95), align: 0.5)
    }
    private func lesson(_ p: CGPoint, _ s: School) {
        let l = s.lesson, air = l.trick.inAir && !l.trick.isJump
        switch s.phase {
        case .demo: title(p, l.trick.name, "Watch the \(gear("skis", "board")) and the dots. " + l.how)
        case .done: title(p, "\(l.trick.name) learned", "Press Space for the next lesson")
        case .practice:
            let next = s.showCatch ? (l.move == .hold ? "3. Bring your fingers back before you land" : "3. Let go, then put both fingers down when the ring turns green") : s.showThrow ? (air ? "1. Throw both fingers forward and off" : l.how) : air ? "2. Fingers back down, then follow the dots" : l.how
            title(p, "Your turn: \(l.trick.name)", s.message.isEmpty ? next : s.message)
        }
        text(s.phase == .done ? "" : l.tip, CGPoint(x: p.x, y: p.y - 112), 13, .regular, dim, align: 0.5)
        guard s.phase != .demo else { return }
        for i in 0..<School.needed {
            let b = NSBezierPath(ovalIn: CGRect(x: p.x - 16 + CGFloat(i) * 20, y: p.y - 134, width: 12, height: 12))
            if i < s.wins { HUD.green.setFill(); b.fill() } else { NSColor.white.setStroke(); b.lineWidth = 1.5; b.stroke() }
        }
    }
    func coinWidth(_ n: Int, _ size: CGFloat) -> CGFloat { NSAttributedString(string: n.formatted(), attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: .bold)]).size().width + size * 1.35 }
    /// A gold coin and an amount. Returns the width drawn.
    @discardableResult
    func coins(_ n: Int, _ p: CGPoint, _ size: CGFloat, align: CGFloat = 0) -> CGFloat {
        let s = n.formatted(), w = coinWidth(n, size), x = p.x - w * align
        let c = CGRect(x: x, y: p.y + size * 0.12, width: size, height: size), gold = NSColor(srgbRed: 1, green: 0.78, blue: 0.20, alpha: 1), dark = NSColor(srgbRed: 0.72, green: 0.46, blue: 0.05, alpha: 1)
        dark.setFill(); NSBezierPath(ovalIn: c).fill(); gold.setFill(); NSBezierPath(ovalIn: c.insetBy(dx: size * 0.08, dy: size * 0.08)).fill()
        dark.setStroke(); let r = NSBezierPath(ovalIn: c.insetBy(dx: size * 0.25, dy: size * 0.25)); r.lineWidth = size * 0.08; r.stroke()
        text(s, CGPoint(x: x + size * 1.35, y: p.y), size, .bold); return w
    }
    static func clock(_ t: Double) -> String { String(format: "%d:%04.1f", Int(t) / 60, t.truncatingRemainder(dividingBy: 60)) }
    /// The bottom of a trail: your time, and what to do next.
    private func finishCard(_ p: CGPoint, _ w: World, _ g: GameState) {
        guard let i = w.trail else { if w.training { distanceCard(p, w, g) }; return }
        let m = Mountain.all[i], n = Mountain.all[World.after(i)], r = CGRect(x: p.x - 230, y: p.y - 356, width: 460, height: 316), x = p.x
        panel(r, 18, 0.80)
        text(m.name, CGPoint(x: x, y: r.maxY - 46), 20, .bold, align: 0.5)
        text(HUD.clock(w.trailTime), CGPoint(x: x, y: r.maxY - 116), 56, .heavy, align: 0.5)
        let best = g.lastBest.map { w.trailTime < $0 ? String(format: "New best, %.1f s faster", $0 - w.trailTime) : "Best \(HUD.clock($0))" } ?? "First time down"
        text(best + (w.tricks.score > 0 ? "     Score \(w.tricks.score.formatted())" : ""), CGPoint(x: x, y: r.maxY - 146), 16, .semibold, w.trailTime < g.lastBest ?? .infinity ? HUD.green : .white, align: 0.5)
        let d = w.trailTime - m.target
        text(d < 0 ? String(format: "You beat the target by %.1f s", -d) : String(format: "%.1f s off the target of %@", d, HUD.clock(m.target)), CGPoint(x: x, y: r.maxY - 172), 16, .bold, d < 0 ? HUD.green : HUD.gold, align: 0.5)
        for (k, (key, what)) in [("Space", "Ride the lift to \(n.name)"), ("P", gear("Ski it again", "Ride it again")), ("Esc", "Menu")].enumerated() {
            let y = r.minY + 90 - CGFloat(k) * 32
            text(key, CGPoint(x: x - 100, y: y), 16, .bold, HUD.green, align: 1); text(what, CGPoint(x: x - 82, y: y), 16, .semibold)
        }
    }
    /// The end of a run in Training: how far you got.
    private func distanceCard(_ p: CGPoint, _ w: World, _ g: GameState) {
        let r = CGRect(x: p.x - 210, y: p.y - 316, width: 420, height: 256), x = p.x, now = Int(w.reached), new = now > g.lastMetres
        panel(r, 18, 0.80)
        text("Training", CGPoint(x: x, y: r.maxY - 46), 20, .bold, align: 0.5)
        text("\(now.formatted()) m", CGPoint(x: x, y: r.maxY - 116), 56, .heavy, align: 0.5)
        text(g.lastMetres == 0 ? "Your first distance to beat" : new ? "New best, \((now - g.lastMetres).formatted()) m further" : "Best \(g.lastMetres.formatted()) m", CGPoint(x: x, y: r.maxY - 148), 17, .bold, new ? HUD.green : .white, align: 0.5)
        for (k, (key, what)) in [("Space", "Go again"), ("Esc", "Menu")].enumerated() {
            let y = r.minY + 58 - CGFloat(k) * 32
            text(key, CGPoint(x: x - 20, y: y), 16, .bold, HUD.green, align: 1); text(what, CGPoint(x: x - 2, y: y), 16, .semibold)
        }
    }
    private func lift(_ s: CGSize, _ m: Mountain, _ k: CGFloat, _ gondola: Bool) {
        let x = s.width / 2, y = s.height - 96 - inset, r = CGRect(x: x - 150, y: y - 84, width: 300, height: 6)
        text(m.name, CGPoint(x: x, y: y), 46, .black, align: 0.5); text(m.country, CGPoint(x: x, y: y - 26), 18, .semibold, HUD.grey, align: 0.5)
        let wide = text("\(m.length.formatted()) m     Time to beat \(HUD.clock(m.target))     \(m.grade.rawValue)", CGPoint(x: x, y: y - 60), 16, .semibold, align: 0.5)
        sign(m.grade, CGPoint(x: x + wide / 2 + (m.grade == .extreme ? 28 : 20), y: y - 50))
        NSColor(white: 0, alpha: 0.4).setFill(); NSBezierPath(roundedRect: r, xRadius: 3, yRadius: 3).fill()
        NSColor.white.setFill(); NSBezierPath(roundedRect: CGRect(x: r.minX, y: r.minY, width: max(6, r.width * k), height: 6), xRadius: 3, yRadius: 3).fill()
        text("Loading" + String(repeating: ".", count: Int(k * 18) % 4), CGPoint(x: x - 38, y: r.minY - 32), 20, .bold)
        text("Slide your fingers to look around", CGPoint(x: x, y: 30), 15, .semibold, dim, align: 0.5)
        text("Space  skip the lift     Esc  pause", CGPoint(x: s.width - 24, y: s.height - 28 - inset), 11, .medium, dim, align: 1)
        // Fades in from white. Stepping out of a gondola is a quick cut to outside it.
        let f = max(1 - k * 14, gondola ? (k - 0.95) * 20 : 0, 0); if f > 0 { NSColor(srgbRed: 0.93, green: 0.96, blue: 1, alpha: min(f, 1)).setFill(); CGRect(origin: .zero, size: s).fill() }
    }
    private func focusBar(_ p: CGPoint, _ w: World) {
        let r = CGRect(x: p.x - 110, y: p.y, width: 220, height: 10), k = CGFloat(w.charge), c = w.focusing ? NSColor(srgbRed: 0.45, green: 0.85, blue: 1, alpha: 1) : k > 0.99 ? NSColor.white : NSColor(white: 1, alpha: 0.6)
        NSColor(white: 0, alpha: 0.45).setFill(); NSBezierPath(roundedRect: r, xRadius: 5, yRadius: 5).fill()
        if k > 0.02 { c.setFill(); NSBezierPath(roundedRect: CGRect(x: r.minX, y: r.minY, width: max(10, r.width * k), height: 10), xRadius: 5, yRadius: 5).fill() }
        text(w.focusing ? "Focus" : k > 0.99 ? "E  Focus" : "Focus charging", CGPoint(x: p.x, y: p.y + 15), 14, .bold, c, align: 0.5)
    }
    /// The dot shows how far over you are. Slide your fingers the other way to bring it back.
    private func balanceBar(_ p: CGPoint, _ b: Double) {
        let half: CGFloat = 170, k = CGFloat(b), c = abs(k) < 0.4 ? HUD.green : abs(k) < 0.7 ? HUD.gold : HUD.loss
        func at(_ x: CGFloat) -> CGPoint { CGPoint(x: p.x + x * half, y: p.y + 26 * (1 - x * x)) }      // a gentle arch
        func arc(_ a: CGFloat, _ b: CGFloat, _ w: CGFloat, _ col: NSColor) { let l = NSBezierPath(); l.move(to: at(a)); for i in 1...24 { l.line(to: at(a + (b - a) * CGFloat(i) / 24)) }; l.lineWidth = w; l.lineCapStyle = .round; col.setStroke(); l.stroke() }
        arc(-1, 1, 14, NSColor(white: 0, alpha: 0.5)); arc(-1, -0.7, 6, HUD.loss); arc(0.7, 1, 6, HUD.loss); arc(-0.4, 0.4, 6, HUD.green)
        let q = at(k), o = NSBezierPath(ovalIn: CGRect(x: q.x - 13, y: q.y - 13, width: 26, height: 26)); c.setFill(); o.fill(); NSColor.white.setStroke(); o.lineWidth = 3; o.stroke()
        text("Balance", CGPoint(x: p.x, y: p.y - 14), 16, .bold, align: 0.5)
    }
    /// Points still at risk, with the time left until they are safe.
    private func stack(_ p: CGPoint, _ w: World) {
        let t = w.tricks
        if t.stack > 0 {
            text("+\(t.stack.formatted())", p, 26, .bold, HUD.gold); text(t.stacked == 1 ? "1 trick" : "\(t.stacked) tricks", CGPoint(x: p.x, y: p.y - 20), 13, .medium)
            let r = CGRect(x: p.x, y: p.y - 32, width: 120, height: 5), k = CGFloat(1 - t.idle / TrickEngine.patience)
            NSColor(white: 0, alpha: 0.4).setFill(); NSBezierPath(roundedRect: r, xRadius: 2.5, yRadius: 2.5).fill()
            HUD.gold.setFill(); NSBezierPath(roundedRect: CGRect(x: r.minX, y: r.minY, width: max(5, r.width * k), height: 5), xRadius: 2.5, yRadius: 2.5).fill()
        } else if let n = w.stackNews, w.time - n.time < 2 {
            let won = n.points > 0
            text("\(won ? "+" : "-")\(abs(n.points).formatted())", p, 26, .bold, won ? HUD.green : HUD.loss); text(won ? "Banked" : "Lost", CGPoint(x: p.x, y: p.y - 20), 13, .medium)
        }
    }
    private func pauseCard(_ s: CGSize, _ w: World, _ g: GameState) {
        NSColor(srgbRed: 0.02, green: 0.04, blue: 0.09, alpha: 0.55).setFill(); CGRect(origin: .zero, size: s).fill(); warm()
        if g.pauseSettings {
            let a = CGRect(x: s.width / 2 - 320, y: s.height / 2 - 300, width: 640, height: 600); panel(a.insetBy(dx: -34, dy: -24), 22, 0.72)
            settingsPage(a, g, test: false)
            let r = CGRect(x: a.minX, y: a.minY + 20, width: 200, height: 46); option(r, "pauseBack", .pauseSettings(false), Page.settings.color, selected: false, radius: 11); text("Back", CGPoint(x: r.midX, y: r.midY - 11), 18, .bold, align: 0.5)
            return
        }
        let x = s.width / 2, y = s.height / 2 + 185
        text("Paused", CGPoint(x: x, y: y), 58, .black, align: 0.5)
        var under = gear("Free Ski", "Free Ride"); if case .hills = g.run { under = "Hills" } else if case .training = g.run { under = "Training" } else if let s = w.jumpSite { under = s.name } else if let s = w.wingSite { under = s.name } else if case .trail(let i) = g.run { under = Mountain.all[i].name + (w.ride == nil ? "     " + HUD.clock(w.trailTime) : "") }
        text(under, CGPoint(x: x, y: y - 30), 20, .semibold, HUD.grey, align: 0.5)
        let list: [(String, MenuHit, NSColor)] = [(gear("Keep skiing", "Keep riding"), .resume, NSColor(srgbRed: 0.05, green: 0.62, blue: 0.36, alpha: 1)), (w.ride == nil ? "Start again" : "Skip the lift", .again, NSColor(srgbRed: 0.10, green: 0.36, blue: 0.90, alpha: 1)), ("Settings", .pauseSettings(true), Page.settings.color), ("Main menu", .leave, NSColor(srgbRed: 0.86, green: 0.12, blue: 0.20, alpha: 1))]
        for (n, (name, hit, c)) in list.enumerated() {
            let r = CGRect(x: x - 160, y: y - 120 - CGFloat(n) * 70, width: 320, height: 58)
            option(r, "pause\(n)", hit, c, selected: false, radius: 13); text(name, CGPoint(x: r.midX, y: r.midY - 14), 23, .bold, align: 0.5)
        }
        text("Esc  keep \(gear("skiing", "riding"))     Arrow keys and Space  choose", CGPoint(x: x, y: y - 376), 13, .medium, dim, align: 0.5)
    }
    private func popup(_ p: CGPoint, _ w: World, _ g: GameState) {
        if w.finished { finishCard(p, w, g); return }
        if w.trail != nil {
            text(HUD.clock(w.trailTime), CGPoint(x: p.x, y: p.y - 2), 22, .bold, align: 0.5)
            let r = CGRect(x: p.x - 130, y: p.y - 12, width: 260, height: 5), k = min(max(w.along / Snow.shape.length, 0), 1)
            NSColor(white: 0, alpha: 0.4).setFill(); NSBezierPath(roundedRect: r, xRadius: 2.5, yRadius: 2.5).fill()
            NSColor.white.setFill(); NSBezierPath(roundedRect: CGRect(x: r.minX, y: r.minY, width: max(5, r.width * k), height: 5), xRadius: 2.5, yRadius: 2.5).fill()
            if let i = w.trail { let q = Mountain.all[i].target; text("Beat \(HUD.clock(q))", CGPoint(x: r.minX - 16, y: p.y - 3), 15, .bold, w.trailTime < q ? HUD.gold : dim, align: 1) }
        } else if w.training {
            text("\(Int(w.reached).formatted()) m", CGPoint(x: p.x, y: p.y - 6), 30, .heavy, align: 0.5)
            if g.lastMetres > 0 { let past = Int(w.reached) > g.lastMetres; text(past ? "New best" : "Best \(g.lastMetres.formatted()) m", CGPoint(x: p.x - 90, y: p.y - 1), 15, .bold, past ? HUD.green : dim, align: 1) }
        } else { text("\(Int(w.runDistance).formatted()) m", CGPoint(x: p.x, y: p.y + 2), 18, .bold, align: 0.5) }
        if w.time - w.polesAt < 2.6 { title(p, w.motion.poles.out ? "Poles out" : "Poles away", w.motion.poles.out ? "Swipe back to push. Rest your fingers to stay slow" : "Double-tap with two fingers to take them out"); return }
        if w.time - w.missedAt < 1.4 { title(p, "Missed the rail", "Line up with the middle of the ramp"); return }
        guard let t = w.lastTrick, w.time - t.time < 2.6 else {
            if let q = w.turn, w.time - q.time < 1.1 { title(p, q.streak == 1 ? "Linked turn" : "\(q.streak) turns in a row", "+\(q.points)") }
            else if w.time - w.restartedAt < 5 {
                switch g.run {
                case .trail(let i): let m = Mountain.all[i]; text(m.name, CGPoint(x: p.x, y: p.y - 62), 32, .bold, align: 0.5); text(m.country, CGPoint(x: p.x, y: p.y - 86), 16, .semibold, HUD.grey, align: 0.5)
                case .hills: break
                case .jump, .wing: break
                case .training: title(p, "Training", "See how far you get. One crash and it is over, so watch out for the penguins!")
                case .free: title(p, gear("Free Ski", "Free Ride"), gear("Throw your fingers on a ramp for bigger air", "One finger above the other: front is the nose, back is the tail. Twist them to brake"))
                }
            }
            return
        }
        if t.result.wipeout { return }
        title(p, t.result.title, "+\(t.result.points.formatted())" + (t.result.perfect ? "  perfect catch" : "") + (t.result.tricks.count > 1 ? "  combo x\(t.result.tricks.count)" : ""))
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

    func pad(_ p: CGPoint, _ t: SkiTracker, _ school: School?, _ time: Double) {
        let k: CGFloat = school == nil ? 2.3 : 3.2, r = CGRect(x: p.x, y: p.y, width: t.padSize.x * k, height: t.padSize.y * k)
        panel(r, 12, school == nil ? 0.62 : 0.80); NSColor(white: 1, alpha: 0.28).setStroke()
        NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: 12, yRadius: 12).stroke()
        func at(_ q: CGPoint) -> CGPoint { CGPoint(x: r.minX + q.x * k, y: r.minY + q.y * k) }
        if let s = school {
            let l = s.lesson
            if s.phase != .done {
                if s.showCatch && l.move == .flick { taps(r, k, time) }
                else if s.showCatch { guide(r, k, l.to, l.from, l.move, s.phase == .practice ? time : nil) }
                else { guide(r, k, s.showThrow ? l.hands.from : l.from, s.showThrow ? l.hands.to : l.to, s.showThrow ? .flick : l.move, s.phase == .practice ? time : nil) }
            }
            let label = s.showCatch && s.phase != .done ? (l.move == .hold ? "Bring them back" : "Tap here to catch") : s.phase == .demo ? "Watch" : s.phase == .done ? "Learned" : !l.trick.inAir ? "Your turn" : s.showThrow ? "Your turn: throw" : "Now the trick"
            text(label, CGPoint(x: r.minX + 2, y: r.maxY + 26), 16, .bold)
            if l.move == .hold && !s.showThrow && !s.showCatch && s.phase != .done { text("then hold", CGPoint(x: r.midX, y: r.minY + 10), 13, .semibold, dim, align: 0.5) }
        } else if !t.control.down.contains(true) { text(gear("Rest two fingers on the trackpad", "Put one finger above the other"), CGPoint(x: r.midX, y: r.midY - 8), 13, .medium, dim, align: 0.5); return }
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
            text(t.frontBack ? (s == 0 ? "F" : "B") : s == 0 ? "L" : "R", CGPoint(x: q.x, y: q.y - 8), 13, .bold, align: 0.5)
        }
    }

    /// Frames a second, under the speed: green when smooth, red when slow.
    func fps(_ p: CGPoint, _ m: Metrics, _ size: CGFloat = 14) {
        if HUD.showFPS { text(String(format: "%.0f fps", m.fps), p, size, .bold, m.fps >= 55 ? HUD.green : m.fps >= 40 ? .systemYellow : .systemRed, align: 1) }
    }

    private func stats(_ p: CGPoint, _ w: World, _ m: Metrics, numbers: Bool) {
        let p = numbers ? p : CGPoint(x: p.x, y: p.y - 118)
        text(String(format: "%.0f", w.motion.shownKPH), CGPoint(x: p.x - 48, y: p.y + 124), 64, .bold, .white, align: 1)
        if w.motion.airborne || w.time - airShown < 2.5 {
            let a = w.motion.airborne ? (w.motion.airTime, w.motion.peak) : (w.motion.lastAir ?? (0, 0))
            if w.motion.airborne { airShown = w.time }
            text(String(format: "Air %.1f s   %.1f m high", a.0, a.1), CGPoint(x: p.x, y: p.y + 206), 20, .bold, .white, align: 1)
        }
        text("km/h", CGPoint(x: p.x, y: p.y + 138), 16, .semibold, dim, align: 1)
        guard numbers else { fps(CGPoint(x: p.x, y: p.y + 119), m); return }
        let ms = { (v: Double?) in v.map { String(format: "%.0f ms", $0 * 1000) } ?? "–" }
        let rows = [("Frame rate", ""), ("Touch updates", String(format: "%.0f Hz", m.hz)), ("Touch to screen", ms(m.latency)), ("Slowest 5%", ms(m.p95)),
                    ("GPU per frame", String(format: "%.1f ms", m.gpu))]
        panel(CGRect(x: p.x - 210, y: p.y, width: 210, height: 118))
        for (i, r) in rows.enumerated() {
            let y = p.y + 97 - CGFloat(i) * 18
            if i == 0 { fps(CGPoint(x: p.x - 14, y: y), m) }
            text(r.0, CGPoint(x: p.x - 196, y: y), 12, .regular, dim); text(r.1, CGPoint(x: p.x - 14, y: y), 12, .semibold, .white, align: 1)
        }
    }
}
