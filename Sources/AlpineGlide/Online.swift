import AppKit
import simd
import SkiInput

/// The kinds of skis and boards to pick from in a multiplayer room. Every one has the same number of bars in total, so none is simply better.
struct RideType {
    var name: String, note: String, speed: Int, turning: Int, brakes: Int, tricks: Int
    static let all = [
        RideType(name: "All-Mountain", note: "A bit of everything", speed: 6, turning: 5, brakes: 5, tricks: 4),
        RideType(name: "Racer", note: "Fast in a straight line", speed: 8, turning: 4, brakes: 5, tricks: 3),
        RideType(name: "Twin Tip", note: "Made for tricks", speed: 5, turning: 5, brakes: 3, tricks: 7),
        RideType(name: "All-Mountain", note: "A bit of everything", speed: 5, turning: 6, brakes: 4, tricks: 5),
        RideType(name: "Carver", note: "Quick from turn to turn", speed: 6, turning: 8, brakes: 4, tricks: 2),
        RideType(name: "Freestyle", note: "Made for tricks", speed: 4, turning: 5, brakes: 3, tricks: 8),
    ]
    var bars: [(name: String, value: Int)] { [("Speed", speed), ("Turning", turning), ("Brakes", brakes), ("Tricks", tricks)] }
    /// Each bar is worth a little: enough to feel, not enough to decide a race.
    var feel: SkiMotion.Feel { feel(boost: false) }
    /// With the code entered on this Mac, a race is over about 2% sooner.
    static var boost = 0.064
    func feel(boost: Bool) -> SkiMotion.Feel { .init(speed: 1 + Double(speed - 5) * 0.02 + (boost ? Self.boost : 0), turn: 1 + Double(turning - 5) * 0.04, brake: 1 + Double(brakes - 5) * 0.08) }
    var trickBonus: Double { 1 + Double(tricks - 5) * 0.06 }
}

enum OnlineHit {
    case make, join, leave, copy, name, type(Int), closet(Bool), shelf(Int), more, design(Int), ready, start
    case adder(Bool), grade(Grade), add(Int), drop(Int), move(Int, Int), closeResult, typed, cancelTyping
}

/// A room as the server describes it.
struct OnlineRoom {
    struct Player: Decodable { var id: Int, name: String, ride: Int, type: Int, left: [Float], right: [Float], pattern: Int, ready: Bool, points: Int, wins: Int, races: Int
        var skin: Skin { Skin(name: "", left: F3(left[0], left[1], left[2]), right: F3(right[0], right[1], right[2]), pattern: Float(pattern)) } }
    struct Queued: Decodable { var n: Int, trail: Int, by: String }
    struct Row: Decodable { var id: Int, name: String, time: Double?, score: Int, timePoints: Int, scorePoints: Int, total: Int }
    struct Result: Decodable { var n: Int, trail: Int, winner: Int?, rows: [Row] }
    struct Run: Decodable { var id: Int, time: Double?, score: Int, ended: Bool }
    struct Race: Decodable { var n: Int, trail: Int, wait: Double, left: Double?, runs: [Run] }
    var max = 0, host: Int?, players: [Player] = [], queue: [Queued] = [], race: Race?, result: Result?
}
/// Anything the server can say.
private struct FromServer: Decodable {
    var t: String, id: Int?, why: String?, d: [Double]?, a: Int?
    var max: Int?, host: Int?, players: [OnlineRoom.Player]?, queue: [OnlineRoom.Queued]?, race: OnlineRoom.Race?, result: OnlineRoom.Result?
}

/// The connection to a multiplayer room, and what is known about everyone in it. Used on the main thread only.
final class Online {
    static let server = "wss://alpine-glide.powder-games.workers.dev"
    static let letters = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789"), codeLength = 5       // no 0, O, 1 or I, which look alike
    enum Status { case off, joining, inRoom }
    enum Field { case name, code }
    var status = Status.off, code = "", me = 0, room: OnlineRoom?
    var note = ""                                  // why the last thing did not work
    var typing: Field?, typed = "", next: OnlineHit?      // the open text box, and what to do once a name is chosen
    var adding = false, choosing = false, shelf = 0, grade = Grade.medium, copiedAt = -10.0
    var card: OnlineRoom.Result?                   // the result on show until it is closed
    var name: String, key: String, types: [Int]    // the chosen type of skis, and of board
    // The race you are in.
    var racing = false, raceN = 0, goAt = 0.0, endsAt: Double?, sentAt = 0.0, quitAt = -10.0, finishedAt: Double?, finalScore = 0
    struct Track {
        var frames: [(t: Double, at: [SIMD3<Double>], turn: [simd_quatd])] = [], along = 0
        var late: [(at: Double, by: Double)] = [], delay = 0.16      // how old messages are when they get here, and how far behind this player is drawn
        var mid: SIMD3<Double>?, turned: [simd_quatd] = [], drift = SIMD3<Double>(), drawn = 0.0      // what was last drawn
    }
    var tracks: [Int: Track] = [:]
    var labels: [(id: Int, p: F3)] = []            // where to write the others' names

