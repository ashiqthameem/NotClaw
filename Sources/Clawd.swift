import SwiftUI

/// What Clawd is up to, most important first.
enum Activity: Equatable { case needsYou, working, dancing, idle }

/// Clawd at his laptop: steady typing, eyes on the screen, and a quick blink every few seconds.
struct WorkingView: View {
    var scale: CGFloat
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15, paused: still)) { tl in
            let t = still ? 0 : tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.5)
            let frame = t < 3.36 ? Int(t / 0.14) % 6 : 6
            PoseView(pose: Pose(clip: "work", frame: frame), scale: scale)
        }
    }
}

/// Clawd waving his arms because Claude is waiting for an answer.
struct WaitingView: View {
    var scale: CGFloat
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.8)
            let p = t.truncatingRemainder(dividingBy: 0.4) / 0.4
            PoseView(pose: still || t < 0.8 ? Pose(frame: 4, lift: still ? 0 : 3 * scale * CGFloat(sin(p * .pi))) : Pose(frame: 0), scale: scale)
        }
    }
}

enum Move: CaseIterable {
    case stroll, hop, headstand, hero, nap, fish, peekaboo, magic
    var length: Double {
        switch self {
        case .stroll: return 3.4; case .hop: return 1.8; case .headstand: return 3.4; case .hero: return 2.9
        case .nap: return 4.6; case .fish: return 4.6; case .peekaboo: return 3.2; case .magic: return 2.0
        }
    }
    /// Calm things he settles into for a while; the rest are quick bits in between.
    var settled: ClosedRange<Double>? {
        switch self { case .nap: return 30...55; case .fish: return 28...50; case .headstand: return 9...14; default: return nil }
    }
    var travels: Bool { [.stroll, .hop, .hero, .magic].contains(self) }
}

/// A shuffled run of idle moves. It never plays the same one twice in a row.
struct Routine {
    struct Step { var move: Move, start: Double, from: CGFloat, to: CGFloat, held: Double? = nil; var length: Double { held ?? move.length } }
    static let rest = 0.7
    var steps: [Step] = []
    static var script: [Move]?                       // set by the tour to show these, short versions, in order

    init(roams: Bool, night: Bool, count: Int = 150) {
        if let list = Self.script {
            var t = 0.35, x: CGFloat = roams ? 0.12 : 0
            for m in list {
                let to: CGFloat = roams && m.travels ? (x < 0.5 ? 0.85 : 0.12) : x
                steps.append(Step(move: m, start: t, from: x, to: to)); t += m.length + Self.rest; x = to
            }
            return
        }
        // On the progress bar there is no room to roam, so only moves done on the spot are used.
        var bag: [Move] = roams ? [.stroll, .hop, .headstand, .fish, .fish, .fish, .peekaboo, .magic, .nap, .nap, .nap, .hero] : [.headstand, .nap, .nap, .fish, .fish]
        if night { bag += [.nap, .nap, .nap] }
        var t = 0.35, x: CGFloat = roams ? 0.12 : 0, last: Move?
        for _ in 0..<count {
            let m = bag.filter { $0 != last }.randomElement()!
            var to = x
            if roams, m.travels { repeat { to = .random(in: 0...1) } while abs(to - x) < 0.3 }
            let s = Step(move: m, start: t, from: x, to: to, held: m.settled.map { .random(in: $0) })
            steps.append(s)
            t += s.length + Self.rest; x = to; last = m
        }
    }

    /// Pose and stage position (0...1) at a time, in seconds since the routine began.
    func at(_ time: Double) -> (Pose, CGFloat) {
        let end = steps.last!.start + steps.last!.length + Self.rest
        let t = time.truncatingRemainder(dividingBy: end)
        guard let s = steps.last(where: { $0.start <= t }) else { return (Pose(), steps[0].from) }
        let u = t - s.start
        if u >= s.length { return (Pose(frame: u - s.length > 0.3 && u - s.length < 0.42 ? 8 : 0), s.to) }
        return Self.pose(s, u)
    }

