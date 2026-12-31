import AppKit
import simd
import SkiInput

enum Page: Int, CaseIterable {
    // Learn, play, your own things, then the rest.
    case school, training, ski, trails, jumping, flying, skis, coins, flags, stats, settings, quit, online
    var title: String { ["Ski School", "Training", "Free Ski", "Trails", "Ski Jumping", "Speed Flying", "Skis", "Coin Shop", "Flags", "Stats", "Settings", "Quit", "Multiplayer"][rawValue] }
    /// The coin shop is off until the code is typed in on this Mac. Everyone else earns coins by playing.
    static var coinShop = UserDefaults.standard.bool(forKey: "coinShop")
    static var shown: [Page] { [.school, .training, .ski, .trails, .online, .jumping, .flying, .skis, .coins, .flags, .stats, .settings, .quit].filter { $0 != .coins || coinShop } }
    static var open: [Page] { [.school, .trails, .online, .jumping, .flying, .skis, .coins, .flags, .stats, .settings].filter { $0 != .coins || coinShop } }     // the others start a run straight away
    var color: NSColor {
        let c: [(CGFloat, CGFloat, CGFloat)] = [(0.13, 0.40, 0.92), (0.95, 0.66, 0.04), (0.93, 0.33, 0.10), (0.05, 0.55, 0.38), (0.16, 0.58, 0.80), (0.98, 0.45, 0.02), (0.56, 0.12, 0.72), (0.80, 0.12, 0.42), (0.80, 0.54, 0.02), (0.84, 0.12, 0.14), (0.45, 0.24, 0.85), (0.10, 0.45, 0.55), (0.92, 0.22, 0.36)]
        return NSColor(srgbRed: c[rawValue].0, green: c[rawValue].1, blue: c[rawValue].2, alpha: 1)
    }
}
enum MenuHit { case online(OnlineHit), resetSchool, lock, codeEnter, codeCancel, resume, again, pauseSettings(Bool), leave, enter, home, page(Page), lesson(Int), test, jump(Int), wing(Int), trail(Int), grade(Grade), skin(Int), pack(Int), shelf(Int), make(Bool), gear(Int), save, mine(Int, Int), flag(Int), setting(Int, Int) }

func display(_ c: F3) -> NSColor {
    func g(_ v: Float) -> CGFloat { CGFloat(pow(min(max(v, 0), 1), 1 / 2.2)) }
    return NSColor(srgbRed: g(c.x), green: g(c.y), blue: g(c.z), alpha: 1)
}

/// The start screen. Every option fills with colour that bleeds down from its top edge when pointed at.
extension HUD {
    func menu(_ s: CGSize, _ w: World, _ g: GameState) {
        let W = s.width, H = s.height, night = NSColor(srgbRed: 0.015, green: 0.03, blue: 0.07, alpha: 1)
        NSGradient(colors: [night.withAlphaComponent(0.86), night.withAlphaComponent(0.50), night.withAlphaComponent(g.page == nil ? 0 : 0.30)], atLocations: [0, 0.32, 0.62], colorSpace: .sRGB)!
            .draw(in: CGRect(origin: .zero, size: s), angle: 0)
        NSAttributedString(string: "Alpine Glide", attributes: [.font: NSFont.systemFont(ofSize: 58, weight: .black, width: .expanded), .foregroundColor: NSColor.white, .kern: -1.5])
            .draw(at: CGPoint(x: 60, y: H - 116))

        warm()
        if g.page != .jumping && g.page != .flying && (g.page != .skis || g.editing) && !(g.page == .online && g.online.choosing) { scrollEnd = 0 }
        gearButton(CGRect(x: 612, y: H - 98, width: 330, height: 54), g)
        let oh: CGFloat = min(58, (H - 240) / CGFloat(Page.shown.count) - 8)
        let x = CGRect(x: W - 48 - 112, y: H - 92, width: 112, height: 42)
        option(x, "home", .home, NSColor(srgbRed: 0.86, green: 0.12, blue: 0.20, alpha: 1), selected: false, radius: 21)
        let cross = NSBezierPath(); for k in [CGFloat(-1), 1] { cross.move(to: CGPoint(x: x.minX + 19, y: x.midY - 6 * k)); cross.line(to: CGPoint(x: x.minX + 31, y: x.midY + 6 * k)) }
        cross.lineWidth = 3; cross.lineCapStyle = .round; NSColor.white.setStroke(); cross.stroke()
        text("Close", CGPoint(x: x.minX + 43, y: x.midY - 11), 17, .bold)
        // Your coins. Clicking them opens the coin shop, if there is one.
        let full = coinWidth(g.profile.coins, 24), size = 24 * min(1, (x.minX - 12 - 954 - 28) / full), purse = CGRect(x: x.minX - 12 - full * size / 24 - 28, y: x.minY, width: full * size / 24 + 28, height: x.height)
        if Page.coinShop { option(purse, "purse", .page(.coins), Page.coins.color, selected: false, radius: 21) }
        coins(g.profile.coins, CGPoint(x: purse.maxX - 14, y: purse.midY - size * 0.62), size, align: 1)
        if let q = paid {        // the coins just added float down from the total
            let t = CACurrentMediaTime() - q.at
            if t < 1.6 { text("+\(q.coins.formatted())", CGPoint(x: purse.maxX - 14, y: purse.minY - 26 - 10 * CGFloat(1 - exp(-t * 6))), 20, .heavy, HUD.gold.withAlphaComponent(CGFloat(min(1, (1.6 - t) / 0.5))), align: 1) } else { paid = nil }
        }
        for (n, p) in Page.shown.enumerated() {
            let r = CGRect(x: 60, y: H - 158 - CGFloat(n + 1) * (oh + 8), width: 268, height: oh), id = "page\(p.rawValue)", open = g.page == p
            option(r, id, .page(p), p.color, selected: open)
            let t = NSAttributedString(string: name(p), attributes: [.font: NSFont.systemFont(ofSize: 22, weight: .bold), .foregroundColor: NSColor.white])
            t.draw(at: CGPoint(x: r.minX + 22 + 8 * (heat[id] ?? 0), y: r.midY - t.size().height / 2))
            let side = p == .trails ? "\(Mountain.all.count) runs" : p == .training ? g.profile.bestTraining > 0 ? "Best \(g.profile.bestTraining.formatted()) m" : "How far?" : p == .jumping ? "\(JumpSite.all.count) hills" : p == .flying ? "\(WingSite.all.count) courses" : p == .school ? "\(g.profile.lessons.filter { g.profile.learned.contains($0.key) }.count)/\(g.profile.lessons.count)" : ""
            if !side.isEmpty { text(side, CGPoint(x: r.maxX - 16, y: r.midY - 7), 12, .semibold, NSColor(white: 1, alpha: 0.85), align: 1) }
        }
        text("Point or use the arrow keys, then click or press Space.  Esc closes a page.\(scrollEnd > 0 ? "  Scroll with two fingers." : "")", CGPoint(x: 60, y: 26), 12, .medium, dim)
        lockButton(s); defer { codeBox(s, g) }
        guard let page = g.page else { return }
        let a = CGRect(x: 376, y: 64, width: W - 376 - 48, height: H - 64 - 150)
        switch page {
        case .ski, .training, .quit: break
        case .online: onlinePage(a, g)
        case .school: schoolPage(a, g, w)
        case .trails: trailsPage(a, g)
        case .jumping, .flying: sportPage(a, g, page)
        case .skis:
            if g.editing { makerPage(a, g) } else { shopPage(a, g) }
        case .coins: coinPage(a, g)
        case .flags:
            grid(a, count: Flag.all.count, cols: 6, h: min((a.height - 44) / 4 - 12, 124), title: "Choose the trail flags", color: page.color, id: "flag", picked: g.profile.flag, hit: { .flag($0) }) { r, i in
                let f = Flag.all[i], k = min((r.width - 20) / 133, (r.height - 40) / 74)
                for (n, c) in [f.a, f.b].enumerated() { self.flagArt(CGPoint(x: r.midX + (CGFloat(n) * 76 - 66) * k, y: r.maxY - 8 - 74 * k), c, f.style, k) }
                self.text(f.name, CGPoint(x: r.midX, y: r.minY + 9), 14, .semibold, align: 0.5)
            }
        case .stats: statsPage(a, g.profile)
        case .settings: settingsPage(a, g)
        }
    }