    private var socket: URLSessionWebSocketTask?, timer: Timer?, heard = 0.0, tries = 0, making = false, look: (ride: Int, skin: Skin) = (0, Skin.all[0])
    private let saves: Bool
    /// Test players do not touch the saved name.
    init(saves: Bool = true, name: String? = nil) {
        let d = UserDefaults.standard; self.saves = saves
        self.name = name ?? d.string(forKey: "onlineName") ?? ""; types = [0, 0]
        key = saves ? d.string(forKey: "onlineKey") ?? "" : ""; if key.isEmpty { key = UUID().uuidString; if saves { d.set(key, forKey: "onlineKey") } }
        if saves, let t = d.array(forKey: "onlineTypes") as? [Int], t.count == 2, t.allSatisfy({ (0..<3).contains($0) }) { types = t }
    }
    func save() { if saves { let d = UserDefaults.standard; d.set(name, forKey: "onlineName"); d.set(types, forKey: "onlineTypes") } }
    var isHost: Bool { room != nil && room!.host == me }
    var mine: OnlineRoom.Player? { room?.players.first { $0.id == me } }
    func type(_ ride: Int) -> Int { ride * 3 + types[ride] }
    static func tidy(code s: String) -> String { String(s.uppercased().filter { letters.contains($0) }.prefix(codeLength)) }

