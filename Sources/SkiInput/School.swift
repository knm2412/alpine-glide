import Foundation

/// One lesson: where each finger starts and where it goes, in millimetres on the trackpad.
public struct Lesson {
    public enum Move { case hold, flick, lift, liftBack, none; public var lifts: Int? { self == .lift ? 0 : self == .liftBack ? 1 : nil } }
    public let trick: Trick, how: String, tip: String, move: Move
    public let from: [SIMD2<Double>], to: [SIMD2<Double>]      // [left, right], or [front, back] on a snowboard
    public var board = false

    /// The throw that starts every air trick. It ends past the top edge on purpose.
    public static let throwFrom: [SIMD2<Double>] = [.init(46, 14), .init(76, 14)], throwTo: [SIMD2<Double>] = [.init(46, 80), .init(76, 80)]

    public static let all: [Lesson] = {
        func l(_ t: Trick, _ m: Move, _ a: (Double, Double), _ b: (Double, Double), _ c: (Double, Double), _ d: (Double, Double), _ how: String, _ tip: String) -> Lesson {
            Lesson(trick: t, how: how, tip: tip, move: m, from: [.init(a.0, a.1), .init(b.0, b.1)], to: [.init(c.0, c.1), .init(d.0, d.1)])
        }
        return [
            l(.oneSki, .lift, (46, 37), (76, 37), (46, 37), (76, 37), "Lift one finger", "Keep it up for a second, then put it back"),
            l(.tailPress, .hold, (46, 48), (76, 48), (46, 24), (76, 24), "Pull both fingers back and hold", "Hold for a second, then slide forward again"),
            l(.nosePress, .hold, (46, 26), (76, 26), (46, 50), (76, 50), "Slide both fingers forward and hold", "Hold for a second, then slide back again"),
            l(.butter, .flick, (46, 37), (76, 37), (46, 57), (76, 17), "Twist quickly: left forward, right back", "One quick twist. Swap directions to spin left"),
            l(.powerslide, .hold, (46, 37), (76, 37), (46, 54), (76, 20), "Twist slowly, left forward and right back, and hold", "Hold for a second. Swap directions to slide left"),
            l(.jump, .none, throwFrom2.0, throwFrom2.1, throwFrom2.0, throwFrom2.1, "Throw both fingers forward and off", "Faster throws go higher"),
            l(.spin, .flick, (40, 37), (70, 37), (62, 37), (92, 37), "In the air, swipe both fingers sideways", "Swipe harder and catch later for a 720"),
            l(.backflip, .flick, (46, 50), (76, 50), (46, 26), (76, 26), "In the air, pull both fingers back", "Pull harder and catch later for a double"),
            l(.frontflip, .flick, (46, 24), (76, 24), (46, 48), (76, 48), "In the air, push both fingers forward", "Swipe, let go, then catch"),
            l(.spread, .hold, (48, 37), (74, 37), (32, 37), (90, 37), "In the air, spread your fingers apart", "Hold it, then bring your fingers back before you land"),
            l(.cross, .hold, (40, 37), (82, 37), (50, 37), (72, 37), "In the air, pinch your fingers together", "Start wide, pinch, then open again before you land"),
            l(.daffy, .hold, (46, 37), (76, 37), (46, 54), (76, 20), "In the air, one finger forward, one back", "Hold it, then bring your fingers back before you land"),
            l(.kickflip, .flick, (54, 26), (84, 26), (34, 48), (64, 48), "In the air, flick both fingers forward and left", "Each ski rolls over like a skateboard"),
            l(.heelflip, .flick, (36, 26), (66, 26), (56, 48), (86, 48), "In the air, flick both fingers forward and right", "A kickflip that rolls the other way"),
            l(.shoveIt, .flick, (36, 50), (66, 50), (56, 28), (86, 28), "In the air, flick both fingers back and to one side", "The skis whip around flat beneath you"),
            l(.treFlip, .flick, (46, 37), (76, 37), (46, 57), (76, 17), "In the air, twist quickly and let go", "Let go right away. Holding the twist makes it a Daffy"),
        ]
    }()
    /// Snowboard lessons, with the front finger first and the back finger second.
    public static let boards: [Lesson] = {
        func l(_ t: Trick, _ m: Move, _ a: (Double, Double), _ b: (Double, Double), _ c: (Double, Double), _ d: (Double, Double), _ how: String, _ tip: String) -> Lesson {
            Lesson(trick: t, how: how, tip: tip, move: m, from: [.init(a.0, a.1), .init(b.0, b.1)], to: [.init(c.0, c.1), .init(d.0, d.1)], board: true)
        }
        return [
            l(.powerslide, .hold, (61, 50), (61, 24), (74, 50), (48, 24), "Twist slowly: front finger right, back finger left, and hold", "The board goes sideways and brakes. Twist the other way to face the other side"),
            l(.tailPress, .lift, (61, 50), (61, 24), (61, 50), (61, 24), "Lift your front finger", "The nose comes up and you ride on the tail. Hold it for a second"),
            l(.nosePress, .liftBack, (61, 50), (61, 24), (61, 50), (61, 24), "Lift your back finger", "The tail comes up and you ride on the nose. Hold it for a second"),
            l(.butter, .flick, (61, 50), (61, 24), (77, 48), (45, 26), "Twist quickly: front finger right, back finger left", "One quick twist spins the board flat on the snow"),
            l(.eurocarve, .hold, (61, 60), (61, 34), (61, 34), (61, 8), "Pull both fingers back and hold", "The board lies right over on its edge. Lean into a turn first to pick the side"),
            l(.ollie, .none, (61, 32), (61, 6), (61, 32), (61, 6), "Throw both fingers forward and off", "Faster throws go higher"),
            l(.frontside, .flick, (74, 50), (74, 24), (48, 50), (48, 24), "In the air, swipe both fingers left", "Swipe harder and catch later for a 720"),
            l(.backside, .flick, (48, 50), (48, 24), (74, 50), (74, 24), "In the air, swipe both fingers right", "The same spin the other way round"),
            l(.wildcat, .flick, (61, 60), (61, 34), (61, 34), (61, 8), "In the air, pull both fingers back", "A backflip over the tail of the board"),
            l(.tamedog, .flick, (61, 40), (61, 14), (61, 66), (61, 40), "In the air, push both fingers forward", "A front flip over the nose of the board"),
            l(.noseGrab, .hold, (61, 46), (61, 24), (61, 63), (61, 24), "In the air, push only your front finger forward", "Hold it, then bring the finger back before you land"),
            l(.tailGrab, .hold, (61, 50), (61, 28), (61, 50), (61, 11), "In the air, pull only your back finger back", "Hold it, then bring the finger back before you land"),
            l(.method, .hold, (61, 44), (61, 30), (61, 58), (61, 16), "In the air, stretch your fingers apart", "Front finger forward, back finger back. Close them again before you land"),
            l(.indy, .hold, (61, 58), (61, 16), (61, 46), (61, 28), "In the air, squeeze your fingers together", "Start wide. Open them again before you land"),
            l(.shifty, .hold, (61, 50), (61, 24), (74, 50), (48, 24), "In the air, twist your fingers and hold", "Front finger right, back finger left. Twist back before you land"),
            l(.misty, .flick, (71, 40), (71, 14), (50, 62), (50, 36), "In the air, flick both fingers forward and left", "A front flip and a spin at the same time"),
            l(.barrel, .flick, (51, 40), (51, 14), (72, 60), (72, 34), "In the air, flick both fingers forward and right", "The board rolls over sideways, edge over edge"),
            l(.rodeo, .flick, (51, 62), (51, 36), (72, 40), (72, 14), "In the air, flick both fingers back and to one side", "A backflip and a spin at the same time"),
            l(.cork, .flick, (61, 50), (61, 24), (77, 48), (45, 26), "In the air, twist quickly and let go", "A tilted spin. Holding the twist makes it a Shifty"),
        ]
    }()
    /// Where fingers start and end a throw, and where they catch.
    public struct Hands { public let from, to, tap: [SIMD2<Double>] }
    public static func hands(board: Bool) -> Hands {
        board ? Hands(from: [.init(61, 32), .init(61, 6)], to: [.init(61, 98), .init(61, 72)], tap: [.init(61, 50), .init(61, 24)]) : Hands(from: throwFrom, to: throwTo, tap: School.tap)
    }
    public var hands: Hands { Self.hands(board: board) }
    /// How this lesson is remembered once learned.
    public var key: String { (board ? "board-" : "") + trick.rawValue }
    public static func list(board: Bool) -> [Lesson] { board ? boards : all }
    private static let throwFrom2 = ((46.0, 14.0), (76.0, 14.0))
    public static func of(_ t: Trick, board: Bool = false) -> Lesson { (board ? boards : all).first { $0.trick == t }! }
}