    // MARK: title
    /// The very first screen. The "l" of Alpine is the snowboard and the "li" of Glide is the pair of skis you own. They stand straight, then drop outwards and bounce.
    func title(_ s: CGSize, _ g: GameState) {
        let W = s.width, H = s.height, deep = NSColor(srgbRed: 0.10, green: 0.03, blue: 0.26, alpha: 1), teal = NSColor(srgbRed: 0.00, green: 0.32, blue: 0.40, alpha: 1)
        NSGradient(colors: [teal.withAlphaComponent(0.72), deep.withAlphaComponent(0.66), deep.withAlphaComponent(0.42)], atLocations: [0, 0.55, 1], colorSpace: .sRGB)!.draw(in: CGRect(origin: .zero, size: s), angle: 90)
        warm()
        let size = min(W * 0.127, H * 0.25), sh = NSShadow(); sh.shadowColor = NSColor(srgbRed: 0.03, green: 0.01, blue: 0.10, alpha: 0.65); sh.shadowBlurRadius = 22
        let font = NSFont.systemFont(ofSize: size, weight: .black, width: .expanded)
        func word(_ t: String) -> NSAttributedString { NSAttributedString(string: t, attributes: [.font: font, .foregroundColor: NSColor.white, .kern: -size * 0.02, .shadow: sh]) }
        let first = word("A"), a = word("pine G"), b = word("de"), gap = size * 0.80, slot = size * 0.31, x0 = (W - first.size().width - slot - a.size().width - gap - b.size().width) / 2, x = x0 + first.size().width + slot, y = H * 0.50, base = y - font.descender
        first.draw(at: CGPoint(x: x0, y: y)); a.draw(at: CGPoint(x: x, y: y)); b.draw(at: CGPoint(x: x + a.size().width + gap, y: y))
        if titleAt == 0 { titleAt = CACurrentMediaTime() }      // the clock starts with the first picture on screen
        let time = forceTitle ?? CACurrentMediaTime() - titleAt, lean = CGFloat(Self.fall(time - Self.fallAt)), hit = time - Self.throwAt - Self.flight, tall = size * 0.92, wide = size * 0.19, mid = x + a.size().width + gap * 0.47
        do {        // the board stands up as the "l", and rocks when the skis drop
            let k = time - Self.fallAt - 0.4, rock = k > 0 ? CGFloat(3 * exp(-2.6 * k) * sin(11 * k)) : 0
            NSGraphicsContext.saveGraphicsState()
            let m = NSAffineTransform(); m.translateX(by: x - slot * 0.54, yBy: base - size * 0.02); m.rotate(byDegrees: rock); m.concat(); sh.set()
            boardPicture(g.profile.design(g.profile.skin)).draw(in: CGRect(x: -wide * 0.52, y: 0, width: wide * 1.04, height: tall))
            NSGraphicsContext.restoreGraphicsState()
        }
        for side in [0, 1] {
            let k: CGFloat = side == 0 ? -1 : 1, knock = side == 0 ? hit : hit - Self.hop       // each ski shivers when the snowball lands on it
            let lean = lean + (knock > 0 ? CGFloat(3.5 * exp(-5 * knock) * sin(20 * knock)) * k : 0)
            NSGraphicsContext.saveGraphicsState()
            let m = NSAffineTransform(); m.translateX(by: mid + k * size * 0.125, yBy: base - size * 0.02); m.rotate(byDegrees: -k * lean); m.concat(); sh.set()
            skiPicture(g.profile.design(g.profile.skin), side).draw(in: CGRect(x: -wide / 2, y: 0, width: wide, height: tall))
            NSGraphicsContext.restoreGraphicsState()
        }
        func tip(_ k: CGFloat) -> CGPoint { let a = lean * .pi / 180; return CGPoint(x: mid + k * size * 0.125 + k * sin(a) * tall, y: base - size * 0.02 + cos(a) * tall) }
        snowball(time - Self.throwAt, from: CGPoint(x: -size, y: H * 0.42), left: tip(-1), right: tip(1), size * 0.115)
        let r = CGRect(x: W / 2 - 150, y: y - 158, width: 300, height: 64)
        option(r, "enter", .enter, NSColor(srgbRed: 0.93, green: 0.16, blue: 0.48, alpha: 1), selected: false, radius: 14)
        text("Continue", CGPoint(x: r.midX, y: r.midY - 16), 27, .bold, align: 0.5)
    }
    static let fallAt = 0.15, throwAt = 0.6, flight = 0.75, hop = 0.50
    /// Thrown in from the left, it bounces off the left ski and stops on the right one, as the dot of the "i".
    private func snowball(_ t: Double, from: CGPoint, left: CGPoint, right: CGPoint, _ r: CGFloat) {
        guard t > 0 else { return }
        let a = CGPoint(x: left.x, y: left.y + r * 0.8), b = CGPoint(x: right.x, y: right.y + r * 0.8)
        func arc(_ p: CGPoint, _ q: CGPoint, _ k: CGFloat, _ up: CGFloat) -> CGPoint { CGPoint(x: p.x + (q.x - p.x) * k, y: p.y + (q.y - p.y) * k + 4 * up * k * (1 - k)) }
        func at(_ t: Double) -> CGPoint {
            if t < Self.flight { return arc(from, a, CGFloat(t / Self.flight), r * 3.2) }
            let u = t - Self.flight; if u < Self.hop { return arc(a, b, CGFloat(u / Self.hop), r * 3.4) }
            let v = u - Self.hop; return CGPoint(x: b.x, y: b.y + (v < 0.22 ? r * 0.9 * 4 * CGFloat(v / 0.22 * (1 - v / 0.22)) : 0))
        }
        // Loose snow: a tail behind it, and a puff at each knock.
        func puff(_ p: CGPoint, _ s: CGFloat, _ alpha: CGFloat) { NSColor(white: 1, alpha: alpha).setFill(); NSBezierPath(ovalIn: CGRect(x: p.x - s, y: p.y - s, width: s * 2, height: s * 2)).fill() }
        func noise(_ i: Int) -> CGFloat { let q = sin(Double(i) * 12.9898) * 43758.5453; return CGFloat(q - q.rounded(.down)) }
        for i in 1...26 where t < Self.flight + Self.hop + 0.5 {
            let back = Double(i) * 0.014; guard t - back > 0, t - back < Self.flight + Self.hop else { continue }
            let p = at(t - back), k = 1 - CGFloat(i) / 27; puff(CGPoint(x: p.x + (noise(i) - 0.5) * r * 1.5, y: p.y + (noise(i + 50) - 0.5) * r * 1.5 - CGFloat(back) * r * 2), r * (0.08 + 0.16 * noise(i + 9)) * k, 0.75 * k)
        }
        for (n, (when, p)) in [(Self.flight, a), (Self.flight + Self.hop, b)].enumerated() {
            let u = CGFloat(t - when); guard u > 0, u < 0.7 else { continue }
            for i in 0..<18 { let g = noise(i + n * 40) * 2 * .pi, v = r * (3 + 7 * noise(i + 90 + n * 40)); puff(CGPoint(x: p.x + cos(g) * v * u, y: p.y - r * 0.6 + sin(g) * v * u - 9 * r * u * u), r * (0.06 + 0.13 * noise(i + 140)), 0.9 * (1 - u / 0.7)) }
        }
        let c = at(t), still = t > Self.flight + Self.hop + 0.22, turn = still ? 0.6 : CGFloat(t) * -9
        NSGraphicsContext.saveGraphicsState()
        let sh = NSShadow(); sh.shadowColor = NSColor(srgbRed: 0.03, green: 0.01, blue: 0.10, alpha: 0.6); sh.shadowBlurRadius = 10; sh.set()
        let ball = NSBezierPath(); for i in 0..<28 { let g = CGFloat(i) / 28 * 2 * .pi, q = r * (0.96 + 0.07 * noise(i + 300)), p = CGPoint(x: c.x + cos(g + turn) * q, y: c.y + sin(g + turn) * q); i == 0 ? ball.move(to: p) : ball.line(to: p) }
        ball.close(); ball.lineJoinStyle = .round; NSColor.white.setFill(); ball.fill(); NSGraphicsContext.restoreGraphicsState()
        NSGraphicsContext.saveGraphicsState(); ball.addClip()
        NSGradient(colors: [.white, NSColor(srgbRed: 0.93, green: 0.96, blue: 1, alpha: 1), NSColor(srgbRed: 0.58, green: 0.68, blue: 0.86, alpha: 1)], atLocations: [0, 0.5, 1], colorSpace: .sRGB)!
            .draw(fromCenter: CGPoint(x: c.x - r * 0.35, y: c.y + r * 0.4), radius: 0, toCenter: c, radius: r * 1.15, options: .drawsAfterEndingLocation)
        for i in 0..<9 { let g = noise(i + 400) * 2 * .pi + turn, d = r * 0.8 * noise(i + 420).squareRoot(), s = r * (0.06 + 0.10 * noise(i + 440)), p = CGPoint(x: c.x + cos(g) * d, y: c.y + sin(g) * d)
            NSColor(srgbRed: 0.50, green: 0.60, blue: 0.80, alpha: 0.30).setFill(); NSBezierPath(ovalIn: CGRect(x: p.x - s, y: p.y - s, width: s * 2, height: s * 1.6)).fill() }
        NSGraphicsContext.restoreGraphicsState()
    }
    /// Degrees each ski leans out, `t` seconds after it tips over: a fall, then smaller and smaller bounces.
    static func fall(_ t: Double) -> Double {
        let end = 11.0, drop = 0.40; if t <= 0 { return 0 }; if t < drop { return end * (t / drop) * (t / drop) }
        var u = t - drop
        for (time, up) in [(0.36, 5.0), (0.25, 2.3), (0.17, 1.0), (0.11, 0.4)] { if u < time { let q = u / time; return end - 4 * up * q * (1 - q) }; u -= time }
        return end
    }
    /// The skis as they look in the game, seen from above with the tip up. The patterns must match material 2 in Shaders.metal.
    func skiPicture(_ k: Skin, _ side: Int, small: Bool = false) -> NSImage {
        let key = Self.key(k, side, small); if let c = skiPictures[key] { return c }; let p = Self.paintSki(k, side, small: small); skiPictures[key] = p; return p
    }
    private static func key(_ k: Skin, _ side: Int, _ small: Bool) -> String { side == 2 ? "board \(k.left) \(k.right) \(k.pattern) \(small)" : "\(side == 0 ? k.left : k.right) \(k.pattern) \(small)" }
    /// How much of the skis or the board shows in the shop, from the tip.
    static func shown(_ board: Bool) -> CGFloat { board ? 0.66 : 0.52 }
    func shopPicture(_ k: Skin, _ side: Int) -> NSImage {
        let key = "shop " + Self.key(k, side, true); if let c = skiPictures[key] { return c }; let p = Self.paintShop(k, side); skiPictures[key] = p; return p
    }
    private static func paintShop(_ k: Skin, _ side: Int) -> NSImage { side == 2 ? paintBoard(k, small: true, part: shown(true)) : paintSki(k, side, small: true, part: shown(false)) }
    /// Paints the shop's pictures in the background, so that scrolling never waits for them.
    func paintAhead() {
        DispatchQueue.global(qos: .userInitiated).async {
            var done = Set<String>()
            for i in Skin.shelves[0].skins { for side in 0..<3 {
                let k = Skin.all[i], key = "shop " + Self.key(k, side, true); if !done.insert(key).inserted { continue }
                let p = Self.paintShop(k, side); DispatchQueue.main.async { self.skiPictures[key] = p }
            } }
        }
    }
    private static func paintSki(_ k: Skin, _ side: Int, small: Bool, part: CGFloat = 1) -> NSImage {
        let color = side == 0 ? k.left : k.right
        let dark = F3(0.012, 0.016, 0.026), w = small ? 90 : 150, h = small ? 432 : 720, rows = Int(CGFloat(h) * part); var px = [UInt8](repeating: 0, count: w * rows * 4)
        func step(_ a: Float, _ b: Float, _ v: Float) -> Float { let t = min(max((v - a) / (b - a), 0), 1); return t * t * (3 - 2 * t) }
        for j in 0..<rows { for i in 0..<w {
            let z = (Float(j) + 0.5) / Float(h) * 1.75 - 0.875, x = ((Float(i) + 0.5) / Float(w) - 0.5) * 0.136, t = 0.5 - z / 1.75, q = (t - 0.46) / 0.54
            var half = 0.037 + 0.026 * q * q
            if t > 0.93 { let e = (t - 0.93) / 0.07; half *= sqrt(max(1 - e * e, 0)) }; if t < 0.025 { half *= 0.75 + 10 * t }
            let cover = min(max((half - abs(x)) / 0.0010 + 0.5, 0), 1); if cover <= 0 { continue }
            let (g, tint) = Skin.paint(k.pattern, x, z, color)
            var c = mix(dark, tint, t: min(g, 1))
            if z < -0.60 { c = max(c, mix(tint, dark, t: step(-0.84, -0.60, z))) }
            if z > 0.50 && z < 0.74 { c = tint }
            if abs(z - 0.49) < 0.006 || abs(abs(x) - 0.034) < 0.0012 && abs(z) < 0.62 { c = F3(repeating: 0.85) }
            if abs(x) > half - 0.0045 { c = F3(0.62, 0.64, 0.68) }                      // steel edge
            // Binding: plate, toe piece, heel piece and brake arms, each with a lit upper edge.
            func block(_ zc: Float, _ hz: Float, _ hx: Float, _ tone: F3) { if abs(z - zc) < hz && abs(x) < hx { c = tone * (z - zc < -hz + 0.010 ? 2.6 : 1) + (abs(x) > hx - 0.003 ? 0.05 : 0) } }
            block(0.06, 0.25, 0.031, F3(repeating: 0.035)); block(-0.125, 0.050, 0.034, F3(repeating: 0.012)); block(-0.105, 0.026, 0.024, color); block(-0.070, 0.016, 0.031, F3(repeating: 0.5))
            block(0.235, 0.060, 0.032, F3(repeating: 0.012)); block(0.225, 0.032, 0.022, color); block(0.270, 0.014, 0.014, F3(repeating: 0.6))
            if abs(abs(x) - 0.043) < 0.0022 && z > 0.13 && z < 0.30 { c = F3(repeating: 0.45) }
            // Lacquer: a soft streak of light down one side, darker shoulders, and the bend of the tip.
            let e = x / max(half, 0.001), shine = exp(-pow((e + 0.42) / 0.16, 2)) * 0.16, bend = z < -0.68 ? 1 - 0.45 * exp(-pow((z + 0.735) / 0.035, 2)) + 0.25 * step(-0.80, -0.86, z) : 1
            c = c * (1.08 - 0.42 * e * e * e * e) * bend + shine
            let o = (j * w + i) * 4; for n in 0..<3 { px[o + n] = UInt8(min(pow(min(max(c[n], 0), 1), 1 / 2.2), 1) * 255 * cover) }; px[o + 3] = UInt8(255 * cover)
        } }
        let data = CGDataProvider(data: Data(px) as CFData)!
        let cg = CGImage(width: w, height: rows, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
        return NSImage(cgImage: cg, size: NSSize(width: w, height: rows))
    }
    /// The snowboard from above with its nose up. Must match material 22 in Shaders.metal.
    func boardPicture(_ k: Skin, small: Bool = false) -> NSImage {
        let key = Self.key(k, 2, small); if let c = skiPictures[key] { return c }; let p = Self.paintBoard(k, small: small); skiPictures[key] = p; return p
    }
    private static func paintBoard(_ k: Skin, small: Bool, part: CGFloat = 1) -> NSImage {
        let dark = F3(0.012, 0.016, 0.026), w = small ? 88 : 150, h = small ? 452 : 772, rows = Int(CGFloat(h) * part); var px = [UInt8](repeating: 0, count: w * rows * 4)
        func step(_ a: Float, _ b: Float, _ v: Float) -> Float { let t = min(max((v - a) / (b - a), 0), 1); return t * t * (3 - 2 * t) }
        let split = length(k.left - k.right) > 0.05
        for j in 0..<rows { for i in 0..<w {
            let z = (Float(j) + 0.5) / Float(h) * 1.57 - 0.785, x = ((Float(i) + 0.5) / Float(w) - 0.5) * 0.305, half = MeshBuilder.boardShape(z).w, e = abs(z)
            // At the round ends the outline runs across, so measure towards it both ways.
            let room = e > 0.60 ? min(half - abs(x), (0.78 - e) + 0.18 * (1 - sqrt(max(1 - x * x / 0.0219, 0))) * -1) : half - abs(x)
            let cover = min(max(room / 0.0021 + 0.5, 0), 1); if cover <= 0 || half <= 0 { continue }
            let (g, tint) = k.boardPaint(x, z); var c = mix(dark, tint, t: min(g, 1)); c = max(c, mix(dark, tint, t: step(0.58, 0.76, e)))
            if abs(abs(x) - 0.111) < 0.0018 && e < 0.52 || split && abs(z + x * 0.5) < 0.004 { c = F3(repeating: 0.85) }
            if room < 0.0055 { c = F3(0.62, 0.64, 0.68) }                      // steel edge
            // Two strap bindings with the feet turned out.
            for s: Float in [-1, 1] {
                let a = s * 0.26, dx = x + 0.004, dz = z - s * 0.27, u = dx * cos(a) - dz * sin(a), v = dx * sin(a) + dz * cos(a), tone = z + x * 0.5 < 0 ? k.left : k.left
                func block(_ uc: Float, _ hu: Float, _ hv: Float, _ t: F3) { if abs(u - uc) < hu && abs(v) < hv { c = t * (v < -hv + 0.007 ? 1.7 : 1) + (v < -hv + 0.007 ? 0.03 : 0) } }
                block(0.005, 0.118, 0.052, F3(repeating: 0.022)); block(0.090, 0.028, 0.042, tone * 0.8); block(-0.055, 0.040, 0.038, tone * 0.8)
                block(-0.102, 0.020, 0.058, F3(repeating: 0.012)); block(-0.106, 0.008, 0.046, tone)
                block(-0.004, 0.026, 0.062, F3(repeating: 0.03)); block(-0.004, 0.012, 0.055, tone); block(0.088, 0.017, 0.060, F3(repeating: 0.03)); block(0.088, 0.008, 0.052, tone)
            }
            let q = x / max(half, 0.001), shine = exp(-pow((q + 0.45) / 0.13, 2)) * 0.13, bend = e > 0.60 ? 1 - 0.35 * exp(-pow((e - 0.645) / 0.030, 2)) + 0.18 * step(0.69, 0.75, e) : 1
            c = c * (1.06 - 0.30 * q * q * q * q) * bend + shine
            let o = (j * w + i) * 4; for n in 0..<3 { px[o + n] = UInt8(min(pow(min(max(c[n], 0), 1), 1 / 2.2), 1) * 255 * cover) }; px[o + 3] = UInt8(255 * cover)
        } }
        let cg = CGImage(width: w, height: rows, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: CGDataProvider(data: Data(px) as CFData)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
        return NSImage(cgImage: cg, size: NSSize(width: w, height: rows))
    }
    /// Skis or snowboard, each shown lying down in the skin you wear.
    private func gearButton(_ r: CGRect, _ g: GameState) {
        let k = g.profile.design(g.profile.skin), half = (r.width - 8) / 2
        for (i, name) in ["Skis", "Snowboard"].enumerated() {
            let b = CGRect(x: r.minX + CGFloat(i) * (half + 8), y: r.minY, width: half, height: r.height), on = g.profile.ride == i
            option(b, "gear\(i)", .gear(i), NSColor(srgbRed: 0.05, green: 0.50, blue: 0.85, alpha: 1), selected: on, radius: 14)
            for side in (i == 1 ? [2] : [0, 1]) as [Int] {
                let wide: CGFloat = side == 2 ? 18 : 11, long: CGFloat = side == 2 ? 88 : 96
                NSGraphicsContext.saveGraphicsState()
                let m = NSAffineTransform(); m.translateX(by: b.midX - long / 2, yBy: side == 2 ? b.maxY - 17 : b.maxY - 11 - CGFloat(side) * 11); m.rotate(byDegrees: -90); m.concat()
                (side == 2 ? boardPicture(k, small: true) : skiPicture(k, side, small: true)).draw(in: CGRect(x: -wide / 2, y: 0, width: wide, height: long))
                NSGraphicsContext.restoreGraphicsState()
            }
            text(name, CGPoint(x: b.midX, y: b.minY + 6), 14, .bold, on ? .white : NSColor(white: 1, alpha: 0.85), align: 0.5)
        }
    }
    func name(_ p: Page) -> String { board ? [.ski: "Free Ride", .skis: "Snowboards", .school: "Board School"][p] ?? p.title : p.title }
    /// Colour builds up in whatever is pointed at, and drains from the rest. Hits from the last frame decide what that is.
    func warm() {
        let now = CACurrentMediaTime(), dt = min(now - lastMenu, 0.05); lastMenu = now
        if let m = mouse { focus = hits.first { $0.rect.contains(m) }?.id }
        for id in Set(heat.keys).union(focus.map { [$0] } ?? []) {
            let on = id == focus, v = (heat[id] ?? 0) + (on ? 1 : -1) * CGFloat(dt) / (on ? 0.42 : 0.30)
            heat[id] = v <= 0 ? nil : min(v, 1)
        }
        if let f = forceHover { focus = f; heat[f] = forceHeat }
        hits = []
    }
    func openTitle() { titleAt = 0; leaveScreen() }
    func leaveScreen() { hits = []; heat = [:]; focus = nil }

    // MARK: colour bleed
    func option(_ r: CGRect, _ id: String, _ hit: MenuHit, _ color: NSColor, selected: Bool, radius: CGFloat = 10) {
        let shape = NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius)
        NSColor(srgbRed: 0.05, green: 0.08, blue: 0.14, alpha: 0.72).setFill(); shape.fill()
        if selected { color.withAlphaComponent(0.42).setFill(); shape.fill() }
        if let h = heat[id] { bleed(r, shape, color, h) }
        if selected { NSColor.white.setStroke(); let b = NSBezierPath(roundedRect: r.insetBy(dx: 1, dy: 1), xRadius: radius - 1, yRadius: radius - 1); b.lineWidth = 2; b.stroke() }
        hits.append((r, id, hit))
    }
    /// Paint running down from the top edge: an uneven front, with drips that race ahead of it.
    private func bleed(_ r: CGRect, _ shape: NSBezierPath, _ color: NSColor, _ heat: CGFloat) {
        NSGraphicsContext.saveGraphicsState(); shape.addClip()
        let e = heat * heat * (3 - 2 * heat), n = max(Int(r.width / 3), 8), seed = r.minX * 0.013 + r.minY * 0.031
        for (lead, alpha) in [(CGFloat(1.0), CGFloat(0.45)), (0.80, 1.0)] {        // a thin wash runs ahead of the solid colour
            let p = NSBezierPath(); p.move(to: CGPoint(x: r.minX, y: r.maxY + 1))
            for i in 0...n {
                let x = CGFloat(i) / CGFloat(n), px = x * r.width / 46 + seed
                let wave = 0.5 + 0.28 * sin(px * 1.7 + seed * 9) + 0.22 * sin(px * 3.9 + 1.3)
                let cell = px.rounded(.down), d = px - cell - 0.5, rnd = abs(sin(cell * 12.99 + seed * 4)) * 0.9 + 0.1
                let drip = exp(-d * d * 34) * rnd
                // Uneven while running, but always past the bottom edge once full.
                let depth = e * (0.62 + 0.40 * wave + 0.75 * drip) * lead + e * e * 0.75
                p.line(to: CGPoint(x: r.minX + x * r.width, y: r.maxY - depth * r.height))
            }
            p.line(to: CGPoint(x: r.maxX, y: r.maxY + 1)); p.close()
            color.withAlphaComponent(alpha).setFill(); p.fill()
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    // MARK: pages
    func heading(_ a: CGRect, _ y: CGFloat, _ s: String) {
        text(s, CGPoint(x: a.minX, y: y), 26, .bold)
    }
    /// Cards along the bottom, leaving the live scene visible above.
    private func grid(_ a: CGRect, count: Int, cols: Int, h: CGFloat, title: String, color: NSColor, id: String, picked: Int, hit: (Int) -> MenuHit, art: (CGRect, Int) -> Void) {
        let gap: CGFloat = 12, cw = min((a.width - gap * CGFloat(cols - 1)) / CGFloat(cols), 270), rows = (count + cols - 1) / cols
        for i in 0..<count {
            let r = CGRect(x: a.minX + CGFloat(i % cols) * (cw + gap), y: a.minY + CGFloat(rows - 1 - i / cols) * (h + gap), width: cw, height: h)
            option(r, "\(id)\(i)", hit(i), color, selected: i == picked, radius: 12); art(r, i)
        }
        heading(a, a.minY + CGFloat(rows) * (h + gap) + 8, title)
    }
    /// Lets rows of cards scroll inside `view` when they don't all fit, with a bar beside them. `row` says which row a card is in. Clips to the view, so the caller saves and restores the graphics state.
    func scrolls(_ view: CGRect, rows: Int, _ ch: CGFloat, _ gap: CGFloat, row: (String) -> Int?) {
        let step = ch + gap; scrollEnd = max(CGFloat(rows) * step - gap - view.height, 0)
        if focus != scrolledTo {       // the arrow keys bring their row into view
            scrolledTo = focus; if mouse == nil, let n = focus.flatMap(row) { let top = CGFloat(n) * step; scroll = min(max(scroll, top + ch + 26 - view.height), max(top - 26, 0)) }
        }
        scroll = min(max(scroll, 0), scrollEnd); guard scrollEnd > 0 else { return }
        let bar = CGRect(x: view.maxX + 14, y: view.minY, width: 6, height: view.height), h = bar.height * view.height / (view.height + scrollEnd)
        NSColor(white: 1, alpha: 0.16).setFill(); NSBezierPath(roundedRect: bar, xRadius: 3, yRadius: 3).fill()
        NSColor(white: 1, alpha: 0.80).setFill(); NSBezierPath(roundedRect: CGRect(x: bar.minX, y: bar.maxY - h - (bar.height - h) * scroll / scrollEnd, width: 6, height: h), xRadius: 3, yRadius: 3).fill()
        NSBezierPath(rect: view).addClip()
    }
    /// Packs of coins. A click adds one.
    private func coinPage(_ a: CGRect, _ g: GameState) {
        heading(a, a.maxY - 28, "Coin Shop")
        text("Pick a pack to add it to your coins, then spend them on skis and snowboards.", CGPoint(x: a.minX, y: a.maxY - 54), 14, .semibold, .white)
        let gap: CGFloat = 14, cw = min((a.width - gap * 2) / 3, 340), ch = min((a.height - 76) / 2 - gap, 250)
        for (i, q) in Profile.packs.enumerated() {
            let r = CGRect(x: a.minX + CGFloat(i % 3) * (cw + gap), y: a.maxY - 76 - CGFloat(i / 3 + 1) * (ch + gap) + gap, width: cw, height: ch)
            option(r, "pack\(i)", .pack(i), Page.coins.color, selected: false, radius: 12)
            pile(CGRect(x: r.minX + 20, y: r.minY + 74, width: r.width - 40, height: r.height - 92), rows: i + 1)
            text(q.name, CGPoint(x: r.minX + 16, y: r.minY + 40), 14, .semibold, NSColor(white: 1, alpha: 0.85)); text(q.coins.formatted(), CGPoint(x: r.minX + 16, y: r.minY + 12), 22, .heavy)
            let tag = CGRect(x: r.maxX - 90, y: r.minY + 15, width: 74, height: 30); HUD.green.setFill(); NSBezierPath(roundedRect: tag, xRadius: 15, yRadius: 15).fill()
            text(q.price, CGPoint(x: tag.midX, y: tag.midY - 9), 15, .heavy, NSColor(srgbRed: 0.02, green: 0.16, blue: 0.08, alpha: 1), align: 0.5)
        }
    }
    /// Coins lying in a heap, with one more row for each bigger pack.
    private func pile(_ p: CGRect, rows: Int) {
        let d = min(p.height / 3.6, p.width / 6.4), up = d * 0.50, dark = NSColor(srgbRed: 0.62, green: 0.38, blue: 0.03, alpha: 1), gold = NSColor(srgbRed: 1, green: 0.78, blue: 0.20, alpha: 1), light = NSColor(srgbRed: 1, green: 0.92, blue: 0.55, alpha: 1)
        for y in (0..<rows).reversed() { for i in 0..<(rows - y) {        // the back of the heap first
            let c = CGRect(x: p.midX + (CGFloat(i) - CGFloat(rows - y - 1) / 2) * d * 1.04 - d / 2, y: p.minY + CGFloat(y) * up, width: d, height: d)
            dark.setFill(); NSBezierPath(ovalIn: c).fill(); gold.setFill(); NSBezierPath(ovalIn: c.insetBy(dx: d * 0.06, dy: d * 0.06)).fill()
            dark.setStroke(); let ring = NSBezierPath(ovalIn: c.insetBy(dx: d * 0.20, dy: d * 0.20)); ring.lineWidth = d * 0.05; ring.stroke()
            light.setStroke(); let shine = NSBezierPath(); shine.appendArc(withCenter: CGPoint(x: c.midX, y: c.midY), radius: d * 0.38, startAngle: 100, endAngle: 170); shine.lineWidth = d * 0.05; shine.lineCapStyle = .round; shine.stroke()
        } }
    }
    /// The shop: a tab for each shelf of designs, and one for your own. Skis and snowboard share them all.
    private func shopPage(_ a: CGRect, _ g: GameState) {
        let p = g.profile, yours = g.shelf >= Skin.yours, rate = "Every \(Profile.pointsPerCoin) points earns 1 coin", tabs = Skin.shelves.map(\.name) + ["Your own"], tw = min((a.width - 8 * CGFloat(tabs.count - 1)) / CGFloat(tabs.count), 190)
        heading(a, a.maxY - 28, g.short > 0 ? "\(Skin.all[g.shortSkin].name) needs \(g.short.formatted()) more coins. \(Page.coinShop ? "Visit the Coin Shop" : "Do tricks to earn them")" : "\(gear("Your skis", "Your snowboards")). \(rate)")
        for (i, name) in tabs.enumerated() {
            let r = CGRect(x: a.minX + CGFloat(i) * (tw + 8), y: a.maxY - 82, width: tw, height: 40)
            option(r, "shelf\(i)", .shelf(i), Page.skis.color, selected: g.shelf == i, radius: 9)
            text(name, CGPoint(x: r.minX + 14, y: r.midY - 8), 14, .bold)
            text(i < Skin.yours ? "\(Skin.shelves[i].skins.filter { p.owned.contains($0) }.count)/\(Skin.shelves[i].skins.count)" : "\(p.made.count)", CGPoint(x: r.maxX - 12, y: r.midY - 7), 12, .semibold, NSColor(white: 1, alpha: 0.85), align: 1)
        }
        let own = p.made.indices.map { Skin.custom + $0 } + [Skin.draft], all = g.shelf == 0, list = yours ? own : Skin.shelves[g.shelf].skins + (all ? own : [])
        // More than three rows scroll. A little of the next one always shows, so you can tell that there is more.
        let gap: CGFloat = 12, view = CGRect(x: a.minX, y: a.minY, width: a.width, height: a.height - 96), cols = 7, rows = (list.count + cols - 1) / cols, more = rows > 3
        let cw = min((a.width - gap * CGFloat(cols - 1)) / CGFloat(cols), 270), ch = min(view.height / (more ? 3.25 : 3) - gap, 158)
        NSGraphicsContext.saveGraphicsState(); defer { NSGraphicsContext.restoreGraphicsState() }
        scrolls(view, rows: rows, ch, gap) { id in list.firstIndex { "skin\($0)" == id }.map { $0 / cols } }
        for (n, id) in list.enumerated() {
            let r = CGRect(x: a.minX + CGFloat(n % cols) * (cw + gap), y: view.maxY + scroll - CGFloat(n / cols) * (ch + gap) - ch, width: cw, height: ch); if more && !r.intersects(view) { continue }
            let k = p.design(id), new = id == Skin.draft
            option(r, "skin\(id)", new ? .make(true) : .skin(id), Page.skis.color, selected: id == p.skin, radius: 12); if more { hits[hits.count - 1].rect = r.intersection(view) }
            // The front of the skis, or most of the board, close enough to see the design.
            let room = r.height - 52, long = r.width - 20, part = Self.shown(board), w = min(long / part * (board ? 0.225 : 0.205), board ? room : room / 2 - 2)
            for side in (board ? [2] : [0, 1]) as [Int] {
                NSGraphicsContext.saveGraphicsState()
                let m = NSAffineTransform(), y = r.maxY - 9 - room / 2 + (side == 2 ? 0 : (0.5 - CGFloat(side)) * (w + 4)), art = shopPicture(k, side)
                m.translateX(by: r.minX + 10, yBy: y); m.rotate(byDegrees: -90); m.concat()
                art.draw(in: CGRect(x: -w / 2, y: 0, width: w, height: long))
                NSGraphicsContext.restoreGraphicsState()
            }
            let owned = id >= Skin.custom || p.owned.contains(id)
            text(new ? "Make your own" : k.name, CGPoint(x: r.midX, y: r.minY + (owned ? 14 : 23)), k.name.count > 13 ? 12 : 13, .semibold, align: 0.5)
            if !owned { coins(new ? Skin.makePrice : k.price, CGPoint(x: r.midX, y: r.minY + 7), 12, align: 0.5) }
        }
    }
    private func trailsPage(_ a: CGRect, _ g: GameState) {
        heading(a, a.maxY - 28, "Choose a trail")
        for (i, q) in Grade.allCases.enumerated() {
            let r = CGRect(x: a.minX + CGFloat(i) * (min((a.width - 24) / 4, 214) + 8), y: a.maxY - 82, width: min((a.width - 24) / 4, 214), height: 40)
            option(r, "grade\(i)", .grade(q), Page.trails.color, selected: g.grade == q, radius: 9)
            sign(q, CGPoint(x: r.minX + (q == .extreme ? 26 : 20), y: r.midY)); text(q.rawValue, CGPoint(x: r.midX + (q == .extreme ? 20 : 12), y: r.midY - 8), 14, .bold, align: 0.5)
        }
        let list = Mountain.all.indices.filter { Mountain.all[$0].grade == g.grade }, gap: CGFloat = 12, cw = min((a.width - 36) / 4, 260), ch = min((a.height - 96) / 3 - gap, 158)
        for (n, i) in list.enumerated() {
            let r = CGRect(x: a.minX + CGFloat(n % 4) * (cw + gap), y: a.maxY - 96 - CGFloat(n / 4 + 1) * (ch + gap) + gap, width: cw, height: ch)
            option(r, "trail\(i)", .trail(i), Page.trails.color, selected: false, radius: 12); mountainArt(r, Mountain.all[i], g.profile.times[Mountain.all[i].name], points: g.profile.points[Mountain.all[i].name])
        }
    }
    func mountainArt(_ r: CGRect, _ h: Mountain, _ best: Double?, points: Int? = nil) {
        let t = h.terrain, m = Mood.all[t.mood], e = m.exposure * 1.5, p = CGRect(x: r.minX + 9, y: r.minY + 46, width: r.width - 18, height: r.height - 55)
        NSGraphicsContext.saveGraphicsState(); NSBezierPath(roundedRect: p, xRadius: 6, yRadius: 6).addClip()
        NSGradient(starting: display(m.horizon * e), ending: display(m.zenith * e))!.draw(in: p, angle: 90)
        let seed = Double(t.peak.y), tall = Double(t.peak.x), land = Double(t.peak.z)
        for (k, tone) in [(0, Float(0.42)), (1, 0.9)] {
            let b = NSBezierPath(); b.move(to: p.origin)
            for i in 0...60 {
                let x = Double(i) / 60, q = x * 7 + seed
                var y = 0.10 + tall * (0.16 + 0.24 * (1 - abs(sin(q))) + 0.12 * (1 - abs(sin(q * 2.3 + 1))) + 0.05 * abs(sin(q * 6)))
                if land > 0 { let d = abs(x - 0.60); y = max(y * 0.8, t.peak.w > 0.5 ? 0.12 + land * 0.72 * exp(-d * 5.5) : land * (0.92 - d * 3.4 + (x > 0.6 ? 0.03 * sin(d * 60) : 0))) }
                if k == 1 { y = 0.06 + (1 - x) * t.slope * 0.9 + 0.02 * t.bump * sin(q * 1.6) }
                b.line(to: CGPoint(x: p.minX + CGFloat(x) * p.width, y: p.minY + CGFloat(min(y, 0.96)) * p.height))
            }
            b.line(to: CGPoint(x: p.maxX, y: p.minY)); b.close()
            display((m.horizon * 0.5 + m.sunCol * 0.16) * e * tone).setFill(); b.fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        if let n = points {      // the most points so far, on the picture
            let s = "\(n.formatted()) points", w = (s as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12, weight: .bold)]).width + 16, b = CGRect(x: p.maxX - w - 5, y: p.maxY - 25, width: w, height: 20)
            NSColor(white: 0, alpha: 0.62).setFill(); NSBezierPath(roundedRect: b, xRadius: 10, yRadius: 10).fill(); text(s, CGPoint(x: b.midX, y: b.minY + 3), 12, .bold, HUD.gold, align: 0.5)
        }
        text(h.name, CGPoint(x: r.minX + 12, y: r.minY + 24), h.name.count > 16 ? 13 : 15, .bold)
        text(h.country, CGPoint(x: r.minX + 12, y: r.minY + 8), 12, .medium, NSColor(white: 0.78, alpha: 1))
        let won = best.map { $0 < h.target } ?? false, beat = text(won ? "Beaten" : "Beat \(HUD.clock(h.target))", CGPoint(x: r.maxX - 12, y: r.minY + 8), 12, .semibold, won ? HUD.green : HUD.gold, align: 1)
        if won { check(CGPoint(x: r.maxX - 12 - beat - 17, y: r.minY + 9)) }
        text(best.map(HUD.clock) ?? "\(h.length.formatted()) m", CGPoint(x: r.maxX - 12, y: r.minY + 26), 12, .semibold, best == nil ? NSColor(white: 1, alpha: 0.85) : HUD.green, align: 1)
    }
    func sign(_ g: Grade, _ c: CGPoint) {
        if g == .extreme { sign(.hard, CGPoint(x: c.x - 8, y: c.y)); sign(.hard, CGPoint(x: c.x + 8, y: c.y)); return }
        let b: NSBezierPath
        // Trail grade sign: circle, square or diamond.
        switch g {
        case .easy: b = NSBezierPath(ovalIn: CGRect(x: c.x - 8, y: c.y - 8, width: 16, height: 16)); NSColor(srgbRed: 0.20, green: 0.75, blue: 0.35, alpha: 1).setFill()
        case .medium: b = NSBezierPath(rect: CGRect(x: c.x - 7.5, y: c.y - 7.5, width: 15, height: 15)); NSColor(srgbRed: 0.20, green: 0.50, blue: 1, alpha: 1).setFill()
        case .hard, .extreme:
            b = NSBezierPath(); b.move(to: CGPoint(x: c.x, y: c.y + 10)); b.line(to: CGPoint(x: c.x + 10, y: c.y)); b.line(to: CGPoint(x: c.x, y: c.y - 10)); b.line(to: CGPoint(x: c.x - 10, y: c.y)); b.close(); NSColor.black.setFill()
        }
        b.fill(); NSColor.white.setStroke(); b.lineWidth = 1.5; b.stroke()
    }
    /// Paint a pair of your own. Every click shows at once on the skis.
    private func makerPage(_ a: CGRect, _ g: GameState) {
        let p = g.profile, k = p.design(Skin.draft), tall = min(a.height - 20, 540), wide = tall * 0.205, x = a.minX + wide * 2 + 74, color = Page.skis.color
        if board { boardPicture(k).draw(in: CGRect(x: a.minX + wide * 0.5 + 7, y: a.maxY - tall, width: tall * 0.194, height: tall)) }
        else { for side in [0, 1] { skiPicture(k, side).draw(in: CGRect(x: a.minX + CGFloat(side) * (wide + 14), y: a.maxY - tall, width: wide, height: tall)) } }
        text("Make your own", CGPoint(x: x, y: a.maxY - 30), 26, .bold)
        let q: CGFloat = min((a.maxX - x - 7 * 8) / 8, 50); var y = a.maxY - 48
        let parts: [String] = board ? ["Nose", "Tail"] : ["Left ski", "Right ski"]
        for (part, name) in parts.enumerated() {
            y -= 24; text(name, CGPoint(x: x, y: y), 15, .semibold); y -= 6
            for (i, c) in Skin.paints.enumerated() {
                let r = CGRect(x: x + CGFloat(i % 8) * (q + 8), y: y - q - CGFloat(i / 8) * (q + 8), width: q, height: q), id = "paint\(part)-\(i)", on = p.mine[part] == i, d: CGFloat = on ? 7 : 5 - 4 * (heat[id] ?? 0)
                option(r, id, .mine(part, i), .white, selected: on, radius: 10)
                display(c).setFill(); NSBezierPath(roundedRect: r.insetBy(dx: d, dy: d), xRadius: 6, yRadius: 6).fill()
            }
            y -= 2 * (q + 8) + 6
        }
        y -= 24; text("Pattern", CGPoint(x: x, y: y), 15, .semibold); y -= 6
        let w = q * 2 + 8
        for (i, t) in Skin.patterns.enumerated() {
            let r = CGRect(x: x + CGFloat(i % 4) * (w + 8), y: y - 40 - CGFloat(i / 4) * 48, width: w, height: 40)
            option(r, "pattern\(i)", .mine(2, i), color, selected: p.mine[2] == i); text(t.name, CGPoint(x: r.midX, y: r.midY - 9), 14, .semibold, align: 0.5)
        }
        y -= 2 * 48 + 12
        let r = CGRect(x: x, y: y - 46, width: w * 2 + 8, height: 46)
        let had = p.made.contains(p.mine)
        option(r, "made", .save, color, selected: false)
        if had { text("Wear it", CGPoint(x: r.midX, y: r.midY - 12), 19, .bold, align: 0.5) } else { text("Save", CGPoint(x: r.minX + 22, y: r.midY - 12), 19, .bold); coins(Skin.makePrice, CGPoint(x: r.maxX - 22, y: r.midY - 10), 17, align: 1) }
        let b = CGRect(x: r.maxX + 8, y: r.minY, width: w, height: 46)
        option(b, "unmade", .make(false), color, selected: false); text("Back", CGPoint(x: b.midX, y: b.midY - 12), 19, .bold, align: 0.5)
        let short = Skin.makePrice - p.coins
        text(had ? "You already have this one" : short > 0 ? "You need \(short.formatted()) more coins to save it. \(Page.coinShop ? "Visit the Coin Shop" : "Do tricks to earn them")" : "Saving keeps it for good, on skis and snowboard", CGPoint(x: x, y: r.minY - 26), 14, .semibold, g.short > 0 && !had ? HUD.gold : dim)
    }
    private func flagArt(_ p: CGPoint, _ c: F3, _ style: Float, _ k: CGFloat) {
        NSColor(white: 0.9, alpha: 1).setFill(); CGRect(x: p.x, y: p.y, width: 3, height: 74 * k).fill()
        let key = "\(style)\(c)"
        if flagPictures[key] == nil {
            let w = 162, h = 108; var px = [UInt8](repeating: 0, count: w * h * 4)
            for y in 0..<h { for x in 0..<w {
                let q = SIMD2((Float(x) + 0.5) / Float(w), 1 - (Float(y) + 0.5) / Float(h)); guard Flag.shape(Int(style), q) else { continue }
                let v = Flag.paint(Int(style), q, c), o = (y * w + x) * 4
                for n in 0..<3 { px[o + n] = UInt8(pow(min(max(v[n], 0), 1), 1 / 2.2) * 255) }; px[o + 3] = 255
            } }
            let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: CGDataProvider(data: Data(px) as CFData)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
            flagPictures[key] = NSImage(cgImage: cg, size: NSSize(width: w, height: h))
        }
        flagPictures[key]!.draw(in: CGRect(x: p.x + 3, y: p.y + 74 * k - 36 * k, width: 54 * k, height: 36 * k))
    }
    private func schoolPage(_ a: CGRect, _ g: GameState, _ w: World) {
        let lessons = g.profile.lessons, cols = 7, gap: CGFloat = 10, cw = min((a.width + gap) / CGFloat(cols) - gap, 140), k = (cw - 16) / 121, ch = 74 * k + 42
        var y = a.maxY
        // Start the whole school again. It asks once more before clearing anything.
        let back = CGRect(x: a.minX + CGFloat(cols) * (cw + gap) - gap - 150, y: a.maxY - 27, width: 150, height: 30), count = lessons.filter { g.profile.learned.contains($0.key) }.count
        option(back, "resetSchool", .resetSchool, NSColor(srgbRed: 0.86, green: 0.12, blue: 0.20, alpha: 1), selected: g.resetAsk, radius: 15); text(g.resetAsk ? "Click to confirm" : "Reset", CGPoint(x: back.midX, y: back.midY - 9), 14, .bold, align: 0.5)
        text(g.resetAsk ? "Start again from 0 of \(lessons.count)?" : "\(count) of \(lessons.count) learned", CGPoint(x: back.minX - 14, y: back.midY - 9), 14, .semibold, dim, align: 1)
        for group in Trick.Group.allCases {
            let title = group.rawValue, list = lessons.indices.filter { lessons[$0].trick.group == group }; if list.isEmpty { continue }
            text(title, CGPoint(x: a.minX, y: y - 22), 20, .bold); y -= 32
            for (n, i) in list.enumerated() {
                let r = CGRect(x: a.minX + CGFloat(n % cols) * (cw + gap), y: y - ch - CGFloat(n / cols) * (ch + gap), width: cw, height: ch), l = lessons[i], id = "lesson\(i)"
                option(r, id, .lesson(i), Page.school.color, selected: false, radius: 12)
                let p = CGRect(x: r.midX - 121 * k / 2, y: r.maxY - 9 - 74 * k, width: 121 * k, height: 74 * k)
                NSColor(white: 0, alpha: 0.35).setFill(); NSBezierPath(roundedRect: p, xRadius: 6, yRadius: 6).fill()
                let jump = l.trick.isJump
                guide(p, k, jump ? l.hands.from : l.from, jump ? l.hands.to : l.to, l.move, focus == id ? Double(w.time) : nil, small: true)
                let done = g.profile.learned.contains(l.key)
                text(l.trick.name, CGPoint(x: r.midX, y: r.minY + 11), 13, .semibold, align: 0.5)
                if done { check(CGPoint(x: p.maxX - 17, y: p.maxY - 17)) }
            }
            y -= CGFloat((list.count + cols - 1) / cols) * (ch + gap) + 14
        }
        let i = focus.flatMap { $0.hasPrefix("lesson") ? Int($0.dropFirst(6)) : nil }
        text(i.map { lessons[$0].how } ?? gear("Pick a trick to see how it is done", "Blue is your front finger, the nose. Red is your back finger, the tail"), CGPoint(x: a.minX, y: y - 14), 16, .semibold)
    }
    private func statsPage(_ a: CGRect, _ p: Profile) {
        heading(a, a.maxY - 28, "Your stats")
        let d = p.distance, items = [("Best score", p.best.formatted()), ("Top speed", String(format: "%.0f km/h", p.topSpeed * 3.6 * SkiMotion.dial)), ("Longest air", String(format: "%.1f s", p.longestAir)),
                     (gear("Distance skied", "Distance ridden"), d < 1000 ? String(format: "%.0f m", d) : String(format: "%.1f km", d / 1000)), ("Tricks caught", p.caught.formatted()), ("Best in Training", "\(p.bestTraining.formatted()) m"), ("Wipeouts", p.wipeouts.formatted()), ("Coins", p.coins.formatted()), ("Best trail points, added up", p.points.values.reduce(0, +).formatted())]
        let cw = min((a.width - 24) / 3, 260)
        for (i, t) in items.enumerated() {
            let r = CGRect(x: a.minX + CGFloat(i % 3) * (cw + 12), y: a.maxY - 160 - CGFloat(i / 3) * 122, width: cw, height: 110)
            panel(r, 12, 0.72); text(t.1, CGPoint(x: r.minX + 18, y: r.minY + 44), 34, .bold); text(t.0, CGPoint(x: r.minX + 18, y: r.minY + 20), 14, .medium, dim)
        }
    }
    func settingsPage(_ a: CGRect, _ g: GameState, test: Bool = true) {
        heading(a, a.maxY - 28, "Settings")
        for (i, s) in Profile.settings.enumerated() {
            let y = a.maxY - 88 - CGFloat(i) * 52
            text(s.name, CGPoint(x: a.minX, y: y + 11), 16, .semibold)
            let w: CGFloat = min(126, (a.width - 230) / 3 - 8)
            for (k, o) in s.options.enumerated() {
                let r = CGRect(x: a.minX + 220 + CGFloat(k) * (w + 8), y: y, width: w, height: 40), on = g.profile[keyPath: s.key] == k
                option(r, "set\(i)-\(k)", .setting(i, k), Page.settings.color, selected: on, radius: 9)
                text(o, CGPoint(x: r.midX, y: r.midY - 8), 14, .semibold, align: 0.5)
            }
        }
        guard test else { return }
        let r = CGRect(x: a.minX, y: a.maxY - 88 - CGFloat(Profile.settings.count) * 52 - 6, width: 200, height: 42)
        option(r, "test", .test, Page.settings.color, selected: false, radius: 9); text("Run trackpad test", CGPoint(x: r.midX, y: r.midY - 8), 14, .semibold, align: 0.5)
    }

    /// Moves the keyboard focus to the nearest option in a direction.
    func moveFocus(_ dx: CGFloat, _ dy: CGFloat) {
        mouse = nil
        guard let f = focus, let from = hits.first(where: { $0.id == f })?.rect else { focus = hits.first?.id; return }
        let best = hits.filter { $0.id != f }.compactMap { h -> (String, CGFloat)? in
            let x = h.rect.midX - from.midX, y = h.rect.midY - from.midY, along = x * dx + y * dy, off = abs(x * dy) + abs(y * dx)
            return along > 6 ? (h.id, along + off * 2.2) : nil
        }.min { $0.1 < $1.1 }
        if let b = best { focus = b.0 }
    }

    // MARK: wipeout
    func wastedScreen(_ s: CGSize, _ w: World) {
        guard w.wasted > 0.02 else { return }
        let k = min(CGFloat(w.wasted) * 1.15, 1), y = s.height * 0.52, W = s.width, tall = s.height * 0.17
        // A soft dark band right across the screen, fading out above and below.
        NSGradient(colors: [0, 0.78, 0.78, 0].map { NSColor(srgbRed: 0.01, green: 0.01, blue: 0.015, alpha: $0 * k) }, atLocations: [0, 0.32, 0.68, 1], colorSpace: .sRGB)!.draw(in: CGRect(x: 0, y: y - tall, width: W, height: tall * 2), angle: 90)
        // Plain, heavy capitals that drift slowly closer.
        let size = s.height * 0.135 * (1 + 0.10 * CGFloat(max(1.4 - w.motion.crash, 0) / 1.4)), sh = NSShadow(); sh.shadowColor = NSColor(white: 0, alpha: 0.9 * k); sh.shadowBlurRadius = size * 0.10; sh.shadowOffset = NSSize(width: 0, height: -size * 0.02)
        let a = NSAttributedString(string: "WASTED", attributes: [.font: NSFont.systemFont(ofSize: size, weight: .heavy, width: .condensed), .kern: size * 0.045, .shadow: sh, .foregroundColor: NSColor(srgbRed: 0.76, green: 0.07, blue: 0.09, alpha: k)])
        a.draw(at: CGPoint(x: (W - a.size().width + size * 0.045) / 2, y: y - a.size().height / 2))
    }

    // MARK: catching
    /// The ring that says when to catch: it closes on the inner circle, and both turn green at the right moment.
    func catchRing(_ size: CGSize, _ w: World, _ time: Double) {
        if let m = w.lastMark, w.time - m.time < 0.75 {
            let k = CGFloat((w.time - m.time) / 0.75), c = w.markPoint(size), r = 92 + 60 * k
            let (s, col): (String, NSColor) = m.mark == .perfect ? ("Perfect!", HUD.green) : m.mark == .good ? ("Caught!", .white) : ("Too early", HUD.red)
            if m.mark != .early { col.withAlphaComponent(1 - k).setStroke(); let b = NSBezierPath(ovalIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)); b.lineWidth = 8 * (1 - k) + 1; b.stroke() }
            text(s, CGPoint(x: c.x, y: c.y + 108 + 14 * k), 34, .black, col.withAlphaComponent(1 - k * k), align: 0.5)
        }
        guard let q = w.tricks.cue else { return }
        let c = w.markPoint(size), inner: CGFloat = 92, amber = NSColor(srgbRed: 1, green: 0.76, blue: 0.25, alpha: 1)
        let rotation = q.kind == .rotation, go = q.ready, col = q.doomed ? HUD.red : go ? HUD.green : amber
        func ring(_ r: CGFloat, _ width: CGFloat, _ k: NSColor) { k.setStroke(); let b = NSBezierPath(ovalIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)); b.lineWidth = width; b.stroke() }
        if go { HUD.green.withAlphaComponent(0.16).setFill(); NSBezierPath(ovalIn: CGRect(x: c.x - inner, y: c.y - inner, width: inner * 2, height: inner * 2)).fill() }
        ring(inner, 9, NSColor(white: 0, alpha: 0.35)); ring(inner, go ? 7 : 4, col)
        let outer = inner + (1 - CGFloat(q.closing)) * 150
        ring(outer, 7, NSColor(white: 0, alpha: 0.25)); ring(outer, 4, col)
        // Time left before the ground, draining around the ring.
        let left = CGFloat(min(q.airLeft / 1.6, 1)), arc = NSBezierPath()
        arc.appendArc(withCenter: c, radius: inner - 13, startAngle: 90, endAngle: 90 - 360 * left, clockwise: true)
        (q.airLeft < 0.4 ? HUD.red : NSColor(white: 1, alpha: 0.8)).setStroke(); arc.lineWidth = 4; arc.lineCapStyle = .round; arc.stroke()
        let word = q.doomed ? "Too low!" : rotation ? (go ? (q.loose ? "CATCH!" : "LIFT AND TAP!") : q.loose ? (q.turns > 1 ? "Wait for \(q.turns)" : "Wait") : "Let go") : q.loose ? "Tap to catch" : q.ready ? (q.airLeft < 0.75 ? "BRING IT BACK!" : "Hold") : "Hold"
        text(word, CGPoint(x: c.x, y: c.y + inner + 14), go && (rotation || q.airLeft < 0.75) ? 36 : 24, .black, col, align: 0.5)
    }
}