    /// The long version: settle in, stay a good while with small signs of life, then finish the way the short one does.
    private static func settled(_ s: Step, _ u: Double) -> Pose? {
        let L = s.length, base = s.move.length
        guard L > base + 1 else { return nil }
        switch s.move {
        case .nap:
            guard u > 0.6, u < L - 0.7 else { return nil }
            let v = u - 0.6, c = v.truncatingRemainder(dividingBy: 4.2)                    // slow breaths, a Z now and then
            return Pose(clip: "nap", frame: c < 2 ? 1 : c < 2.9 ? 2 : c < 3.8 ? 3 : 1, sy: 1 + 0.035 * CGFloat(sin(v * 1.5)))
        case .fish:
            guard u < L - 2.2 else { return nil }
            let c = u.truncatingRemainder(dividingBy: 12), blink = u.truncatingRemainder(dividingBy: 3.7)
            if c > 10, c < 10.6, u < L - 4 { return Pose(clip: "fish", frame: Int((c - 10) / 0.15) % 2 == 0 ? 2 : 3) }     // a bite, but it gets away
            return Pose(clip: "fish", frame: blink > 3.5 ? 1 : 0)
        case .headstand:
            guard u > 0.6, u < L - 0.3 else { return nil }
            let c = (u - 0.6).truncatingRemainder(dividingBy: 3)                           // holds it, wobbles, steadies himself
            return Pose(clip: "headstand", frame: c < 2 ? 1 : Int(c / 0.17) % 2 == 0 ? 2 : 3)
        default: return nil
        }
    }

    static func pose(_ s: Step, _ time: Double) -> (Pose, CGFloat) {
        if let p = settled(s, time) { return (p, s.from) }
        let left = s.to < s.from, L = s.move.length
        let u = s.length > L + 1 && time > 1 ? time - (s.length - L) : time, p = u / L
        func between(_ q: Double) -> CGFloat { s.from + (s.to - s.from) * CGFloat(min(max(q, 0), 1)) }
        func pick(_ frames: [(Double, Int)]) -> Int { frames.last { $0.0 <= u }?.1 ?? frames[0].1 }
        switch s.move {
        case .stroll:
            return (Pose(clip: "walk", frame: Int(u / 0.13) % 4, flip: left), between(p))
        case .hop:
            let n = 3.0, k = (p * n).truncatingRemainder(dividingBy: 1), hop = Double(Int(p * n))
            if k < 0.2 { return (Pose(frame: 1), between(hop / n)) }
            let q = (k - 0.2) / 0.8
            return (Pose(frame: q < 0.2 ? 2 : q < 0.75 ? 3 : 4, lift: 9 * CGFloat(4 * q * (1 - q))), between((hop + q) / n))
        case .headstand:
            if u < 0.12 || u > L - 0.12 { return (Pose(frame: 1), s.from) }
            if u < 0.26 || u > L - 0.26 { return (Pose(clip: "headstand", frame: 0), s.from) }
            if u < 0.6 { return (Pose(clip: "headstand", frame: 1), s.from) }
            return (Pose(clip: "headstand", frame: Int(u / 0.17) % 2 == 0 ? 2 : 3), s.from)
        case .hero:
            if u < 0.7 { return (Pose(clip: "hero", frame: 3 + Int(u / 0.16) % 2), s.from) }
            if u > L - 0.7 { return (Pose(clip: "hero", frame: 3 + Int(u / 0.16) % 2), s.to) }
            let q = (u - 0.7) / (L - 1.4), e = q * q * (3 - 2 * q)
            return (Pose(clip: "hero", frame: Int(u / 0.08) % 3, lift: 11 * CGFloat(sin(q * .pi)), flip: left), between(e))
        case .nap:
            let f = pick([(0, 0), (0.6, 1), (1.4, 2), (2.0, 3), (2.6, 1), (3.0, 2), (3.4, 3), (3.9, 4), (4.3, 0)])
            return (Pose(clip: f == 0 && u > 4 ? "done" : "nap", frame: f, lift: f == 4 ? 5 * CGFloat(sin((u - 3.9) / 0.4 * .pi)) : 0,
                         sy: (1...3).contains(f) ? 1 + 0.03 * CGFloat(sin(u * 3)) : 1), s.from)
        case .fish:
            let f = pick([(0, 0), (1.0, 1), (1.15, 0), (1.9, 1), (2.05, 0), (2.4, 2), (2.6, 3), (2.8, 2), (3.0, 3), (3.2, 2), (3.4, 4)])
            return (Pose(clip: "fish", frame: f, lift: f == 4 ? 3 * CGFloat(abs(sin((u - 3.4) * 7))) : 0), s.from)
        case .peekaboo:                                     // sinks below the edge, peeks, then pops back up
            let deep: CGFloat = -36, peek: CGFloat = -15
            func ease(_ a: CGFloat, _ b: CGFloat, _ q: Double) -> CGFloat { let e = CGFloat(min(max(q, 0), 1)); return a + (b - a) * e * e * (3 - 2 * e) }
            if u < 0.4 { return (Pose(lift: ease(0, deep, u / 0.4)), s.from) }
            if u < 1.0 { return (Pose(lift: ease(deep, peek, (u - 0.7) / 0.3)), s.from) }
            if u < 1.9 { return (Pose(clip: "walk", frame: 1, lift: peek, flip: u > 1.45), s.from) }
            if u < 2.4 { return (Pose(lift: ease(peek, deep, (u - 1.9) / 0.15)), s.from) }
            let q = (u - 2.4) / 0.5
            return q < 1 ? (Pose(frame: 6, lift: q < 0.5 ? ease(deep, 8, q * 2) : ease(8, 0, q * 2 - 1)), s.from) : (Pose(frame: 6), s.from)
        case .magic:
            if u < 0.35 { return (Pose(frame: 6), s.from) }
            if u < 0.65 { return (Pose(clip: "puff", frame: Int((u - 0.35) / 0.1)), s.from) }
            if u < 1.1 { return (Pose(clip: "none"), s.to) }
            if u < 1.4 { return (Pose(clip: "puff", frame: 2 - Int((u - 1.1) / 0.1001)), s.to) }
            return (Pose(frame: 6), s.to)
        }
    }
}

