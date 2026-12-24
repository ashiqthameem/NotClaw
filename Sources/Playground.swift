import SwiftUI

/// Music on, nothing to do: Clawd settles into something calm for a good while, with a short dance in between.
/// Points are where his feet go: x across the 400 pt panel, y below the bottom of the notch.
struct Playground {
    enum Act: Equatable { case dance, walk, jump(high: CGFloat), drop, swing, dangle, flipUp, stay(Move), look }
    enum Trip: CaseIterable { case fish, nap, headstand, cover, hang, bars, tiles }
    struct Step { var act: Act, start: Double, length: Double, from: CGPoint, to: CGPoint }
    struct Look {
        var pose: Pose
        var at: CGPoint
        var tilt: Double = 0
        var hanging: Bool = false
        var dancing: Bool = false
        var settled: Bool = false                     // staying put, so he can be clicked
    }

    static let bar: CGFloat = 95.5, home = CGPoint(x: 299, y: bar), grip: CGFloat = 44       // hanging puts his feet 44 pt under the bar's top
    static let cover = CGPoint(x: 58, y: 8), previous = CGPoint(x: 152, y: 55), play = CGPoint(x: 200, y: 52), next = CGPoint(x: 248, y: 55), bars = CGPoint(x: 362, y: 13)
    /// His afternoon carries on while the player is closed, so opening it finds him in the middle of something.
    static var life: (ground: Playground, began: Date)?
    /// Called when the sound icons come out: if he is sitting on the bars, he hops off now.
    static func makeRoom() {
        guard let l = life else { return }
        let u = max(0, Date().timeIntervalSince(l.began)).truncatingRemainder(dividingBy: l.ground.t)
        guard let i = l.ground.steps.lastIndex(where: { $0.start <= u }), l.ground.steps[i].from == bars || l.ground.steps[i].to == bars,
              let off = l.ground.steps[i...].first(where: { $0.from == bars && $0.to != bars }), off.start > u else { return }
        life = (l.ground, l.began.addingTimeInterval(u - off.start))
    }
    static var intro = 1.0                            // how long he dances before a scripted trip
    static var pace = 1.0                             // the demo hurries through the long parts
    private static func span(_ r: ClosedRange<Double>) -> Double { max(6, .random(in: r) * pace) }
    static let sag: CGFloat = 12

    private(set) var steps: [Step] = []
    private var t = 0.0, here = home

    init(trips: [Trip]? = nil, count: Int = 80) {
        if trips != nil { add(.dance, Self.intro) }
        var last: Trip?
        for i in 0..<(trips?.count ?? count) {
            let trip = trips?[i] ?? [Trip.fish, .fish, .fish, .nap, .nap, .cover, .hang, .bars, .headstand].filter { $0 != last }.randomElement()!
            go(trip); last = trip
            add(.dance, trips == nil ? .random(in: 5...9) : 1)
        }
    }

    private mutating func add(_ a: Act, _ length: Double, to: CGPoint? = nil) {
        steps.append(Step(act: a, start: t, length: length, from: here, to: to ?? here))
        t += length; here = to ?? here
    }
    private mutating func walk(_ x: CGFloat) { if abs(x - here.x) > 1 { add(.walk, Double(abs(x - here.x)) / 62, to: CGPoint(x: x, y: here.y)) } }
    /// `high` is how far he clears the higher of the two spots.
    private mutating func jump(_ p: CGPoint, high: CGFloat = 15) {
        let a = Self.arc(here.y, p.y, high)
        add(.jump(high: high), Self.crouch + a.up + a.down + Self.settle, to: p)
    }
    static let gravity = 820.0, crouch = 0.17, settle = 0.3
    /// Time going up and time coming down, from gravity alone.
    static func arc(_ from: CGFloat, _ to: CGFloat, _ high: CGFloat) -> (top: Double, up: Double, down: Double) {
        let top = Double(min(from, to) - high)
        return (top, sqrt(2 * (Double(from) - top) / gravity), sqrt(2 * (Double(to) - top) / gravity))
    }
    /// He must never cover the playback buttons. On the bar he only stands to the right of them (x 290 and up) or to the left (x 112);
    /// to get across he hangs underneath, or hops along the buttons' top edges.
    static let buttons = CGRect(x: 141, y: 55, width: 118, height: 23), leftSpot: CGFloat = 112
    private mutating func hangDown() { add(.drop, 0.85, to: CGPoint(x: here.x, y: Self.bar + Self.grip)); add(.dangle, 0.6) }
    private mutating func swing(_ x: CGFloat) { add(.swing, Double(abs(here.x - x)) / 52, to: CGPoint(x: x, y: here.y)) }
    private mutating func flipUp() { let a = Self.arc(here.y, Self.bar, 11); add(.flipUp, 0.2 + a.up + a.down + Self.settle, to: CGPoint(x: here.x, y: Self.bar)) }
    private mutating func upToCover() { hangDown(); swing(Self.leftSpot); flipUp(); jump(Self.cover, high: 6) }
    private mutating func homeOverTheTop() { jump(Self.previous, high: 5); jump(Self.play); jump(Self.next); jump(Self.bars, high: 8); add(.look, 0.7); jump(Self.home, high: 7) }

