import AppKit
import CommonCrypto

/// The code that shows the Coin Shop. Only a slow, salted hash of it is kept here, never the code itself.
enum ShopCode {
    private static let salt: [UInt8] = bytes("e4be5734f4c56412121da7fc49dd3dc3"), hash = bytes("6ab8c22e9e8df4bcc824bbf3dcf7c59343b095f812b933ee8818239393c1be9a")
    private static func bytes(_ s: String) -> [UInt8] { let c = Array(s); return stride(from: 0, to: c.count, by: 2).map { UInt8(String(c[$0...$0 + 1]), radix: 16)! } }
    static func opens(_ typed: String) -> Bool {
        var out = [UInt8](repeating: 0, count: hash.count)
        let ok = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), typed, typed.utf8.count, salt, salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 400_000, &out, out.count)
        return ok == kCCSuccess && out == hash
    }
}

/// The small lock in the bottom right corner of the menu, and the box it opens.
extension HUD {
    func lockButton(_ s: CGSize) {
        let r = CGRect(x: s.width - 48 - 36, y: 15, width: 36, height: 36), c = CGPoint(x: r.midX, y: r.midY - 3)
        option(r, "lock", .lock, NSColor(srgbRed: 0.36, green: 0.42, blue: 0.54, alpha: 1), selected: false, radius: 18)
        NSColor(white: 1, alpha: 0.80).set()
        NSBezierPath(roundedRect: CGRect(x: c.x - 7, y: c.y - 5, width: 14, height: 10), xRadius: 2.5, yRadius: 2.5).fill()
        // The hook is lifted off on one side while the shop is showing.
        let b = NSBezierPath(), up: CGFloat = Page.coinShop ? 3 : 0; b.move(to: CGPoint(x: c.x - 4.5, y: c.y + 4)); b.line(to: CGPoint(x: c.x - 4.5, y: c.y + 7 + up))
        b.appendArc(withCenter: CGPoint(x: c.x, y: c.y + 7 + up), radius: 4.5, startAngle: 180, endAngle: 0, clockwise: true)
        if up == 0 { b.line(to: CGPoint(x: c.x + 4.5, y: c.y + 4)) }
        b.lineWidth = 2; b.stroke()
    }
    func codeBox(_ s: CGSize, _ g: GameState) {
        guard let typed = g.code else { return }
        hits = []        // nothing behind the box can be clicked
        NSColor(white: 0, alpha: 0.55).setFill(); CGRect(origin: .zero, size: s).fill(using: .sourceOver)
        let on = Page.coinShop, r = CGRect(x: s.width / 2 - 210, y: s.height / 2 - 115, width: 420, height: 230)
        NSColor(srgbRed: 0.14, green: 0.19, blue: 0.29, alpha: 0.98).setFill(); NSBezierPath(roundedRect: r, xRadius: 18, yRadius: 18).fill()
        text(on ? "Coin Shop is on" : "Enter code", CGPoint(x: r.midX, y: r.maxY - 58), 26, .heavy, align: 0.5)
        if on { text("Turn it off? You will need the code to bring it back.", CGPoint(x: r.midX, y: r.midY + 6), 14, .medium, dim, align: 0.5) } else {
            let f = CGRect(x: r.minX + 28, y: r.midY - 12, width: r.width - 56, height: 48), box = NSBezierPath(roundedRect: f, xRadius: 10, yRadius: 10)
            NSColor(white: 1, alpha: 0.10).setFill(); box.fill(); (g.codeWrong ? HUD.loss : NSColor(white: 1, alpha: 0.45)).setStroke(); box.lineWidth = 2; box.stroke()
            let n = typed.count, gap: CGFloat = 16, x = f.midX - CGFloat(n) * gap / 2
            NSColor.white.setFill(); for i in 0..<n { NSBezierPath(ovalIn: CGRect(x: x + CGFloat(i) * gap + 3, y: f.midY - 5, width: 10, height: 10)).fill() }
            if g.codeWrong { text("Wrong code", CGPoint(x: f.midX, y: f.midY - 11), 17, .bold, HUD.loss, align: 0.5) }
            else if CACurrentMediaTime().truncatingRemainder(dividingBy: 1) < 0.55 { CGRect(x: x + CGFloat(n) * gap + 2, y: f.midY - 12, width: 2, height: 24).fill() }
        }
        let w = (r.width - 56 - 12) / 2, red = NSColor(srgbRed: 0.86, green: 0.12, blue: 0.20, alpha: 1)
        for (i, (name, hit)) in [("Cancel", MenuHit.codeCancel), (on ? "Turn off" : "OK", .codeEnter)].enumerated() {
            let b = CGRect(x: r.minX + 28 + CGFloat(i) * (w + 12), y: r.minY + 26, width: w, height: 44)
            option(b, i == 0 ? "codeCancel" : "codeEnter", hit, i == 0 || on ? red : Page.trails.color, selected: false); text(name, CGPoint(x: b.midX, y: b.midY - 11), 17, .bold, align: 0.5)
        }
    }
}

extension App {
    static let codeLength = 20
    /// Everything typed goes to the box while it is open.
    func typeCode(_ e: NSEvent) {
        guard let typed = state.code else { return }
        switch e.keyCode {
        case 53: choose(.codeCancel)
        case 36, 76: choose(Page.coinShop ? .codeCancel : .codeEnter)       // Return never turns the shop off by accident
        case 51: state.code = String(typed.dropLast()); state.codeWrong = false
        default:
            guard !Page.coinShop, !e.modifierFlags.contains(.command), let c = e.characters, !c.isEmpty, c.unicodeScalars.allSatisfy({ $0.value > 32 && $0.value != 127 && !(0xF700...0xF8FF).contains($0.value) }), typed.count < Self.codeLength else { return }
            state.code = typed + c; state.codeWrong = false
        }
    }
    func enterCode() {
        guard let typed = state.code else { return }
        if Page.coinShop { showShop(false) } else if !typed.isEmpty { if ShopCode.opens(typed) { showShop(true) } else { state.code = ""; state.codeWrong = true } }
    }
    private func showShop(_ on: Bool) {
        Page.coinShop = on; state.code = nil; state.codeWrong = false; hud.leaveScreen()
        if !isAutoplaying { UserDefaults.standard.set(on, forKey: "coinShop") }      // remembered on this Mac
        if on { choose(.page(.coins)) } else if state.page == .coins { state.page = nil; world.menuPage = false }
    }
}