/// Makes Clawd a light switch: each click steps the keyboard light through off, low and 80%, and he squishes.
struct Poke: ViewModifier {
    var light: KeyboardLight, area: CGRect?
    @Local private var squished = false
    init(light: KeyboardLight, area: CGRect? = nil) { self.light = light; self.area = area }
    func body(content: Content) -> some View {
        content
            .scaleEffect(x: squished ? 1.18 : 1, y: squished ? 0.7 : 1, anchor: .bottom)
            .contentShape(PokeArea(area: area))
            .onTapGesture {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { light.next() }
                withAnimation(.easeOut(duration: 0.07)) { squished = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { withAnimation(.spring(response: 0.32, dampingFraction: 0.38)) { squished = false } }
            }
            .pointerStyle(.link)
            .allowsHitTesting(light.available)
            .accessibilityElement().accessibilityLabel("Clawd").accessibilityHint("Changes the keyboard light: off, low, 80 percent").accessibilityAddTraits(.isButton)
            .accessibilityAction { light.next() }
    }
}

struct PokeArea: Shape {
    var area: CGRect?
    func path(in r: CGRect) -> Path { Path(area ?? r) }
}

struct IdleView: View {
    var light: KeyboardLight
    var scale: CGFloat, travel: CGFloat              // points available to roam; 0 keeps him on the spot
    @Local private var began = Date()
    @Local private var routine: Routine
    @Environment(\.accessibilityReduceMotion) private var still

    init(light: KeyboardLight, scale: CGFloat, travel: CGFloat) {
        self.light = light; self.scale = scale; self.travel = travel
        let hour = Calendar.current.component(.hour, from: Date())
        _routine = Local(initialValue: Routine(roams: travel > 0, night: hour >= 23 || hour < 6))
    }
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { tl in
            let (raw, x) = still ? (Pose(), 0.12) : routine.at(tl.date.timeIntervalSince(began))
            var pose = raw
            let _ = (pose.lift *= scale)
            PoseView(pose: pose, scale: scale).modifier(Poke(light: light)).offset(x: x * travel)
        }
    }
}