    private mutating func go(_ trip: Trip) {
        switch trip {
        case .hang:                                   // out along the bar, a dangle, and back
            hangDown(); swing(.random(in: 150...210)); add(.dangle, Self.span(12...20)); swing(Self.home.x); flipUp()
        case .tiles:                                  // under the bar, onto the cover, then across the tiles
            upToCover(); add(.look, 0.6); homeOverTheTop()
        case .cover:                                  // a while on the album cover
            upToCover(); add(.stay(.nap), Self.span(35...60)); add(.look, 0.4); homeOverTheTop()
        case .bars:                                   // up on the sound bars
            jump(Self.bars, high: 8); add(.look, Self.span(12...20)); jump(Self.home, high: 7)
        case .fish:
            walk(312); add(.stay(.fish), Self.span(35...65)); walk(Self.home.x)
        case .nap: add(.stay(.nap), Self.span(35...60))
        case .headstand: add(.stay(.headstand), Self.span(9...14))
        }
    }
    /// Whether his body (52 pt wide, arms included) is over the playback buttons.
    static func covers(_ l: Look) -> Bool {
        let hands: CGFloat = l.hanging ? 46 : 40
        return CGRect(x: l.at.x - 26, y: l.at.y - hands, width: 52, height: hands).intersects(buttons)
    }

    var length: Double { t }

    func at(_ time: Double) -> Look {
        let u = time.truncatingRemainder(dividingBy: t)
        var lo = 0, hi = steps.count - 1
        while lo < hi { let m = (lo + hi + 1) / 2; if steps[m].start <= u { lo = m } else { hi = m - 1 } }
        return Self.look(steps[lo], u - steps[lo].start, clock: time)
    }

    static func look(_ s: Step, _ u: Double, clock: Double) -> Look {
        let p = min(max(u / s.length, 0), 1), left = s.to.x < s.from.x
        func point(_ q: Double) -> CGPoint { CGPoint(x: s.from.x + (s.to.x - s.from.x) * q, y: s.from.y + (s.to.y - s.from.y) * q) }
        switch s.act {
        case .dance:
            var (pose, sway) = DancerView.dance(clock)
            let edge = CGFloat(min(1, min(u, s.length - u) / 0.15)); sway *= 2 * edge; pose.lift *= 2       // no jolt going in or out
            return Look(pose: pose, at: CGPoint(x: s.from.x + sway, y: s.from.y), dancing: true, settled: true)
        case .walk:
            return Look(pose: Pose(clip: "walk", frame: Int(u / 0.12) % 4, flip: left), at: point(p))
        case .look:
            let every = s.length < 2 ? 0.9 : 3.1, b = u.truncatingRemainder(dividingBy: every), blink = b > 0.42 && b < 0.54
            return Look(pose: blink ? Pose(frame: 8) : Pose(clip: "walk", frame: 1, flip: s.length < 2 ? p > 0.5 : Int(u / 3.6) % 2 == 1), at: s.from, settled: s.length > 2)
        case .stay(let m):
            var (pose, _) = Routine.pose(.init(move: m, start: 0, from: 0, to: 0, held: s.length), u); pose.lift *= s.from.y < 20 ? 0.3 : 2      // little headroom up on the cover
            return Look(pose: pose, at: s.from, settled: true)
        case .jump(let high):
            let a = arc(s.from.y, s.to.y, high), air = a.up + a.down, dx = Double(s.to.x - s.from.x)
            return leap(u, from: s.from, to: s.to, arc: a, lean: min(9, abs(dx) / air / 22) * (left ? -1 : 1), flip: left, total: air)
        case .drop:                                                              // a small hop off the bar, then he catches it
            if u < crouch { return crouching(u, s.from, flip: false) }
            let a = arc(s.from.y, s.to.y, 7), v = u - crouch
            if v < a.up { return Look(pose: Pose(clip: "jump", frame: 2), at: CGPoint(x: s.from.x, y: a.top + gravity / 2 * pow(a.up - v, 2))) }
            if v < a.up + a.down { return Look(pose: Pose(clip: "hang", frame: 5), at: CGPoint(x: s.from.x, y: a.top + gravity / 2 * pow(v - a.up, 2)), hanging: true) }
            let w = v - a.up - a.down                                            // his weight pulls down, then he bobs back
            return Look(pose: Pose(clip: "hang", frame: w < 0.25 ? 5 : 4), at: CGPoint(x: s.from.x, y: Double(s.to.y)), tilt: 4 * exp(-w * 6) * sin(w * 15), hanging: true)
        case .dangle:
            return Look(pose: Pose(clip: "hang", frame: [0, 4, 2, 4][Int(u / (s.length > 2 ? 0.45 : 0.22)) % 4]), at: s.from, hanging: true, settled: s.length > 2)
        case .swing:                                                             // one hand, then the other
            let reach = u / 0.26, k = Int(reach), q = smooth(reach - Double(k)), n = s.length / 0.26
            return Look(pose: Pose(clip: "hang", frame: k % 4, flip: left), at: point(min((Double(k) + q) / n, 1)), tilt: (left ? 3 : -3) * sin((reach - Double(k)) * .pi) * min(1, min(u, s.length - u) / 0.2), hanging: true)
        case .flipUp:                                                            // lets himself drop a touch, then swings up onto the bar
            let wind = 0.2, a = arc(s.from.y, s.to.y, 11)
            if u < wind { return Look(pose: Pose(clip: "hang", frame: 4), at: s.from, tilt: 5 * sin(u / wind * .pi), hanging: true) }
            var l = leap(u - wind + crouch, from: s.from, to: s.to, arc: a, lean: 0, flip: false, total: a.up + a.down)
            l.hanging = u - wind < 0.08
            return l
        }
    }