    // MARK: connection
    func make(ride: Int, skin: Skin) { tries = 0; making = true; look = (ride, skin); connect(Self.newCode()) }
    func join(_ c: String, ride: Int, skin: Skin) { making = false; look = (ride, skin); connect(c) }
    private static func newCode() -> String { String((0..<codeLength).map { _ in letters.randomElement()! }) }
    private func connect(_ c: String) {
        close(); code = c; note = ""; status = .joining; heard = CACurrentMediaTime()
        let base = UserDefaults.standard.string(forKey: "onlineServer") ?? Self.server      // -onlineServer ws://... for tests
        let s = URLSession.shared.webSocketTask(with: URL(string: "\(base)/room/\(c)")!); socket = s; s.resume(); listen(s)
        send(["t": "join", "make": making, "key": key, "name": name.isEmpty ? "Player" : name].merging(gear) { a, _ in a })
        let t = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.beat() }; RunLoop.main.add(t, forMode: .common); timer = t
    }
    /// Says hello now and then, and notices when nothing comes back.
    private func beat() {
        if CACurrentMediaTime() - heard > (status == .joining ? 12 : 20) { drop(status == .joining ? "Could not reach the server. Check your internet." : "The connection was lost. Join again to carry on."); return }
        send(["t": "ping"])
    }
    private func listen(_ s: URLSessionWebSocketTask) {
        s.receive { [weak self] r in
            let m: FromServer?
            if case .success(.string(let x)) = r { m = try? JSONDecoder().decode(FromServer.self, from: Data(x.utf8)) } else { m = nil }
            DispatchQueue.main.async {
                guard let self, s === self.socket else { return }
                if case .failure = r { self.drop(self.status == .joining ? "Could not reach the server. Check your internet." : "The connection was lost. Join again to carry on."); return }
                self.heard = CACurrentMediaTime(); if let m { self.got(m) }; if s === self.socket { self.listen(s) }
            }
        }
    }
    private func close() { timer?.invalidate(); timer = nil; socket?.cancel(with: .normalClosure, reason: nil); socket = nil }
    private func drop(_ why: String) { close(); status = .off; room = nil; note = why; adding = false; choosing = false; card = nil }
    func leave() { drop("") }
    func send(_ m: [String: Any]) { if let s = socket, let d = try? JSONSerialization.data(withJSONObject: m), let x = String(data: d, encoding: .utf8) { s.send(.string(x)) { _ in } } }

    private var gear: [String: Any] {
        func c(_ v: F3) -> [Double] { [v.x, v.y, v.z].map { (min(max(Double($0), 0), 1) * 1000).rounded() / 1000 } }
        return ["ride": look.ride, "type": type(look.ride), "left": c(look.skin.left), "right": c(look.skin.right), "pattern": Int(look.skin.pattern)]
    }
    /// Tells everyone what you are riding, if it has changed.
    func wear(ride: Int, skin: Skin) {
        guard status == .inRoom, room?.race == nil else { return }; look = (ride, skin); guard let p = mine else { return }
        let g = gear, l = g["left"] as! [Double], r = g["right"] as! [Double]
        func same(_ a: [Double], _ b: [Float]) -> Bool { zip(a, b).allSatisfy { abs($0 - Double($1)) < 0.002 } }
        if p.ride != ride || p.type != type(ride) || p.pattern != Int(skin.pattern) || !same(l, p.left) || !same(r, p.right) { send(g.merging(["t": "gear"]) { a, _ in a }) }
    }

    private func got(_ m: FromServer) {
        switch m.t {
        case "you": me = m.id ?? 0
        case "no":
            if m.why == "taken" && making && tries < 5 { tries += 1; connect(Self.newCode()); return }
            drop(m.why == "missing" ? "There is no room \(code). Check the code with your host." : m.why == "full" ? "Room \(code) is full." : m.why == "twice" ? "This Mac is already in room \(code). Wait a moment and try again." : "That did not work. Try again.")
        case "s": if let id = m.id, let d = m.d { track(id, d, m.a ?? 0, CACurrentMediaTime() - goAt) }
        case "room":
            var r = OnlineRoom(max: m.max ?? 0, host: m.host, players: (m.players ?? []).filter { $0.left.count == 3 && $0.right.count == 3 && RideType.all.indices.contains($0.type) }, queue: (m.queue ?? []).filter { Mountain.all.indices.contains($0.trail) }, race: m.race, result: m.result)
            if let q = r.race, !Mountain.all.indices.contains(q.trail) { r.race = nil }
            if let x = r.result, x.n != room?.result?.n, room != nil, Mountain.all.indices.contains(x.trail) { card = x; adding = false; choosing = false }
            endsAt = r.race?.left.map { CACurrentMediaTime() + $0 }
            room = r; status = .inRoom
        default: break
        }
    }

    // MARK: race
    /// A new race you have not been in yet.
    var waiting: OnlineRoom.Race? { room?.race.flatMap { r in r.n != raceN && r.runs.contains { $0.id == me && !$0.ended } ? r : nil } }
    func begin(_ r: OnlineRoom.Race, _ now: Double) { racing = true; raceN = r.n; goAt = now + r.wait; finishedAt = nil; sentAt = 0; quitAt = -10; finalScore = 0; tracks = [:]; labels = []; card = nil; adding = false; choosing = false; typing = nil }
    /// Where your skis are, twenty times a second.
    func tell(_ w: World, _ now: Double) {
        guard now - sentAt > 0.045, let d = packet(w, now) else { return }; sentAt = now
        send(["t": "s", "d": d, "p": max(w.tricks.score, 0), "a": min(max(Int(w.along), 0), 5000)])
    }
    func packet(_ w: World, _ now: Double) -> [Double]? {
        var d = [now - goAt]
        for m in w.skiMat.prefix(w.board ? 1 : 2) {
            let p = m.columns.3, q = simd_quatf(simd_float3x3(m.columns.0.xyz, m.columns.1.xyz, m.columns.2.xyz)).vector
            d += [Double(p.x) + w.origin.x, Double(p.y) + Snow.slope * w.origin.y, Double(p.z) + w.origin.y, Double(q.x), Double(q.y), Double(q.z), Double(q.w)]
        }
        return d.allSatisfy(\.isFinite) ? d.map { ($0 * 1000).rounded() / 1000 } : nil
    }
    func done(_ time: Double, _ score: Int, _ now: Double) { finishedAt = now; finalScore = score; send(["t": "done", "time": (time * 100).rounded() / 100, "score": max(score, 0)]) }
    /// `now` is the race time when the message came in.
    func track(_ id: Int, _ d: [Double], _ along: Int, _ now: Double) {
        guard d.count == 8 || d.count == 15 else { return }
        var k = tracks[id] ?? Track(); k.along = along
        var at: [SIMD3<Double>] = [], turn: [simd_quatd] = []
        for i in stride(from: 1, to: d.count, by: 7) {
            let q = SIMD4(d[i + 3], d[i + 4], d[i + 5], d[i + 6]); guard simd_length(q) > 0.5 else { return }
            at.append(SIMD3(d[i], d[i + 1], d[i + 2])); turn.append(simd_quatd(vector: simd_normalize(q)))
        }
        if let l = k.frames.last { if l.at.count != at.count || d[0] < l.t - 1 { k = Track(); k.along = along } else if d[0] <= l.t { return } }
        k.frames.append((d[0], at, turn)); if k.frames.count > 40 { k.frames.removeFirst() }
        k.late.append((now, now - d[0])); k.late.removeAll { $0.at < now - 4 }; tracks[id] = k
    }
    /// How fast time runs in a race: a little slower in the air, the same for everyone. The race clock itself never slows.
    static let slow = 0.75
    static func pace(_ w: World) -> Double {
        let m = w.motion
        return m.airborne && m.crash == 0 && m.rail == nil && !(w.skyCycle && Snow.moguls(m.z) > 0) ? slow : 1
    }
    /// The skis of someone else at race time `now`, in the coordinates `w` draws with. Call it once for every picture.
    /// Messages come unevenly, so each player is drawn a little behind the newest one: just far enough back for how uneven their messages have been lately.
    func pose(_ id: Int, _ now: Double, _ w: World) -> [float4x4]? {
        guard var k = tracks[id], let first = k.frames.first, let end = k.frames.last else { return nil }
        let f = k.frames, dt = min(max(now - k.drawn, 0), 0.1), need = min(max((k.late.map(\.by).max() ?? 0.1) + 0.06, 0.10), 0.60)
        k.delay = k.mid == nil ? need : k.delay + min(max(need - k.delay, -0.04 * dt), 0.5 * dt)      // falls back quickly, catches up too slowly to notice
        let t = now - k.delay
        func middle(_ i: Int) -> SIMD3<Double> { f[i].at.reduce(.zero, +) / Double(f[i].at.count) }
        func speed(_ i: Int) -> SIMD3<Double> { let a = max(i - 1, 0), b = min(i + 1, f.count - 1); return a == b ? .zero : (middle(b) - middle(a)) / max(f[b].t - f[a].t, 0.001) }
        var p: SIMD3<Double>, v: SIMD3<Double>, a = f.count - 1, b = a, u = 1.0
        if t >= end.t {      // nothing newer yet: carry on the same way for a moment
            let on = min(t - end.t, 0.3); v = speed(a); p = middle(a) + v * on; if t - end.t > 0.3 { v = .zero }
        } else if t <= first.t { a = 0; b = 0; p = middle(0); v = .zero } else {
            b = f.firstIndex { $0.t > t }!; a = b - 1; let h = f[b].t - f[a].t; u = (t - f[a].t) / h
            let u2 = u * u, u3 = u2 * u, va = speed(a), vb = speed(b)      // a smooth curve through the messages
            let c0: Double = 2 * u3 - 3 * u2 + 1, c1: Double = h * (u3 - 2 * u2 + u), c2: Double = 3 * u2 - 2 * u3, c3: Double = h * (u3 - u2)
            let near: SIMD3<Double> = middle(a) * c0 + va * c1, far: SIMD3<Double> = middle(b) * c2 + vb * c3; p = near + far; v = va + (vb - va) * u
        }
        // Moved on by the delay at their own speed, keeping their height over the snow, so that whoever is level with you looks level.
        k.drift += (v - k.drift) * (k.mid == nil ? 1 : 1 - exp(-dt * 7))
        func snow(_ q: SIMD3<Double>) -> Double { Snow.smooth(q.x, q.z) + Snow.slope * q.z }
        let ahead = min(k.delay, 0.45), to = SIMD3(p.x + k.drift.x * ahead, p.y, p.z + k.drift.z * ahead); p = SIMD3(to.x, p.y + snow(to) - snow(p), to.z)
        // Anything uneven that is left is evened out, unless they really are somewhere else.
        if let was = k.mid, simd_length(p - was) < 8 { let guess = was + v * dt; p = guess + (p - guess) * (1 - exp(-dt * 14)) }
        k.mid = p
        let turn = f[a].turn.indices.map { simd_slerp(f[a].turn[$0], f[b].turn[$0], min(u, 1)) }
        k.turned = k.turned.count == turn.count ? turn.indices.map { simd_slerp(k.turned[$0], turn[$0], 1 - exp(-dt * 20)) } : turn
        k.drawn = now; tracks[id] = k
        let ma = middle(a), mb = middle(b)
        return turn.indices.map { i in
            let sa: SIMD3<Double> = f[a].at[i] - ma, sb: SIMD3<Double> = f[b].at[i] - mb, q = k.turned[i]; var s: SIMD3<Double> = p + sa + (sb - sa) * min(u, 1)
            s.y = max(s.y, Snow.bumps(s.x, s.z) + Snow.slope * s.z + 0.03)      // on top of the snow: only your own skis cut into it here
            var m = float4x4(simd_quatf(ix: Float(q.imag.x), iy: Float(q.imag.y), iz: Float(q.imag.z), r: Float(q.real)))
            m.columns.3 = F4(Float(s.x - w.origin.x), Float(s.y - Snow.slope * w.origin.y), Float(s.z - w.origin.y), 1); return m
        }
    }
    func placeRivals(_ w: World, _ now: Double) {
        w.rivals = []; labels = []; guard racing, let r = room else { return }
        for p in r.players where p.id != me {
            guard let m = pose(p.id, now - goAt, w), m.count == (p.ride == 1 ? 1 : 2) else { continue }
            let at = m.reduce(F3()) { $0 + $1.columns.3.xyz } / Float(m.count), far = length(at - w.eye); guard far < 300, far > 1.1 else { continue }
            let k = p.skin; w.rivals.append((m, [F4(k.left, k.pattern), F4(k.right, k.pattern)])); labels.append((p.id, at))
        }
    }
    /// Everyone in the race, best first: those who are down by time, then by how far they have come.
    func standings(_ myAlong: Int, _ myScore: Int) -> [(id: Int, name: String, time: Double?, ended: Bool, along: Int, score: Int)] {
        guard let r = room, let q = r.race else { return [] }
        return q.runs.compactMap { x in r.players.first { $0.id == x.id }.map { p in
            (x.id, p.name, x.time, x.ended, x.id == me ? myAlong : tracks[x.id]?.along ?? 0, x.id == me ? myScore : x.score) } }
            .sorted { a, b in a.time != nil || b.time != nil ? (a.time ?? .infinity) < (b.time ?? .infinity) : a.ended != b.ended ? !a.ended : a.along != b.along ? a.along > b.along : a.id < b.id }
    }
}

