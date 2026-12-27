import Foundation

/// One lesson: where each finger starts and where it goes, in millimetres on the trackpad.
public struct Lesson {
    public enum Move { case hold, flick, lift, none }
    public let trick: Trick, how: String, tip: String, move: Move
    public let from: [SIMD2<Double>], to: [SIMD2<Double>]      // [left, right]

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
    /// The snowboard list has the same finger moves in the same order.
    public static let boards: [Lesson] = {
        let words: [Trick: (String, String)] = [
            .eurocarve: ("Lift one finger", "The board lies right over on its edge. Hold it for a second"),
            .powerslide: ("Twist slowly, left forward and right back, and hold", "The board goes sideways. Swap directions to face the other way"),
            .method: ("In the air, spread your fingers apart", "The board is pulled up behind you. Bring your fingers back before you land"),
            .indy: ("In the air, pinch your fingers together", "Start wide, pinch, then open again before you land"),
            .shifty: ("In the air, one finger forward, one back", "The board turns sideways and back. Bring your fingers back before you land"),
            .misty: ("In the air, flick both fingers forward and left", "A front flip and a spin at the same time"),
            .barrel: ("In the air, flick both fingers forward and right", "The board rolls over sideways, edge over edge"),
            .rodeo: ("In the air, flick both fingers back and to one side", "A backflip and a spin at the same time"),
            .cork: ("In the air, twist quickly and let go", "A tilted spin. Holding the twist makes it a Shifty"),
        ]
        return all.map { l in
            let t = l.trick.onBoard, w = words[t] ?? (l.how, l.tip)
            return Lesson(trick: t, how: w.0, tip: w.1, move: l.move, from: l.from, to: l.to)
        }
    }()
    public static func list(board: Bool) -> [Lesson] { board ? boards : all }
    private static let throwFrom2 = ((46.0, 14.0), (76.0, 14.0))
    public static func of(_ t: Trick) -> Lesson { (all + boards).first { $0.trick == t }! }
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
            case 0: demoFingers = at(Lesson.throwFrom, Lesson.throwTo, 0); if t > 0.9 && !m.airborne { next() }
            case 1:     // about 600 mm/s, leaving at the top edge
                demoFingers = at(Lesson.throwFrom, Lesson.throwTo, t / 0.11); if demoFingers[0].pos.y > 72 { demoFingers = []; id += 2; next() }
            case 2:
                demoFingers = []
                if l.move != .none && t > 0.22 { next() } else if l.move == .none && t > 0.4 && !m.airborne { stage = 6; t = 0 }
            case 3:
                demoFingers = at(l.from, l.to, (t - 0.08) / 0.14)
                if l.move == .flick { if t > 0.26 { demoFingers = []; id += 2; next() } }     // let go
                else if (t > 0.5 && m.airLeft < 0.55) || !m.airborne { next() }
            case 4 where l.move == .flick:                                                     // wait for the ring, then catch
                demoFingers = []
                if let c = cue, c.ready && c.closing > 0.985 { demoFingers = at(Self.tap, Self.tap, 0); next() } else if !m.airborne { next() }
            case 4 where l.move == .hold: demoFingers = at(l.to, l.from, t / 0.15); if t > 0.2 { next() }     // close the pose
            case 5 where l.move != .none:
                let p = l.move == .flick ? Self.tap : l.from
                demoFingers = at(p, p, 0)
                if !m.airborne { landedAt = landedAt ?? t; if t - landedAt! > 0.6 { next() } }
            default: end()
            }
        } else {
            let quick = l.move == .flick ? 0.12 : l.trick == .powerslide ? 0.6 : 0.3
            switch stage {
            case 0: demoFingers = at(l.from, l.to, 0); if t > 1 && !m.airborne { next() }
            case 1:
                demoFingers = at(l.from, l.to, l.move == .lift ? 0 : t / quick)
                if l.move == .lift { demoFingers.removeFirst() }
                if t > 1.7 { if l.move == .lift { id += 2 }; next() }
            case 2: demoFingers = at(l.to, l.from, l.move == .lift ? 1 : t / 0.4); if t > 1.2 { next() }
            default: end()
            }
        }
    }
    private func end() { demoFingers = []; if t > 0.6 { phase = .practice; t = 0 } }

    /// Call after the trick engine with whatever it just finished.
    public func saw(_ r: TrickResult?) {
        guard phase == .practice, let r else { return }
        if r.tricks.contains(lesson.trick) || (lesson.trick == .jump && r.tricks.contains { $0.inAir }) {
            wins += 1; say(wins >= Self.needed ? "" : "Nice! Once more")
            if wins >= Self.needed { phase = .done }
        } else if r.wipeout { say(lesson.move == .hold ? "Bring your fingers back before you land" : "Missed the catch. Tap both fingers when the ring turns green") }
        else if lesson.trick.inAir && r.tricks.contains(where: { $0.inAir }) {
            say(r.tricks == [.jump] ? "Good air. Now add the second move" : "That was a \(r.title). Follow the dotted lines")
        }
    }
    private func say(_ s: String) { message = s; messageAge = 0 }
}