    private static func crouching(_ u: Double, _ at: CGPoint, flip: Bool) -> Look {
        let k = CGFloat(smooth(u / (crouch * 0.7)))
        return Look(pose: Pose(clip: "jump", frame: 0, sx: 1 + 0.06 * k, sy: 1.12 - 0.2 * k, flip: flip), at: at)
    }
    /// Crouch, a true ballistic arc, and a landing that squashes and springs back.
    private static func leap(_ u: Double, from: CGPoint, to: CGPoint, arc a: (top: Double, up: Double, down: Double), lean: Double, flip: Bool, total air: Double) -> Look {
        if u < crouch { return crouching(u, from, flip: flip) }
        let v = u - crouch
        if v < air {
            let fall = v - a.up, speed = gravity * abs(fall), stretch = CGFloat(min(0.1, speed / 3600)), q = v / air
            let frame = fall < -0.07 ? 1 : fall < 0.07 ? 2 : 3
            return Look(pose: Pose(clip: "jump", frame: frame, sx: 1 - stretch * 0.6, sy: 1 + stretch, flip: flip),
                        at: CGPoint(x: Double(from.x) + Double(to.x - from.x) * q, y: a.top + gravity / 2 * fall * fall), tilt: lean * cos(q * .pi))
        }
        let w = v - air, hard = CGFloat(min(0.2, 0.08 + gravity * a.down / 3000)), k = hard * CGFloat(exp(-w * 13) * cos(w * 24))
        return Look(pose: w < 0.15 ? Pose(clip: "jump", frame: w < 0.09 ? 4 : 0, sx: 1 + k * 0.7, sy: 1 - k, flip: flip) : Pose(clip: "walk", frame: 1, sx: 1 + k * 0.7, sy: 1 - k, flip: flip), at: to)
    }
    private static func smooth(_ x: Double) -> Double { let q = min(max(x, 0), 1); return q * q * (3 - 2 * q) }
}

struct PlaygroundView: View {
    var light: KeyboardLight, sag: (Bool) -> Void
    @Local private var moving = false                // full frame rate only while he is on the move
    private let life: (ground: Playground, began: Date) = {
        if Playground.life == nil { Playground.life = (Playground(trips: Playground.script), Date()) }
        return Playground.life!
    }()
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        if still { DancerView(playing: true, scale: 2).modifier(Poke(light: light)) }
        else {
            TimelineView(.animation(minimumInterval: moving ? nil : 1 / 30)) { tl in
                let l = life.ground.at(max(0, tl.date.timeIntervalSince(life.began)))
                PoseView(pose: l.pose, scale: 2)
                    .rotationEffect(.degrees(l.tilt), anchor: UnitPoint(x: 0.5, y: l.hanging ? 0.24 : 0.7))       // hanging, he swings from his hands
                    .modifier(Poke(light: light, area: CGRect(x: 13, y: 22, width: 38, height: 36)))     // just his body, so the controls around him still work
                    .allowsHitTesting(l.settled)                    // on the move, clicks go through him to the player
                    .offset(x: l.at.x - Playground.home.x, y: l.at.y - Playground.home.y)
                    .onChange(of: l.settled, initial: true) { _, d in moving = !d }
                    .onChange(of: l.hanging, initial: true) { _, h in sag(h) }
            }
            .onDisappear { sag(false) }
        }
    }
}
extension Playground { static var script: [Trip]? }          // set by the demo to show every trip in order