/// Runs a lesson: a demo with scripted fingers, then the player's turn.
public final class School {
    public enum Phase { case demo, practice, done }
    public static let needed = 2
    public let lesson: Lesson
    public private(set) var phase = Phase.demo, wins = 0, message = ""
    /// True when the finger path to show is the throw rather than the trick itself.
    public private(set) var showThrow: Bool
    /// The trick is under way and now needs catching.
    public private(set) var showCatch = false
    public private(set) var demoFingers: [Finger] = []
    public static let tap: [SIMD2<Double>] = [.init(46, 37), .init(76, 37)]

    private var t = 0.0, stage = 0, id = 100, messageAge = 0.0, landedAt: Double?

    public init(_ l: Lesson) { lesson = l; showThrow = l.trick.inAir }

    public func replay() { phase = .demo; t = 0; stage = 0; id += 2; landedAt = nil; message = ""; demoFingers = [] }
    public func skipDemo() {
        guard phase == .demo else { return }
        phase = .practice; demoFingers = []; showThrow = lesson.trick.inAir; showCatch = false; message = ""
    }

    /// Call once per frame before the tracker is read. During the demo, feed `demoFingers` to it.
    public func step(_ m: SkiMotion, _ cue: CatchCue?, dt: Double) {
        showCatch = cue.map { $0.kind == .rotation || $0.ready } ?? false
        showThrow = lesson.trick.inAir && !m.airborne
        messageAge += dt; if messageAge > 2.5 { message = "" }
        guard phase == .demo else { return }
        t += dt
        let l = lesson
        func at(_ a: [SIMD2<Double>], _ b: [SIMD2<Double>], _ k: Double) -> [Finger] {
            let e = clamp(k, 0, 1); return (0..<2).map { Finger(id: id + $0, pos: a[$0] + (b[$0] - a[$0]) * e) }
        }
        func next() { stage += 1; t = 0 }
        if l.trick.inAir {
            switch stage {
            case 0: demoFingers = at(l.hands.from, l.hands.to, 0); if t > 0.9 && !m.airborne { next() }
            case 1:     // about 600 mm/s, leaving at the top edge
                demoFingers = at(l.hands.from, l.hands.to, t / 0.11); if demoFingers[0].pos.y > 72 { demoFingers = []; id += 2; next() }
            case 2:
                demoFingers = []
                if l.move != .none && t > 0.22 { next() } else if l.move == .none && t > 0.4 && !m.airborne { stage = 6; t = 0 }
            case 3:
                demoFingers = at(l.from, l.to, (t - 0.08) / 0.14)
                if l.move == .flick { if t > 0.26 { demoFingers = []; id += 2; next() } }     // let go
                else if (t > 0.5 && m.airLeft < 0.55) || !m.airborne { next() }
            case 4 where l.move == .flick:                                                     // wait for the ring, then catch
                demoFingers = []
                if let c = cue, c.ready && c.closing > 0.985 { demoFingers = at(l.hands.tap, l.hands.tap, 0); next() } else if !m.airborne { next() }
            case 4 where l.move == .hold: demoFingers = at(l.to, l.from, t / 0.15); if t > 0.2 { next() }     // close the pose
            case 5 where l.move != .none:
                let p = l.move == .flick ? l.hands.tap : l.from
                demoFingers = at(p, p, 0)
                if !m.airborne { landedAt = landedAt ?? t; if t - landedAt! > 0.6 { next() } }
            default: end()
            }
        } else {
            let quick = l.move == .flick ? 0.12 : l.trick == .powerslide ? 0.6 : 0.3
            switch stage {
            case 0: demoFingers = at(l.from, l.to, 0); if t > 1 && !m.airborne { next() }
            case 1:
                demoFingers = at(l.from, l.to, l.move.lifts != nil ? 0 : t / quick)
                if let k = l.move.lifts { demoFingers.remove(at: k) }
                if t > 1.7 { if l.move.lifts != nil { id += 2 }; next() }
            case 2: demoFingers = at(l.to, l.from, l.move.lifts != nil ? 1 : t / 0.4); if t > 1.2 { next() }
            default: end()
            }
        }
    }
    private func end() { demoFingers = []; if t > 0.6 { phase = .practice; t = 0 } }

    /// Call after the trick engine with whatever it just finished.
    public func saw(_ r: TrickResult?) {
        guard phase == .practice, let r else { return }
        if r.tricks.contains(lesson.trick) || (lesson.trick.isJump && r.tricks.contains { $0.inAir }) {
            wins += 1; say(wins >= Self.needed ? "" : "Nice! Once more")
            if wins >= Self.needed { phase = .done }
        } else if r.wipeout { say(lesson.move == .hold ? "Bring your fingers back before you land" : "Missed the catch. Tap both fingers when the ring turns green") }
        else if lesson.trick.inAir && r.tricks.contains(where: { $0.inAir }) {
            say(r.tricks.count == 1 && r.tricks[0].isJump ? "Good air. Now add the second move" : "That was a \(r.title). Follow the dotted lines")
        }
    }
    private func say(_ s: String) { message = s; messageAge = 0 }
}