extension World {
    /// The other players, for the renderer: those with `n` things on their feet, 2 for skis and 1 for a board.
    func rivalInsts(_ n: Int) -> [Inst] { rivals.filter { $0.mats.count == n }.flatMap { r in r.mats.indices.map { Inst(m: r.mats[$0], color: r.colors[$0]) } } }
}

// MARK: playing
extension App {
    func online(_ h: OnlineHit) {
        let o = state.online, p = state.profile
        switch h {
        case .make: if named(h) { o.make(ride: p.ride, skin: p.design(p.skin)) }
        case .join: if named(h) { o.typing = .code; o.typed = o.code; o.note = ""; hud.leaveScreen() }
        case .leave: o.leave(); o.code = ""; hud.leaveScreen()
        case .copy: NSPasteboard.general.clearContents(); NSPasteboard.general.setString(o.code, forType: .string); o.copiedAt = CACurrentMediaTime()
        case .name: o.typing = .name; o.typed = o.name; hud.leaveScreen()
        case .type(let k): o.types[p.ride] = k; o.save(); o.wear(ride: p.ride, skin: p.design(p.skin))
        case .closet(let on): o.choosing = on; o.shelf = 0; hud.scroll = 0; hud.leaveScreen()
        case .shelf(let i): o.shelf = i; hud.scroll = 0
        case .more: o.choosing = false; if state.page != .skis { choose(.page(.skis)) }
        case .design(let i): guard p.has(i) else { return }; state.profile.skin = i; applyProfile(); saveProfile(); wearOnline()
        case .ready: o.send(["t": "ready", "on": !(o.mine?.ready ?? false)])
        case .start: o.send(["t": "start"])
        case .adder(let on): o.adding = on; hud.leaveScreen()
        case .grade(let g): o.grade = g
        case .add(let i): o.send(["t": "add", "trail": i])
        case .drop(let n): o.send(["t": "drop", "n": n])
        case .move(let n, let by): o.send(["t": "move", "n": n, "by": by])
        case .closeResult: o.card = nil; hud.leaveScreen()
        case .cancelTyping: o.typing = nil; o.next = nil; hud.leaveScreen()
        case .typed: typedOnline()
        }
    }
    func wearOnline() { let p = state.profile; state.online.wear(ride: p.ride, skin: p.design(p.skin)) }
    /// Everyone needs a name first. Asks for one, then carries on with `h`.
    private func named(_ h: OnlineHit) -> Bool {
        let o = state.online; if !o.name.isEmpty { return true }
        o.typing = .name; o.typed = ""; o.next = h; hud.leaveScreen(); return false
    }
    private func typedOnline() {
        let o = state.online, p = state.profile
        switch o.typing {
        case .name:
            let n = o.typed.trimmingCharacters(in: .whitespaces); guard !n.isEmpty else { return }
            o.name = n; o.save(); o.typing = nil; hud.leaveScreen(); if o.status == .inRoom { o.send(["t": "name", "name": n]) }
            if let h = o.next { o.next = nil; online(h) }
        case .code: guard o.typed.count == Online.codeLength else { return }; o.typing = nil; hud.leaveScreen(); o.join(o.typed, ride: p.ride, skin: p.design(p.skin))
        case nil: break
        }
    }
    func typeOnline(_ e: NSEvent) {
        let o = state.online
        switch e.keyCode {
        case 53: online(.cancelTyping)
        case 36, 76: online(.typed)
        case 51: o.typed = String(o.typed.dropLast())
        default:
            let paste = e.modifierFlags.contains(.command) && e.charactersIgnoringModifiers == "v"
            guard paste || !e.modifierFlags.contains(.command), let c = paste ? NSPasteboard.general.string(forType: .string) : e.characters else { return }
            if o.typing == .code { o.typed = Online.tidy(code: o.typed + c); if o.typed.count == Online.codeLength { online(.typed) } }      // joins by itself once the code is whole
            else { o.typed = String((o.typed + c.filter { $0.isLetter || $0.isNumber || " ._'-".contains($0) }).prefix(14)) }
        }
    }
    func raceKey(_ e: NSEvent) {
        let o = state.online, now = CACurrentMediaTime()
        switch e.keyCode == 53 ? "esc" : e.charactersIgnoringModifiers?.lowercased() {
        case "esc": if now - o.quitAt < 3 { o.send(["t": "quit"]); endRace() } else { o.quitAt = now }
        case "c": world.firstPerson.toggle()
        case "t": world.nextSky()
        case "h": state.showPanels.toggle()
        default: break
        }
    }
    /// Starts, holds and ends races. True while everyone waits at the start and only the picture needs drawing.
    func raceStep(_ now: Double) -> Bool {
        let o = state.online
        if o.racing && (o.room?.race?.n != o.raceN) { endRace() }
        if !o.racing, let r = o.waiting, NSApp.isActive || isAutoplaying { enterRace(r, now) }
        guard o.racing, state.running else { return false }
        if now >= o.goAt { return false }
        _ = world.tracker.advance(to: now); o.tell(world, now); o.placeRivals(world, now); return true
    }
    private func enterRace(_ r: OnlineRoom.Race, _ now: Double) {
        let o = state.online, type = RideType.all[o.type(state.profile.ride)]
        if state.running { leave() }
        o.begin(r, now); state.editing = false; hud.leaveScreen(); ski(.trail(r.trail), lift: false)
        guard state.running else { o.racing = false; return }
        let m = world.motion; m.feel = type.feel(boost: Page.coinShop); m.jumpScale = 1; world.tricks.bonus = type.trickBonus; world.tricks.window = 0.13
        // Side by side across the start.
        let n = r.runs.count, i = r.runs.firstIndex { $0.id == o.me } ?? 0, gap = min(1.5, 9 / Double(max(n, 1)))
        m.place((m.x + (Double(i) - Double(n - 1) / 2) * gap, m.z), heading: 0, speed: m.speed)
        world.restartedAt = world.time - 1; world.menuMix = 0; world.view = world.firstPerson ? 1 : 0; world.step(world.tracker.advance(to: now), dt: 0)
    }
    func raceAfter(_ now: Double) {
        let o = state.online
        if world.finishedNow { o.done(now - o.goAt, world.tricks.score, now) }
        if o.finishedAt.map({ now - $0 < 4 }) ?? true { o.tell(world, now) }
        o.placeRivals(world, now)
    }
    /// Back to the room, with your own settings again.
    private func endRace() {
        let o = state.online; o.racing = false; world.rivals = []; o.labels = []
        world.motion.feel = nil; world.tricks.bonus = 1
        state.page = .online; leave(); applyProfile(); wearOnline()
    }
}
