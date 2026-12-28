import AppKit
import simd
import SkiInput

/// Panels and menu pages for ski jumping and speed flying.
extension HUD {
    func sportHUD(_ s: CGSize, _ w: World, _ g: GameState, _ m: Metrics) {
        let T = s.height - inset, top = CGPoint(x: s.width / 2, y: T - 36)
        let over = w.finished || w.jumper?.phase == .done
        text("P  restart     N  next \(w.jumper != nil ? "hill" : "course")     C  view     T  next sky     Esc  \(over ? "menu" : "pause")", CGPoint(x: s.width - 24, y: T - 28), 11, .medium, dim, align: 1)
        coins(g.profile.coins, CGPoint(x: 24, y: T - 44), 16)
        if g.showPanels { pad(CGPoint(x: 24, y: 24), w.tracker, nil, Double(w.time)) }
        if g.showPanels && !over { text(String(format: "%.0f", w.motion.shownKPH), CGPoint(x: s.width - 72, y: 30), 64, .bold, align: 1); text("km/h", CGPoint(x: s.width - 24, y: 44), 18, .bold, .white, align: 1); if g.profile.numbers == 1 { fps(CGPoint(x: s.width - 24, y: 25), m) } }
        if let j = w.jumper, let site = w.jumpSite { jumpHUD(s, top, j, site, w, g) } else if let f = w.wing, let site = w.wingSite { wingHUD(s, top, f, site, w, g) }
    }
    /// One instruction with a moving picture of the trackpad above it.
    func move(_ s: CGSize, _ words: String, _ from: [SIMD2<Double>], _ to: [SIMD2<Double>], _ how: Lesson.Move, _ time: Double) {
        let k: CGFloat = 1.9, p = CGRect(x: s.width * 0.76 - 121 * k / 2, y: s.height * 0.36, width: 121 * k, height: 74 * k)
        panel(p, 14, 0.62); guide(p, k, feet(from), feet(to), how, time)
        let t = words.split(separator: "\n"); for (i, l) in t.enumerated() { text(String(l), CGPoint(x: p.midX, y: p.minY - 36 - CGFloat(i) * 28), 22, .black, align: 0.5) }
    }
    /// The same moves with one finger above the other, for a snowboard.
    private func feet(_ q: [SIMD2<Double>]) -> [SIMD2<Double>] {
        guard board else { return q }; let a = q[0] - SIMD2(46, 37), b = q[1] - SIMD2(76, 37); return [SIMD2(61 + a.x, 50 + a.y * 0.8), SIMD2(61 + b.x, 24 + b.y * 0.8)]
    }
    /// The whole jump in three pictures, shown at the gate.
    private func steps3(_ s: CGSize, _ time: Double, _ g: GameState) {
        let k: CGFloat = 1.7, w = 121 * k + 24, h = 74 * k + 96, gap: CGFloat = 16, x0 = max((s.width - 3 * w - 2 * gap) / 2, g.showPanels ? 372 : 0), y: CGFloat = 96
        let one: [SIMD2<Double>] = [.init(46, 37), .init(76, 37)]
        let all: [(String, String, [SIMD2<Double>], [SIMD2<Double>], Lesson.Move)] = [("1. Throw", "When the bar turns gold", Lesson.hands(board: false).from, Lesson.hands(board: false).to, .flick), ("2. Balance", "Fingers down, small slides", one, [.init(58, 37), .init(88, 37)], .hold), ("3. Land", "One finger forward", one, [.init(46, 55), .init(76, 37)], .hold)]
        for (i, t) in all.enumerated() {
            let r = CGRect(x: x0 + CGFloat(i) * (w + gap), y: y, width: w, height: h), p = CGRect(x: r.minX + 12, y: r.maxY - 12 - 74 * k, width: 121 * k, height: 74 * k)
            panel(r, 16, 0.78); NSColor(white: 1, alpha: 0.08).setFill(); NSBezierPath(roundedRect: p, xRadius: 9, yRadius: 9).fill(); guide(p, k, feet(t.2), feet(t.3), t.4, time)
            text(t.0, CGPoint(x: r.midX, y: r.minY + 42), 22, .black, HUD.green, align: 0.5); text(t.1, CGPoint(x: r.midX, y: r.minY + 18), 15, .semibold, align: 0.5)
        }
        text("Press Space to go", CGPoint(x: s.width / 2, y: 46), 26, .black, align: 0.5)
    }
    private func bar(_ r: CGRect, _ k: CGFloat, _ c: NSColor) {
        NSColor(white: 0, alpha: 0.45).setFill(); NSBezierPath(roundedRect: r, xRadius: r.height / 2, yRadius: r.height / 2).fill()
        c.setFill(); NSBezierPath(roundedRect: CGRect(x: r.minX, y: r.minY, width: max(r.height, r.width * min(max(k, 0), 1)), height: r.height), xRadius: r.height / 2, yRadius: r.height / 2).fill()
    }

