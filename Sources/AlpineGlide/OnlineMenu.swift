import AppKit
import simd
import SkiInput

/// The multiplayer pages, and what is on screen during a race.
extension HUD {
    private static let stop = NSColor(srgbRed: 0.86, green: 0.12, blue: 0.20, alpha: 1), go = NSColor(srgbRed: 0.05, green: 0.55, blue: 0.38, alpha: 1), sky = NSColor(srgbRed: 0.05, green: 0.50, blue: 0.85, alpha: 1)
    /// A button with its name in the middle.
    private func button(_ r: CGRect, _ id: String, _ h: OnlineHit, _ t: String, _ c: NSColor, size: CGFloat = 15, selected: Bool = false) {
        option(r, id, .online(h), c, selected: selected, radius: min(r.height / 2, 12)); text(t, CGPoint(x: r.midX, y: r.midY - size * 0.62), size, .bold, align: 0.5)
    }
    private func arrow(_ r: CGRect, _ id: String, _ h: OnlineHit, _ way: CGPoint, _ c: NSColor) {
        option(r, id, .online(h), c, selected: false, radius: 7)
        let k = min(r.width, r.height) * 0.20, b = NSBezierPath(), m = CGPoint(x: r.midX, y: r.midY)
        b.move(to: CGPoint(x: m.x - way.x * k * 0.6 - way.y * k, y: m.y - way.y * k * 0.6 + way.x * k)); b.line(to: CGPoint(x: m.x + way.x * k * 0.7, y: m.y + way.y * k * 0.7)); b.line(to: CGPoint(x: m.x - way.x * k * 0.6 + way.y * k, y: m.y - way.y * k * 0.6 - way.x * k))
        b.lineWidth = 2.5; b.lineCapStyle = .round; b.lineJoinStyle = .round; NSColor.white.setStroke(); b.stroke()
    }
    func onlinePage(_ a: CGRect, _ g: GameState) {
        let o = g.online
        if let r = o.card { resultCard(a, r, o); return }
        guard let room = o.room, o.status == .inRoom else { lobby(a, o); return }
        if o.adding { adder(a, g, room); return }
        if o.choosing { closet(a, g); return }
        // The code, big enough to read out.
        text("Room code", CGPoint(x: a.minX, y: a.maxY - 16), 13, .semibold, dim)
        let code = NSAttributedString(string: o.code, attributes: [.font: NSFont.monospacedSystemFont(ofSize: 40, weight: .heavy), .foregroundColor: HUD.gold, .kern: 5]); code.draw(at: CGPoint(x: a.minX, y: a.maxY - 64))
        let x = a.minX + code.size().width + 10, copied = CACurrentMediaTime() - o.copiedAt < 1.6
        button(CGRect(x: x, y: a.maxY - 55, width: 84, height: 32), "olCopy", .copy, copied ? "Copied" : "Copy", Self.sky, size: 13)
        text("Friends open Multiplayer and join with this code", CGPoint(x: x + 98, y: a.maxY - 47), 13, .medium, dim)
        button(CGRect(x: a.maxX - 116, y: a.maxY - 26, width: 116, height: 32), "olLeave", .leave, "Leave room", Self.stop, size: 13)
        let top = a.maxY - 78, L = (a.width - 18) * 0.52, right = CGRect(x: a.minX + L + 18, y: a.minY, width: a.width - L - 18, height: top - a.minY)
        // Players and the scoreboard in one.
        let list = room.players.sorted { $0.points != $1.points ? $0.points > $1.points : $0.wins != $1.wins ? $0.wins > $1.wins : $0.id < $1.id }, many = room.max > 5 && list.count > 5, rh: CGFloat = many ? 23 : 33, rows = CGFloat(many ? list.count : 5)
        let p = CGRect(x: a.minX, y: top - 36 - rows * rh, width: L, height: 36 + rows * rh); panel(p, 12, 0.72)
        text("Players  \(list.count)/\(room.max)", CGPoint(x: p.minX + 14, y: p.maxY - 26), 15, .bold)
        text("Wins", CGPoint(x: p.maxX - 78, y: p.maxY - 24), 12, .semibold, dim, align: 1); text("Points", CGPoint(x: p.maxX - 14, y: p.maxY - 24), 12, .semibold, dim, align: 1)
        for (n, q) in list.enumerated() {
            let y = p.maxY - 36 - CGFloat(n + 1) * rh, s: CGFloat = many ? 13 : 15, b = y + rh / 2 - s * 0.62, racing = room.race?.runs.contains { $0.id == q.id && !$0.ended } ?? false
            if q.id == o.me { NSColor(white: 1, alpha: 0.10).setFill(); NSBezierPath(roundedRect: CGRect(x: p.minX + 5, y: y + 1, width: p.width - 10, height: rh - 2), xRadius: 7, yRadius: 7).fill() }
            for (i, c) in [q.skin.left, q.skin.right].enumerated() { display(c).setFill(); NSBezierPath(roundedRect: CGRect(x: p.minX + 14 + CGFloat(i) * 6, y: y + rh / 2 - 7, width: 4, height: 14), xRadius: 2, yRadius: 2).fill() }
            var x = p.minX + 34; x += text(q.name, CGPoint(x: x, y: b), s, .bold) + 8
            x += text("\(RideType.all[q.type].name) \(q.ride == 1 ? "board" : "skis")", CGPoint(x: x, y: b + 1), s - 3, .medium, dim) + 8
            if q.id == room.host { text("Host", CGPoint(x: x, y: b + 1), s - 3, .bold, HUD.gold) } else if racing { text("Racing", CGPoint(x: x, y: b + 1), s - 3, .bold, HUD.blue) } else if q.ready { text("Ready", CGPoint(x: x, y: b + 1), s - 3, .bold, HUD.green) }
            text("\(q.wins)", CGPoint(x: p.maxX - 78, y: b), s, .semibold, align: 1); text("\(q.points)", CGPoint(x: p.maxX - 14, y: b), s, .heavy, align: 1)
        }
        gearPicker(CGRect(x: a.minX, y: a.minY, width: L, height: p.minY - 10 - a.minY), g)
        queue(right, room, o)
    }
    /// The three kinds of skis or boards with their strengths, and your own designs.
    private func gearPicker(_ r: CGRect, _ g: GameState) {
        let ride = g.profile.ride, o = g.online, w = (r.width - 16) / 3, h = min(r.height - 84, 138), top = r.maxY - 24
        text(gear("Your skis", "Your board"), CGPoint(x: r.minX, y: r.maxY - 18), 15, .bold); text("Every kind has the same number of bars", CGPoint(x: r.maxX, y: r.maxY - 16), 12, .medium, dim, align: 1)
        for k in 0..<3 {
            let t = RideType.all[ride * 3 + k], c = CGRect(x: r.minX + CGFloat(k) * (w + 8), y: top - h, width: w, height: h)
            option(c, "olType\(k)", .online(.type(k)), Page.skis.color, selected: o.types[ride] == k, radius: 11)
            text(t.name, CGPoint(x: c.minX + 10, y: c.maxY - 23), 14, .bold); text(t.note, CGPoint(x: c.minX + 10, y: c.maxY - 38), 10.5, .medium, NSColor(white: 1, alpha: 0.8))
            let step = min((h - 48) / 4, 22)
            for (i, b) in t.bars.enumerated() {
                let y = c.maxY - 46 - CGFloat(i + 1) * step + 4; text(b.name, CGPoint(x: c.minX + 10, y: y), 11, .semibold)
                let x = c.minX + 58, bw = (c.maxX - 10 - x + 2) / 10
                for n in 0..<10 { (n < b.value ? HUD.gold : NSColor(white: 1, alpha: 0.18)).setFill(); NSBezierPath(roundedRect: CGRect(x: x + CGFloat(n) * bw, y: y + 3, width: bw - 2, height: 8), xRadius: 1.5, yRadius: 1.5).fill() }
            }
        }
        // The design you wear, lying down. A click shows all of yours.
        let d = CGRect(x: r.minX, y: top - h - 8 - 46, width: r.width, height: 46), k = g.profile.design(g.profile.skin)
        option(d, "olCloset", .online(.closet(true)), Page.skis.color, selected: false, radius: 11)
        text("See all yours", CGPoint(x: d.maxX - 16, y: d.midY - 8), 13, .bold, HUD.gold, align: 1)
        let long: CGFloat = 178
        for side in (ride == 1 ? [2] : [0, 1]) as [Int] {
            let wide: CGFloat = side == 2 ? 34 : 17
            NSGraphicsContext.saveGraphicsState(); let m = NSAffineTransform(); m.translateX(by: d.minX + 14, yBy: side == 2 ? d.midY : d.midY + 10 - CGFloat(side) * 20); m.rotate(byDegrees: -90); m.concat()
            (side == 2 ? boardPicture(k, small: true) : skiPicture(k, side, small: true)).draw(in: CGRect(x: -wide / 2, y: 0, width: wide, height: long)); NSGraphicsContext.restoreGraphicsState()
        }
        text(k.name, CGPoint(x: d.minX + 14 + long + 14, y: d.midY - 9), 14, .bold)
    }
    /// Every design you own, sorted like the shop.
    private func closet(_ a: CGRect, _ g: GameState) {
        let p = g.profile, o = g.online, own = p.made.indices.map { Skin.custom + $0 }
        let tabs = Skin.shelves.enumerated().map { i, s in (s.name, s.skins.filter { p.owned.contains($0) } + (i == 0 ? own : [])) } + [("Your own", own)], list = tabs[min(o.shelf, tabs.count - 1)].1
        heading(a, a.maxY - 28, gear("Pick your skis", "Pick your board")); button(CGRect(x: a.maxX - 100, y: a.maxY - 32, width: 100, height: 36), "olDone", .closet(false), "Done", Self.go, selected: true)
        button(CGRect(x: a.maxX - 226, y: a.maxY - 32, width: 118, height: 36), "olMore", .more, "Get more", Page.skis.color)
        let tw = min((a.width - 8 * CGFloat(tabs.count - 1)) / CGFloat(tabs.count), 190)
        for (i, t) in tabs.enumerated() {
            let r = CGRect(x: a.minX + CGFloat(i) * (tw + 8), y: a.maxY - 84, width: tw, height: 40); option(r, "olShelf\(i)", .online(.shelf(i)), Page.skis.color, selected: o.shelf == i, radius: 9)
            text(t.0, CGPoint(x: r.minX + 14, y: r.midY - 8), 14, .bold); text("\(t.1.count)", CGPoint(x: r.maxX - 12, y: r.midY - 7), 12, .semibold, NSColor(white: 1, alpha: 0.85), align: 1)
        }
        let gap: CGFloat = 12, view = CGRect(x: a.minX, y: a.minY, width: a.width, height: a.height - 98), cols = 6, rows = (list.count + cols - 1) / cols, more = rows > 3, cw = (a.width - gap * CGFloat(cols - 1)) / CGFloat(cols), ch = min(view.height / (more ? 3.25 : 3) - gap, 158)
        if list.isEmpty { text("You have none of these yet.", CGPoint(x: view.midX, y: view.midY + 6), 18, .bold, align: 0.5); text("Buy or make some in the shop with the coins you earn from tricks.", CGPoint(x: view.midX, y: view.midY - 18), 13, .medium, dim, align: 0.5) }
        NSGraphicsContext.saveGraphicsState(); defer { NSGraphicsContext.restoreGraphicsState() }
        scrolls(view, rows: rows, ch, gap) { id in list.firstIndex { "olSkin\($0)" == id }.map { $0 / cols } }
        for (n, id) in list.enumerated() {
            let r = CGRect(x: a.minX + CGFloat(n % cols) * (cw + gap), y: view.maxY + scroll - CGFloat(n / cols) * (ch + gap) - ch, width: cw, height: ch); if more && !r.intersects(view) { continue }
            let k = p.design(id); option(r, "olSkin\(id)", .online(.design(id)), Page.skis.color, selected: id == p.skin, radius: 12); if more { hits[hits.count - 1].rect = r.intersection(view) }
            let room = r.height - 46, long = r.width - 20, part = Self.shown(board), w = min(long / part * (board ? 0.225 : 0.205), board ? room : room / 2 - 2)
            for side in (board ? [2] : [0, 1]) as [Int] {
                NSGraphicsContext.saveGraphicsState(); let m = NSAffineTransform(); m.translateX(by: r.minX + 10, yBy: r.maxY - 9 - room / 2 + (side == 2 ? 0 : (0.5 - CGFloat(side)) * (w + 4))); m.rotate(byDegrees: -90); m.concat()
                shopPicture(k, side).draw(in: CGRect(x: -w / 2, y: 0, width: w, height: long)); NSGraphicsContext.restoreGraphicsState()
            }
            text(k.name, CGPoint(x: r.midX, y: r.minY + 12), k.name.count > 13 ? 12 : 13, .semibold, align: 0.5); if id == p.skin { check(CGPoint(x: r.maxX - 21, y: r.maxY - 20)) }
        }
    }
    private func queue(_ r: CGRect, _ room: OnlineRoom, _ o: Online) {
        let rh: CGFloat = 34, most = 8, box = CGRect(x: r.minX, y: r.maxY - 36 - rh * CGFloat(most) - 6, width: r.width, height: 36 + rh * CGFloat(most) + 6); panel(box, 12, 0.72)
        text("Next trails", CGPoint(x: box.minX + 14, y: box.maxY - 26), 15, .bold)
        if room.queue.isEmpty { text("Nothing here yet.", CGPoint(x: box.midX, y: box.midY + 6), 15, .semibold, align: 0.5); text("Anyone can add a trail.", CGPoint(x: box.midX, y: box.midY - 14), 13, .medium, dim, align: 0.5) }
        for (n, q) in room.queue.enumerated() {
            let y = box.maxY - 36 - CGFloat(n + 1) * rh, m = Mountain.all[q.trail]
            text("\(n + 1)", CGPoint(x: box.minX + 24, y: y + 9), 14, .heavy, n == 0 ? HUD.gold : dim, align: 1); sign(m.grade, CGPoint(x: box.minX + 52, y: y + rh / 2))
            text(m.name, CGPoint(x: box.minX + 77, y: y + 15), 14, .bold); text("\(m.grade.rawValue), from \(q.by)", CGPoint(x: box.minX + 77, y: y + 2), 10.5, .medium, dim)
            guard o.isHost else { continue }
            let s: CGFloat = 26, x = box.maxX - 10 - s, by = y + (rh - s) / 2
            let cross = CGRect(x: x, y: by, width: s, height: s); option(cross, "olDrop\(q.n)", .online(.drop(q.n)), Self.stop, selected: false, radius: 7)
            let b = NSBezierPath(); for k in [CGFloat(-1), 1] { b.move(to: CGPoint(x: cross.midX - 5, y: cross.midY - 5 * k)); b.line(to: CGPoint(x: cross.midX + 5, y: cross.midY + 5 * k)) }; b.lineWidth = 2.5; b.lineCapStyle = .round; NSColor.white.setStroke(); b.stroke()
            if n < room.queue.count - 1 { arrow(CGRect(x: x - s - 4, y: by, width: s, height: s), "olDown\(q.n)", .move(q.n, 1), CGPoint(x: 0, y: -1), Self.sky) }
            if n > 0 { arrow(CGRect(x: x - 2 * (s + 4), y: by, width: s, height: s), "olUp\(q.n)", .move(q.n, -1), CGPoint(x: 0, y: 1), Self.sky) }
        }
        var y = box.minY - 8 - 40
        if room.queue.count < most { button(CGRect(x: r.minX, y: y, width: r.width, height: 40), "olAdd", .adder(true), "Add a trail", Page.trails.color) } else { text("The list is full", CGPoint(x: r.midX, y: y + 12), 14, .semibold, dim, align: 0.5) }
        y -= 8 + 54; let b = CGRect(x: r.minX, y: y, width: r.width, height: 54)
        if let q = room.race {
            panel(b, 12, 0.72); text("Race under way on \(Mountain.all[q.trail].name)", CGPoint(x: b.midX, y: b.midY + 1), 15, .bold, HUD.gold, align: 0.5)
            text("\(q.runs.filter(\.ended).count) of \(q.runs.count) finished. The next race starts from here.", CGPoint(x: b.midX, y: b.midY - 18), 12, .medium, dim, align: 0.5)
        } else if o.isHost {
            if let q = room.queue.first { button(b, "olStart", .start, "Start \(Mountain.all[q.trail].name)", Self.go, size: 20, selected: true) } else { panel(b, 12, 0.72); text("Add a trail to start", CGPoint(x: b.midX, y: b.midY - 10), 16, .bold, dim, align: 0.5) }
        } else { let on = o.mine?.ready ?? false; button(b, "olReady", .ready, on ? "Ready. Waiting for the host" : "I'm ready", Self.go, size: 18, selected: on) }
        let others = room.players.filter { $0.id != room.host }
        text(o.isHost && !others.isEmpty && room.race == nil ? "\(others.filter(\.ready).count) of \(others.count) others ready. " : "", CGPoint(x: r.minX, y: y - 22), 12, .semibold, HUD.green)
        text("Time and score each earn points. The most points wins the trail.", CGPoint(x: r.minX, y: y - 40), 12, .medium, dim)
    }
    private func adder(_ a: CGRect, _ g: GameState, _ room: OnlineRoom) {
        heading(a, a.maxY - 28, "Add a trail"); let o = g.online
        text("\(room.queue.count) of 8 in the list", CGPoint(x: a.maxX - 116, y: a.maxY - 22), 14, .semibold, dim, align: 1); button(CGRect(x: a.maxX - 100, y: a.maxY - 32, width: 100, height: 36), "olDone", .adder(false), "Done", Self.go, selected: true)
        let tw = (a.width - 24) / 4
        for (i, q) in Grade.allCases.enumerated() {
            let r = CGRect(x: a.minX + CGFloat(i) * (tw + 8), y: a.maxY - 84, width: tw, height: 40)
            option(r, "olGrade\(i)", .online(.grade(q)), Page.trails.color, selected: o.grade == q, radius: 9)
            sign(q, CGPoint(x: r.minX + (q == .extreme ? 26 : 20), y: r.midY)); text(q.rawValue, CGPoint(x: r.midX + (q == .extreme ? 20 : 12), y: r.midY - 8), 14, .bold, align: 0.5)
        }
        let list = Mountain.all.indices.filter { Mountain.all[$0].grade == o.grade }, gap: CGFloat = 12, cw = (a.width - 36) / 4, ch = min((a.height - 98) / 3 - gap, 158)
        for (n, i) in list.enumerated() {
            let r = CGRect(x: a.minX + CGFloat(n % 4) * (cw + gap), y: a.maxY - 98 - CGFloat(n / 4 + 1) * (ch + gap) + gap, width: cw, height: ch), k = room.queue.filter { $0.trail == i }.count
            option(r, "olTrail\(i)", .online(.add(i)), Page.trails.color, selected: k > 0, radius: 12); mountainArt(r, Mountain.all[i], g.profile.times[Mountain.all[i].name], points: g.profile.points[Mountain.all[i].name])
            if k > 0 { let t = CGRect(x: r.maxX - 84, y: r.maxY - 31, width: 74, height: 22); HUD.green.setFill(); NSBezierPath(roundedRect: t, xRadius: 11, yRadius: 11).fill()
                NSAttributedString(string: k == 1 ? "Added" : "Added \(k)x", attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .heavy), .foregroundColor: NSColor(srgbRed: 0.02, green: 0.16, blue: 0.08, alpha: 1)]).draw(at: CGPoint(x: t.minX + (k == 1 ? 18 : 9), y: t.minY + 3)) }
        }
    }
    private func lobby(_ a: CGRect, _ o: Online) {
        heading(a, a.maxY - 28, "Multiplayer"); text("Race your friends down the same trail at the same time, each on your own Mac.", CGPoint(x: a.minX, y: a.maxY - 54), 14, .semibold)
        let n = CGRect(x: a.minX, y: a.maxY - 124, width: min(a.width, 520), height: 48); option(n, "olName", .online(.name), Self.sky, selected: false, radius: 12)
        text("Your name", CGPoint(x: n.minX + 18, y: n.midY - 9), 14, .semibold, NSColor(white: 1, alpha: 0.8)); text(o.name.isEmpty ? "Choose one" : o.name, CGPoint(x: n.minX + 110, y: n.midY - 12), 19, .bold); text("Change", CGPoint(x: n.maxX - 18, y: n.midY - 8), 13, .semibold, NSColor(white: 1, alpha: 0.8), align: 1)
        let w = min((a.width - 16) / 2, 340)
        for (i, (t, s, h)) in [("Make a room", "You are the host and get a code to share", OnlineHit.make), ("Join a room", "Type in the code from your host", .join)].enumerated() {
            let r = CGRect(x: a.minX + CGFloat(i) * (w + 16), y: n.minY - 16 - 130, width: w, height: 130); option(r, "olGo\(i)", .online(h), i == 0 ? Page.online.color : Self.go, selected: false, radius: 14)
            text(t, CGPoint(x: r.midX, y: r.midY + 2), 28, .heavy, align: 0.5); text(s, CGPoint(x: r.midX, y: r.midY - 26), 13, .semibold, NSColor(white: 1, alpha: 0.88), align: 0.5)
        }
        let y = n.minY - 16 - 130 - 38
        if o.status == .joining { text("Connecting\(String(repeating: ".", count: Int(CACurrentMediaTime() * 3) % 4))", CGPoint(x: a.minX, y: y), 17, .bold, HUD.gold) } else if !o.note.isEmpty { text(o.note, CGPoint(x: a.minX, y: y), 16, .bold, HUD.loss) }
    }
    /// Who won the trail, and the scoreboard so far.
    private func resultCard(_ a: CGRect, _ r: OnlineRoom.Result, _ o: Online) {
        let m = Mountain.all[r.trail], won = r.rows.first { $0.id == r.winner }
        text(won.map { $0.id == o.me ? "You win \(m.name)!" : "\($0.name) wins \(m.name)" } ?? "Nobody won \(m.name)", CGPoint(x: a.minX, y: a.maxY - 40), 34, .heavy, won?.id == o.me ? HUD.gold : .white)
        let L = (a.width - 18) * 0.64, rh = min(40, (a.height - 170) / CGFloat(max(r.rows.count, 5))), t = CGRect(x: a.minX, y: a.maxY - 60 - 40 - rh * CGFloat(r.rows.count) - 8, width: L, height: 40 + rh * CGFloat(r.rows.count) + 8); panel(t, 14, 0.80)
        let cols = [t.minX + L * 0.55, t.minX + L * 0.82, t.maxX - 16]
        text("This trail", CGPoint(x: t.minX + 16, y: t.maxY - 28), 15, .bold); for (x, s) in zip(cols, ["Time", "Score", "Total"]) { text(s, CGPoint(x: x, y: t.maxY - 27), 13, .semibold, dim, align: 1) }
        for (n, q) in r.rows.enumerated() {
            let y = t.maxY - 40 - CGFloat(n + 1) * rh, b = y + rh / 2 - 10
            if q.id == o.me { NSColor(white: 1, alpha: 0.10).setFill(); NSBezierPath(roundedRect: CGRect(x: t.minX + 6, y: y + 1, width: t.width - 12, height: rh - 2), xRadius: 8, yRadius: 8).fill() }
            text("\(n + 1)", CGPoint(x: t.minX + 34, y: b), 17, .heavy, n == 0 ? HUD.gold : dim, align: 1); text(q.name, CGPoint(x: t.minX + 46, y: b), 17, .bold)
            for (x, v, k) in [(cols[0], q.time.map { String(format: "%d:%05.2f", Int($0) / 60, $0.truncatingRemainder(dividingBy: 60)) } ?? "No finish", q.timePoints), (cols[1], q.score.formatted(), q.scorePoints)] {
                let w = text("+\(k)", CGPoint(x: x, y: b + 1), 13, .bold, HUD.green, align: 1); text(v, CGPoint(x: x - max(w, 22) - 6, y: b), 15, .semibold, align: 1)
            }
            text("\(q.total)", CGPoint(x: cols[2], y: b - 1), 19, .heavy, align: 1)
        }
        let list = (o.room?.players ?? []).sorted { $0.points != $1.points ? $0.points > $1.points : $0.wins != $1.wins ? $0.wins > $1.wins : $0.id < $1.id }
        let s = CGRect(x: t.maxX + 18, y: t.maxY - 48 - rh * CGFloat(list.count), width: a.width - L - 18, height: 48 + rh * CGFloat(list.count)); panel(s, 14, 0.80)
        text("Scoreboard", CGPoint(x: s.minX + 16, y: s.maxY - 28), 15, .bold); text("Points", CGPoint(x: s.maxX - 16, y: s.maxY - 27), 13, .semibold, dim, align: 1)
        for (n, q) in list.enumerated() {
            let b = s.maxY - 40 - CGFloat(n + 1) * rh + rh / 2 - 10; text(q.name, CGPoint(x: s.minX + 16, y: b), 16, .bold, q.id == o.me ? HUD.gold : .white)
            text("\(q.points)", CGPoint(x: s.maxX - 16, y: b - 1), 19, .heavy, align: 1); if q.wins > 0 { text(q.wins == 1 ? "1 win" : "\(q.wins) wins", CGPoint(x: s.maxX - 62, y: b + 2), 12, .semibold, dim, align: 1) }
        }
        button(CGRect(x: a.minX, y: min(t.minY, s.minY) - 14 - 50, width: 220, height: 50), "olOn", .closeResult, "Back to the room", Self.go, size: 17, selected: true)
    }
    /// The box for typing a name or a room code.
    func typeBox(_ s: CGSize, _ g: GameState) {
        let o = g.online; guard let f = o.typing else { return }
        hits = []; NSColor(white: 0, alpha: 0.55).setFill(); CGRect(origin: .zero, size: s).fill(using: .sourceOver)
        let r = CGRect(x: s.width / 2 - 220, y: s.height / 2 - 120, width: 440, height: 240), code = f == .code; NSColor(srgbRed: 0.14, green: 0.19, blue: 0.29, alpha: 1).setFill(); NSBezierPath(roundedRect: r, xRadius: 18, yRadius: 18).fill()
        text(code ? "Type the room code" : "What is your name?", CGPoint(x: r.midX, y: r.maxY - 52), 24, .heavy, align: 0.5); text(code ? "5 letters and numbers, from your host" : "This is what the other players see", CGPoint(x: r.midX, y: r.maxY - 76), 13, .medium, dim, align: 0.5)
        let blink = CACurrentMediaTime().truncatingRemainder(dividingBy: 1) < 0.55, full = code ? o.typed.count == Online.codeLength : !o.typed.trimmingCharacters(in: .whitespaces).isEmpty
        if code {
            let c = Array(o.typed), w: CGFloat = 56
            for i in 0..<Online.codeLength {
                let q = CGRect(x: r.midX + (CGFloat(i) - 2.5) * (w + 10) + 5, y: r.midY - 34, width: w, height: 60), b = NSBezierPath(roundedRect: q, xRadius: 10, yRadius: 10); NSColor(white: 1, alpha: 0.10).setFill(); b.fill(); NSColor(white: 1, alpha: i == c.count ? 0.9 : 0.35).setStroke(); b.lineWidth = 2; b.stroke()
                if i < c.count { text(String(c[i]), CGPoint(x: q.midX, y: q.midY - 21), 34, .heavy, align: 0.5) } else if i == c.count && blink { NSColor.white.setFill(); CGRect(x: q.midX - 1, y: q.midY - 14, width: 2, height: 28).fill() }
            }
        } else {
            let q = CGRect(x: r.minX + 28, y: r.midY - 28, width: r.width - 56, height: 50), b = NSBezierPath(roundedRect: q, xRadius: 10, yRadius: 10); NSColor(white: 1, alpha: 0.10).setFill(); b.fill(); NSColor(white: 1, alpha: 0.5).setStroke(); b.lineWidth = 2; b.stroke()
            let w = text(o.typed, CGPoint(x: q.midX, y: q.midY - 15), 24, .bold, align: 0.5); if blink { NSColor.white.setFill(); CGRect(x: q.midX + w / 2 + 3, y: q.midY - 13, width: 2, height: 26).fill() }
        }
        let w = (r.width - 56 - 12) / 2; button(CGRect(x: r.minX + 28, y: r.minY + 22, width: w, height: 44), "olCancel", .cancelTyping, "Cancel", Self.stop, size: 17); button(CGRect(x: r.minX + 40 + w, y: r.minY + 22, width: w, height: 44), "olTyped", .typed, code ? "Join" : "OK", Self.go, size: 17, selected: full)
    }

    // MARK: race
    func raceHUD(_ s: CGSize, _ w: World, _ g: GameState) {
        let o = g.online, W = s.width, T = s.height - inset, now = CACurrentMediaTime(), left = o.goAt - now, m = Mountain.all[w.trail ?? 0]; guard let room = o.room else { return }
        // Names float over the others.
        let tx = w.tanY * Float(W / s.height)
        var taken: [CGRect] = []
        for l in o.labels.sorted(by: { length($0.p - w.eye) < length($1.p - w.eye) }) {
            let d = l.p + F3(0, 1.0, 0) - w.eye, z = dot(d, w.fwd); guard z > 1.5, let p = room.players.first(where: { $0.id == l.id }) else { continue }
            let x = CGFloat(dot(d, w.right) / z / tx), y = CGFloat(dot(d, w.up) / z / w.tanY); guard abs(x) < 1, abs(y) < 1 else { continue }
            var c = CGPoint(x: W * (x + 1) / 2, y: s.height * (y + 1) / 2); let half = CGFloat(p.name.count) * 5 + 6
            while let hit = taken.first(where: { $0.intersects(CGRect(x: c.x - half, y: c.y - 8, width: half * 2, height: 28)) }) { c.y = hit.maxY + 9 }      // names never cover each other, the nearest one lowest
            taken.append(CGRect(x: c.x - half, y: c.y - 8, width: half * 2, height: 28))
            let far = CGFloat(min(max((z - 8) / 60, 0), 1)); text(p.name, CGPoint(x: c.x, y: c.y), 16 - 4 * far, .bold, align: 0.5)
            let b = NSBezierPath(); b.move(to: CGPoint(x: c.x - 5, y: c.y - 3)); b.line(to: CGPoint(x: c.x + 5, y: c.y - 3)); b.line(to: CGPoint(x: c.x, y: c.y - 10)); b.close(); display(p.skin.left).setFill(); b.fill()
        }
        text("C  view     T  next sky     H  panels     Esc  leave", CGPoint(x: W - 24, y: T - 28), 11, .medium, dim, align: 1)
        // The clock and everyone's place.
        let time = o.finishedAt.map { $0 - o.goAt } ?? max(-left, 0), score = o.finishedAt == nil ? w.tricks.score : o.finalScore, list = o.standings(Int(max(w.along, 0)), score), rh: CGFloat = 26, lead = list.first?.along ?? 0
        let r = CGRect(x: 24, y: T - 96 - rh * CGFloat(list.count) - 8, width: 290, height: 72 + rh * CGFloat(list.count) + 8); panel(r, 14, 0.62)
        text(String(format: "%d:%05.2f", Int(time) / 60, time.truncatingRemainder(dividingBy: 60)), CGPoint(x: r.minX + 16, y: r.maxY - 46), 30, .heavy); text("Score", CGPoint(x: r.maxX - 16, y: r.maxY - 24), 11, .medium, dim, align: 1); text(score.formatted(), CGPoint(x: r.maxX - 16, y: r.maxY - 46), 18, .bold, align: 1)
        for (n, q) in list.enumerated() {
            let y = r.maxY - 64 - CGFloat(n + 1) * rh, me = q.id == o.me
            if me { NSColor(white: 1, alpha: 0.13).setFill(); NSBezierPath(roundedRect: CGRect(x: r.minX + 6, y: y, width: r.width - 12, height: rh - 2), xRadius: 7, yRadius: 7).fill() }
            text("\(n + 1)", CGPoint(x: r.minX + 28, y: y + 4), 14, .heavy, n == 0 ? HUD.gold : dim, align: 1); text(q.name, CGPoint(x: r.minX + 38, y: y + 4), 14, .bold)
            text(q.time.map(HUD.clock) ?? (q.ended ? "Out" : n == 0 ? "\(q.along) m" : lead - q.along < 1 ? "level" : "-\(lead - q.along) m"), CGPoint(x: r.minX + 206, y: y + 4), 13, .semibold, q.time != nil ? HUD.green : .white, align: 1); text(q.score.formatted(), CGPoint(x: r.maxX - 14, y: y + 4), 13, .semibold, dim, align: 1)
        }
        // How far down everyone is, along the bottom.
        let bar = CGRect(x: W / 2 - 220, y: 40, width: 440, height: 6), end = Double(max(m.length, 1)); NSColor(white: 0, alpha: 0.45).setFill(); NSBezierPath(roundedRect: bar.insetBy(dx: -3, dy: -3), xRadius: 6, yRadius: 6).fill(); NSColor(white: 1, alpha: 0.5).setFill(); NSBezierPath(roundedRect: bar, xRadius: 3, yRadius: 3).fill()
        for q in list.reversed().sorted(by: { a, _ in a.id != o.me }) { guard let p = room.players.first(where: { $0.id == q.id }) else { continue }
            let k: CGFloat = q.id == o.me ? 9 : 6, c = CGPoint(x: bar.minX + bar.width * CGFloat(q.time != nil ? 1 : min(Double(q.along) / end, 1)), y: bar.midY), b = NSBezierPath(ovalIn: CGRect(x: c.x - k, y: c.y - k, width: 2 * k, height: 2 * k)); display(p.skin.left).setFill(); b.fill(); NSColor.white.setStroke(); b.lineWidth = 2; b.stroke() }
        let C = CGPoint(x: W / 2, y: s.height * 0.62)
        if left > 0 {
            sign(m.grade, CGPoint(x: C.x, y: T - 58)); text(m.name, CGPoint(x: C.x, y: T - 106), 32, .bold, align: 0.5); text(m.grade.rawValue, CGPoint(x: C.x, y: T - 128), 15, .semibold, align: 0.5)
            let n = Int(left.rounded(.up)), f = CGFloat(left - left.rounded(.down)); text("\(n)", CGPoint(x: C.x, y: C.y - 60), n <= 3 ? 110 + 30 * f : 72, .black, n <= 3 ? HUD.gold : .white, align: 0.5); if n > 3 { text("Put your fingers on the trackpad", CGPoint(x: C.x, y: C.y - 86), 16, .semibold, align: 0.5) }
        } else if left > -1 { text("Go!", CGPoint(x: C.x, y: C.y - 60), 110, .black, HUD.green.withAlphaComponent(CGFloat(1 + left)), align: 0.5) }
        if o.finishedAt != nil {
            let place = (list.firstIndex { $0.id == o.me } ?? 0) + 1, r = CGRect(x: W / 2 - 200, y: s.height * 0.56, width: 400, height: 120), rest = list.filter { !$0.ended && $0.id != o.me }.count; panel(r, 16, 0.80)
            text(["1st", "2nd", "3rd"].indices.contains(place - 1) ? "\(["1st", "2nd", "3rd"][place - 1]) down" : "\(place)th down", CGPoint(x: r.midX, y: r.maxY - 50), 32, .heavy, place == 1 ? HUD.gold : .white, align: 0.5)
            text(rest == 0 ? "Everyone is down" : "Waiting for \(rest) more\(o.endsAt.map { ", at most \(max(Int(($0 - now).rounded(.up)), 0)) s" } ?? "")", CGPoint(x: r.midX, y: r.minY + 38), 16, .semibold, align: 0.5); text("The winner also needs a good score", CGPoint(x: r.midX, y: r.minY + 14), 13, .medium, dim, align: 0.5)
        } else if left < 0 {
            popup(CGPoint(x: W / 2, y: T - 36), w, g); if w.motion.rail != nil && !w.motion.onRamp { balanceBar(CGPoint(x: W / 2, y: s.height * 0.24), w.motion.balance) }
            stack(CGPoint(x: 24, y: r.minY - 50), w)
        }
        if g.showPanels { pad(CGPoint(x: 24, y: 24), w.tracker, nil, Double(w.time)) }
        if now - o.quitAt < 3 { text("Press Esc again to leave the race", CGPoint(x: W / 2, y: s.height * 0.40), 22, .bold, HUD.loss, align: 0.5) }
    }
}