    // MARK: ski jumping
    private func jumpHUD(_ s: CGSize, _ top: CGPoint, _ j: JumpRun, _ site: JumpSite, _ w: World, _ g: GameState) {
        let x = s.width / 2
        switch j.phase {
        case .gate:
            text(site.name, CGPoint(x: x, y: top.y - 40), 46, .black, align: 0.5); text(site.country, CGPoint(x: x, y: top.y - 66), 18, .semibold, HUD.grey, align: 0.5)
            text("K point \(Int(site.hill.k)) m     Hill size \(Int(site.hill.size)) m" + (g.profile.jumps[site.name].map { String(format: "     Your best %.1f m", $0[0]) } ?? ""), CGPoint(x: x, y: top.y - 96), 16, .semibold, align: 0.5)
            steps3(s, Double(w.time), g)
        case .running:
            // The bar fills towards the lip: let go inside the green.
            let r = CGRect(x: x - 260, y: s.height * 0.24, width: 520, height: 20), span = 1.3, zone = 0.34, k = CGFloat(1 - j.toLip / span), soon = j.toLip < zone, gold = JumpRun.golden.contains(j.toLip)
            guard j.toLip < span else { title(CGPoint(x: x, y: top.y + 20), "Get ready", "Rest both fingers low on the trackpad. Pulling back a little makes you faster")
                move(s, "Next: throw both fingers forward", Lesson.hands(board: false).from, Lesson.hands(board: false).to, .flick, Double(w.time)); return }
            bar(r, k * 0.94, gold ? HUD.gold : soon ? HUD.green : .white)
            HUD.green.setStroke(); let z = NSBezierPath(roundedRect: CGRect(x: r.minX + r.width * 0.94 * CGFloat(1 - zone / span), y: r.minY - 5, width: r.width * 0.94 * CGFloat(zone / span) + 4, height: 30), xRadius: 6, yRadius: 6); z.lineWidth = 3; z.stroke()
            func along(_ t: Double) -> CGFloat { r.minX + r.width * 0.94 * CGFloat(1 - t / span) }
            let spot = CGRect(x: along(JumpRun.golden.upperBound), y: r.minY - 9, width: along(JumpRun.golden.lowerBound) - along(JumpRun.golden.upperBound), height: 38), sp = NSBezierPath(roundedRect: spot, xRadius: 6, yRadius: 6)
            HUD.gold.withAlphaComponent(gold ? 1 : 0.65).setFill(); sp.fill(); HUD.gold.setStroke(); sp.lineWidth = 3; sp.stroke()
            text(gold ? "Now! Golden spot!" : soon ? "Throw forward" : "Aim for the gold", CGPoint(x: x, y: r.maxY + 18), soon ? 34 : 20, .black, gold ? HUD.gold : soon ? HUD.green : .white, align: 0.5)
        case .flying:
            text(String(format: "%.0f m", j.metres), CGPoint(x: x, y: top.y - 58), 64, .heavy, j.metres >= site.hill.k ? HUD.green : .white, align: 0.5)
            if w.motion.airTime < 1.5, let t = j.takeoff { let q = t.quality; text(q > 1 ? "Golden take-off!" : q < 0.5 ? "No throw" : t.early < 0.05 ? "Good, a little late" : "Good, a little early", CGPoint(x: x, y: top.y - 92), 22, .bold, q > 1 ? HUD.gold : HUD.green, align: 0.5) }
            bubble(CGPoint(x: x, y: s.height * 0.22), j.lean, j.lost)
            if !j.lost && !(w.motion.clearance < 9 && w.motion.climb < 0 && w.motion.airTime > 1) {
                let l = j.lean, off = !w.tracker.control.down[0] || !w.tracker.control.down[1], side = abs(l.x) > abs(l.y), far = max(abs(l.x), abs(l.y)) > 0.22
                text(off ? "Put both fingers back down" : !far ? "Good. Hold still" : side ? (l.x > 0 ? "Slide left" : "Slide right") : l.y > 0 ? "Slide back" : "Slide forward", CGPoint(x: x, y: s.height * 0.22 + 98), 24, .black, off || far ? HUD.gold : HUD.green, align: 0.5)
            }
            if w.motion.clearance < 9 && w.motion.climb < 0 && w.motion.airTime > 1 && !j.lost { text(j.telemark ? gear("Telemark!", "Stomped!") : "Landing: push one finger forward", CGPoint(x: x, y: s.height * 0.22 + 98), 24, .black, j.telemark ? HUD.green : HUD.gold, align: 0.5) }
        case .landed: if let r = j.result { text(String(format: "%.1f m", r.metres), CGPoint(x: x, y: top.y - 58), 64, .heavy, r.fell ? HUD.loss : r.metres >= site.hill.k ? HUD.green : .white, align: 0.5); text(r.fell ? "Fell" : r.telemark ? gear("Telemark landing", "Stomped it") : "Landed", CGPoint(x: x, y: top.y - 92), 22, .bold, align: 0.5) }
        case .done: if let r = j.result { jumpCard(top, r, site, g, w) }
        }
    }
    /// Balance in the air. The dot is the jumper, and your fingers push it.
    private func bubble(_ p: CGPoint, _ lean: SIMD2<Double>, _ lost: Bool) {
        let R: CGFloat = 78, k = CGFloat(simd_length(lean)), c = lost || k > 0.72 ? HUD.loss : k > 0.42 ? HUD.gold : HUD.green
        func ring(_ r: CGFloat, _ w: CGFloat, _ col: NSColor, fill: NSColor? = nil) { let b = NSBezierPath(ovalIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)); if let f = fill { f.setFill(); b.fill() }; b.lineWidth = w; col.setStroke(); b.stroke() }
        ring(R, 5, k > 0.72 ? HUD.loss : NSColor(white: 1, alpha: 0.75), fill: NSColor(srgbRed: 0.03, green: 0.05, blue: 0.09, alpha: 0.50)); ring(R * 0.42, 3, HUD.green)
        let q = CGPoint(x: p.x + CGFloat(lean.x) * R, y: p.y + CGFloat(lean.y) * R), d = NSBezierPath(ovalIn: CGRect(x: q.x - 13, y: q.y - 13, width: 26, height: 26)); c.setFill(); d.fill(); NSColor.white.setStroke(); d.lineWidth = 3; d.stroke()
        if lost { text("Lost it", CGPoint(x: p.x, y: p.y + R + 14), 22, .black, HUD.loss, align: 0.5) }
    }
    private func jumpCard(_ p: CGPoint, _ q: JumpRun.Result, _ site: JumpSite, _ g: GameState, _ w: World) {
        let r = CGRect(x: p.x - 250, y: p.y - 396, width: 500, height: 366), x = p.x; panel(r, 18, 0.82)
        text(site.name, CGPoint(x: x, y: r.maxY - 44), 20, .bold, align: 0.5); text(String(format: "%.1f m", q.metres), CGPoint(x: x, y: r.maxY - 112), 56, .heavy, q.fell ? HUD.loss : .white, align: 0.5)
        let d = q.metres - site.hill.k, note = q.fell ? "You fell, so it does not count as a best" : d >= 0 ? String(format: "%.1f m past the K point", d) : String(format: "%.1f m short of the K point", -d)
        text(note, CGPoint(x: x, y: r.maxY - 140), 16, .bold, q.fell ? HUD.loss : d >= 0 ? HUD.green : HUD.gold, align: 0.5)
        // The highest and lowest judge do not count.
        let hi = q.judges.firstIndex(of: q.judges.max()!)!, lo = q.judges.lastIndex(of: q.judges.min()!)!
        for (i, v) in q.judges.enumerated() {
            let b = CGRect(x: x - 210 + CGFloat(i) * 86, y: r.maxY - 200, width: 76, height: 44), out = i == hi || i == lo; panel(b, 9, 0.8); text(String(format: "%.1f", v), CGPoint(x: b.midX, y: b.midY - 12), 20, .bold, out ? NSColor(white: 1, alpha: 0.40) : .white, align: 0.5)
        }
        let old = g.lastJump?[1], best = q.fell ? "" : old.map { q.points > $0 ? String(format: "     New best, up %.1f", q.points - $0) : String(format: "     Best %.1f", $0) } ?? "     First jump here"
        text(String(format: "%.1f points", q.points) + best, CGPoint(x: x, y: r.maxY - 236), 18, .bold, q.points > old ?? -1 && !q.fell ? HUD.green : .white, align: 0.5)
        let t = w.jumper?.takeoff, tip = q.fell ? "Tip: follow the words above the dot, with small finger moves" : t == nil || t!.early < -1 ? "Tip: throw both fingers forward when the bar reaches the gold" : t!.quality <= 1 ? (t!.early < 0.05 ? "Tip: throw a little sooner" : "Tip: wait a little longer before you throw") : !q.telemark ? "Tip: push one finger forward just before you land for more style points" : "Tip: pull back on the ramp to go faster, and hold the dot still"
        text(tip, CGPoint(x: x, y: r.minY - 26), 16, .bold, HUD.gold, align: 0.5)
        choices(r, [("Space", "Jump again"), ("N", "Next hill"), ("Esc", "Menu")])
    }
    private func choices(_ r: CGRect, _ l: [(String, String)]) {
        for (k, (key, what)) in l.enumerated() { let y = r.minY + 86 - CGFloat(k) * 30; text(key, CGPoint(x: r.midX - 40, y: y), 16, .bold, HUD.green, align: 1); text(what, CGPoint(x: r.midX - 22, y: y), 16, .semibold) }
    }

    // MARK: speed flying
    private func wingHUD(_ s: CGSize, _ top: CGPoint, _ f: WingRun, _ site: WingSite, _ w: World, _ g: GameState) {
        let x = s.width / 2
        if w.finished {
            let r = CGRect(x: x - 230, y: top.y - 356, width: 460, height: 326); panel(r, 18, 0.82); let old = g.lastWing
            text(site.name, CGPoint(x: x, y: r.maxY - 44), 20, .bold, align: 0.5); text(f.score.formatted(), CGPoint(x: x, y: r.maxY - 112), 56, .heavy, align: 0.5)
            text("\(f.hits) of \(f.marks.count) rings     \(HUD.clock(w.trailTime))" + String(format: "     %.0f s skimming", f.skimmed), CGPoint(x: x, y: r.maxY - 142), 16, .semibold, align: 0.5)
            let d = f.score - site.target; text(d > 0 ? "You beat the target by \(d.formatted())" : "\((-d).formatted()) short of the target of \(site.target.formatted())", CGPoint(x: x, y: r.maxY - 170), 16, .bold, d > 0 ? HUD.green : HUD.gold, align: 0.5)
            text(old.map { f.score > $0 ? "New best, up \((f.score - $0).formatted())" : "Best \($0.formatted())" } ?? "First flight here", CGPoint(x: x, y: r.maxY - 196), 16, .bold, f.score > old ?? -1 ? HUD.green : .white, align: 0.5)
            choices(r, [("Space", "Fly again"), ("N", "Next course"), ("Esc", "Menu")]); return
        }
        text(f.score.formatted(), CGPoint(x: x, y: top.y - 14), 34, .heavy, f.score > site.target ? HUD.green : .white, align: 0.5)
        let r = CGRect(x: x - 130, y: top.y - 24, width: 260, height: 5); bar(r, CGFloat(w.along / Snow.shape.length), .white)
        text("Beat \(site.target.formatted())", CGPoint(x: r.minX - 16, y: r.minY - 4), 15, .bold, HUD.gold, align: 1)
        text("Rings \(f.hits)/\(f.marks.count)", CGPoint(x: x, y: r.minY - 26), 15, .bold, align: 0.5)
        text(f.grounded ? "On the snow" : String(format: "%.0f m up", w.motion.clearance), CGPoint(x: s.width - 24, y: 108), 20, .bold, align: 1)
        text(f.stunt != nil ? "Trick time" : f.wait > 0 ? "Jump in \(String(format: "%.0f", f.wait.rounded(.up)))" : "Jump ready", CGPoint(x: s.width - 24, y: 134), 16, .bold, f.stunt != nil ? HUD.gold : f.wait > 0 ? dim : HUD.green, align: 1)
        catchRing(s, w, Double(w.time))
        // One thing at a time: up, turn, jump, then what to do in the jump. Long the first time, short after that.
        let clock = Double(w.time - w.restartedAt), new = g.profile.wings.isEmpty, each = new ? 5.0 : 2.6, a: [SIMD2<Double>] = [.init(46, 48), .init(76, 48)], mid: [SIMD2<Double>] = [.init(40, 37), .init(70, 37)]
        if f.stunt != nil && !f.fallen {
            if w.tricks.cue != nil { title(CGPoint(x: x, y: top.y - 34), "Let go, then catch it", "Put both fingers down when the ring turns green") }
            else { title(CGPoint(x: x, y: top.y - 34), "Swipe for a trick", "Back: backflip.  Forward: front flip.  Sideways: 360.  Or rest your fingers to steer again") }
        } else if let n = w.ringNews, w.time - n.time < 1.2 { title(CGPoint(x: x, y: top.y - 34), n.text, "+\(n.points)") }
        else if clock < each { move(s, "Pull both fingers back to climb", a, [.init(46, 28), .init(76, 28)], .hold, clock) }
        else if clock < each * 2 { move(s, "Slide both fingers sideways to turn", mid, [.init(58, 37), .init(88, 37)], .hold, clock) }
        else if clock < each * 3 { move(s, "Throw both fingers forward and off\nto jump, even in the air", Lesson.hands(board: false).from, Lesson.hands(board: false).to, .flick, clock) }
        else if new && clock < each * 4 { move(s, "Push both fingers forward to dive", [.init(46, 28), .init(76, 28)], a, .hold, clock) }
        if f.skim > 0.4 { text(String(format: "Skimming  x%.1f", 1 + min(f.skim, 4) / 2), CGPoint(x: x, y: s.height * 0.16), 24, .black, HUD.gold, align: 0.5) }
    }

    // MARK: menu
    func sportPage(_ a: CGRect, _ g: GameState, _ page: Page) {
        let jump = page == .jumping, n = jump ? JumpSite.all.count : WingSite.all.count, gap: CGFloat = 14, cw = min((a.width - gap * 3) / 4, 280)
        // Two or three rows, and a little of the next one so you can tell that there is more.
        let view = CGRect(x: a.minX, y: a.minY, width: a.width, height: a.height - 76), ch = min(view.height / (view.height > 560 ? 3.25 : 2.25) - gap, 210)
        heading(a, a.maxY - 28, jump ? "Ski jumping" : "Speed flying")
        text(jump ? "Race down the ramp, take off at the lip, and hold your balance to the ground. The last three are ski flying hills." : gear("Skis", "A snowboard") + " and a small parachute. Fly through the rings, skim the snow, and throw your fingers off to jump and do tricks.", CGPoint(x: a.minX, y: a.maxY - 54), 14, .semibold, .white)
        NSGraphicsContext.saveGraphicsState(); defer { NSGraphicsContext.restoreGraphicsState() }
        scrolls(view, rows: (n + 3) / 4, ch, gap) { id in id.hasPrefix("sport") ? Int(id.dropFirst(5)).map { $0 / 4 } : nil }
        for i in 0..<n {
            let r = CGRect(x: a.minX + CGFloat(i % 4) * (cw + gap), y: view.maxY + scroll - CGFloat(i / 4) * (ch + gap) - ch, width: cw, height: ch); if !r.intersects(view) { continue }
            let t = jump ? JumpSite.all[i].terrain : WingSite.all[i].terrain
            option(r, "sport\(i)", jump ? .jump(i) : .wing(i), page.color, selected: false, radius: 12); hits[hits.count - 1].rect = r.intersection(view); art(CGRect(x: r.minX + 9, y: r.minY + 50, width: r.width - 18, height: r.height - 59), t, jump ? JumpSite.all[i].hill : nil, i)
            let name = jump ? JumpSite.all[i].name : WingSite.all[i].name, country = jump ? JumpSite.all[i].country : WingSite.all[i].country
            text(name, CGPoint(x: r.minX + 12, y: r.minY + 26), 17, .bold); text(country, CGPoint(x: r.minX + 12, y: r.minY + 9), 12, .medium, HUD.grey)
            if jump {
                let h = JumpSite.all[i].hill, b = g.profile.jumps[name]; text(b.map { String(format: "Best %.1f m", $0[0]) } ?? "", CGPoint(x: r.maxX - 12, y: r.minY + 28), 12, .semibold, align: 1)
                text((b?[0] ?? 0) >= h.k ? "✓ Beaten" : "Beat \(Int(h.k)) m", CGPoint(x: r.maxX - 12, y: r.minY + 9), 12, .bold, (b?[0] ?? 0) >= h.k ? HUD.green : HUD.gold, align: 1)
            } else {
                let q = WingSite.all[i], b = g.profile.wings[name]; text(b.map { "Best \($0.formatted())" } ?? "\(q.length.formatted()) m", CGPoint(x: r.maxX - 12, y: r.minY + 28), 12, .semibold, align: 1)
                text(b ?? 0 > q.target ? "✓ Beaten" : "Beat \(q.target.formatted())", CGPoint(x: r.maxX - 12, y: r.minY + 9), 12, .bold, b ?? 0 > q.target ? HUD.green : HUD.gold, align: 1)
            }
        }
    }
    private func art(_ p: CGRect, _ t: Terrain, _ hill: JumpHill?, _ n: Int) {
        let m = Mood.all[t.mood], e = m.exposure * 1.5; NSGraphicsContext.saveGraphicsState(); NSBezierPath(roundedRect: p, xRadius: 6, yRadius: 6).addClip()
        NSGradient(starting: display(m.horizon * e), ending: display(m.zenith * e))!.draw(in: p, angle: 90)
        func shape(_ tone: Float, _ f: (Double) -> Double) {
            let b = NSBezierPath(); b.move(to: p.origin); for i in 0...90 { let x = Double(i) / 90; b.line(to: CGPoint(x: p.minX + CGFloat(x) * p.width, y: p.minY + CGFloat(f(x)) * p.height)) }
            b.line(to: CGPoint(x: p.maxX, y: p.minY)); b.close(); display((m.horizon * 0.5 + m.sunCol * 0.16) * e * tone).setFill(); b.fill()
        }
        let seed = Double(t.peak.y), tall = Double(t.peak.x); shape(0.42) { let q = $0 * 7 + seed; return min(0.14 + tall * (0.18 + 0.24 * (1 - abs(sin(q))) + 0.12 * (1 - abs(sin(q * 2.3 + 1)))), 0.95) }
        if let h = hill {
            let end = h.sizeAt + h.k * 0.75, fall = h.drop(end); shape(0.95) { 0.08 + 0.80 * (1 - h.drop($0 * end) / fall) }
            let c = NSBezierPath(); func at(_ s: Double, _ up: Double) -> CGPoint { CGPoint(x: p.minX + CGFloat(s / end) * p.width, y: p.minY + CGFloat(0.08 + 0.80 * (1 - (h.drop(s) - up) / fall)) * p.height) }
            c.move(to: at(h.lip - 0.1, 0)); for i in 1...20 { let k = Double(i) / 20; c.line(to: at(h.lip + 1 + (h.kAt - h.lip - 1) * k, 3 * (1 - k) + h.k * 0.16 * k * (1 - k))) }
            c.lineWidth = 2.5; c.setLineDash([5, 4], count: 2, phase: 0); NSColor(srgbRed: 1, green: 0.42, blue: 0.05, alpha: 1).setStroke(); c.stroke()
        } else {
            shape(0.95) { let k = ($0 * 3.2 + Double(n) * 0.3).truncatingRemainder(dividingBy: 1); return 0.10 + (1 - $0) * 0.52 + 0.006 * Double(8 + n * 2) * (k - ease((k - 0.7) / 0.2)) }
            let c = CGPoint(x: p.minX + p.width * 0.60, y: p.minY + p.height * 0.66), w = p.height * 0.30, b = NSBezierPath(); b.move(to: CGPoint(x: c.x - w, y: c.y)); b.curve(to: CGPoint(x: c.x + w, y: c.y), controlPoint1: CGPoint(x: c.x - w * 0.6, y: c.y + w * 0.75), controlPoint2: CGPoint(x: c.x + w * 0.6, y: c.y + w * 0.75))
            b.curve(to: CGPoint(x: c.x - w, y: c.y), controlPoint1: CGPoint(x: c.x + w * 0.5, y: c.y + w * 0.40), controlPoint2: CGPoint(x: c.x - w * 0.5, y: c.y + w * 0.40)); Page.flying.color.setFill(); b.fill(); NSColor.white.setStroke(); b.lineWidth = 1; b.stroke()
            let l = NSBezierPath(); for k in [-0.95, -0.45, 0.45, 0.95] as [CGFloat] { l.move(to: CGPoint(x: c.x + w * k, y: c.y + (abs(k) < 0.9 ? w * 0.32 : 0))); l.line(to: CGPoint(x: c.x, y: c.y - w * 0.85)) }; l.lineWidth = 0.8; NSColor(white: 1, alpha: 0.9).setStroke(); l.stroke()
        }
        NSGraphicsContext.restoreGraphicsState()
    }
}
