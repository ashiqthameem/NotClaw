import SwiftUI
import IOKit.ps

/// Watches the charger. macOS calls back on every power change, so nothing is polled.
final class PowerWatch {
    struct State: Equatable { var plugged: Bool, percent: Int }
    private var last: State?
    private var source: CFRunLoopSource?
    private var settle: DispatchWorkItem?
    var onPlug: ((Int) -> Void)?

    static func read() -> State? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for item in list {
            guard let d = IOPSGetPowerSourceDescription(info, item)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let now = d[kIOPSCurrentCapacityKey] as? Int, let full = d[kIOPSMaxCapacityKey] as? Int, full > 0 else { continue }
            return State(plugged: d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue, percent: min(100, now * 100 / full))
        }
        return nil
    }
    /// Only going from battery to charger counts; a percentage change or unplugging doesn't.
    static func justPlugged(from old: State?, to new: State) -> Bool { old.map { !$0.plugged && new.plugged } ?? false }

    func start() {
        last = Self.read()
        let me = Unmanaged.passUnretained(self).toOpaque()
        source = IOPSNotificationCreateRunLoopSource({ p in
            guard let p else { return }
            Unmanaged<PowerWatch>.fromOpaque(p).takeUnretainedValue().changed()
        }, me)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
    }
    private func changed() {
        settle?.cancel()                                    // plugging in sends a burst of changes; wait for it to settle
        let w = DispatchWorkItem { [weak self] in
            guard let self, let now = Self.read() else { return }
            if Self.justPlugged(from: self.last, to: now) { self.onPlug?(now.percent) }
            self.last = now
        }
        settle = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: w)
    }
}

struct Charge: Equatable { var start = Date(); var percent: Int; static let length = 2.1 }

struct ChargeView: View {
    var charge: Charge, top: CGFloat
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.animation(paused: still)) { tl in
            ChargeScene(t: still ? 2 : tl.date.timeIntervalSince(charge.start), percent: charge.percent, top: top)
        }
        .accessibilityElement().accessibilityLabel("Charging, \(charge.percent) percent")
    }
}

/// Clawd floats up, soaks up green pixels, then keeps his eye lasers on the ring. He never stops: the notch
/// closes over him mid-beam, because the Mac is still charging.
struct ChargeScene: View {
    var t: Double, percent: Int, top: CGFloat
    static let rise = 0.25, aim = 0.7, fire = 1.05, hit = 1.13, full = 1.75      // the notch closes about a second after the hit
    private static let clawd = 100.0, ring = 296.0                       // centres, across a 400 pt panel
    private static let green = Color(red: 0.32, green: 0.92, blue: 0.48), pale = Color(red: 0.8, green: 1, blue: 0.85)

    private func noise(_ a: Int, _ b: Int) -> Double {
        let v = sin(Double(a) * 12.9898 + Double(b) * 78.233) * 43758.5453
        return v - v.rounded(.down)
    }
    private func smooth(_ from: Double, _ to: Double) -> Double { let p = min(max((t - from) / (to - from), 0), 1); return p * p * (3 - 2 * p) }
    private var firing: Bool { t >= Self.fire }

    /// How far off the floor he is, and how far the lasers push him back.
    private var lift: Double {
        smooth(Self.rise, Self.rise + 0.5) * (21 + 2.5 * sin((t - Self.rise) * 4.2))
    }
    private var push: Double {
        guard t >= Self.fire else { return 0 }
        return -4 * smooth(Self.fire, Self.fire + 0.1) + (Int(t / 0.045) % 2 == 0 ? 0.5 : -0.5)
    }
    private var pose: Pose {
        let kick = Int(t / 0.28) % 2                                     // legs paddle gently in the air
        if t < Self.rise + 0.08 { return Pose() }
        return Pose(clip: "power", frame: (t < Self.aim ? 0 : 2) + kick, lift: lift)
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            PoseView(pose: pose, scale: 2).offset(x: Self.clawd - 32 + push, y: -12)
            dial.offset(x: Self.ring - 35, y: -11).opacity(min(max((t - 0.1) / 0.25, 0), 1))
            Canvas { ctx, size in pull(ctx, size); lasers(ctx, size) }
        }
        .frame(width: 400, height: top + 92, alignment: .bottomLeading)
    }

    /// The battery level as a charging ring. It fills from the left, where the lasers land, and only while they do.
    private var dial: some View {
        let level = Double(percent) / 100 * smooth(Self.hit, Self.full), u = t - Self.full
        let pop = u > 0 ? 1 + 0.08 * exp(-u * 6) * cos(u * 14) : 1
        let hot = t > Self.hit
        let glow = hot ? 0.65 + 0.15 * sin(t * 6) : 0
        let run = max(0, u).truncatingRemainder(dividingBy: 0.95) / 0.95      // light still flowing round once the level is reached
        return ZStack {
            Circle().stroke(.white.opacity(0.13), lineWidth: 7)
            Circle().trim(from: 0, to: level)
                .stroke(AngularGradient(colors: [Color(red: 0.16, green: 0.72, blue: 0.4), Self.green, Self.pale], center: .center, startAngle: .zero, endAngle: .degrees(360 * max(level, 0.01))),
                        style: StrokeStyle(lineWidth: 7, lineCap: level > 0.005 ? .round : .butt))
                .rotationEffect(.degrees(180))
                .shadow(color: Self.green.opacity(glow), radius: 7)
            if u > 0 {
                Circle().trim(from: level * max(0, run - 0.16), to: level * run)
                    .stroke(.white.opacity(0.75 * sin(run * .pi)), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    .rotationEffect(.degrees(180))
            }
            VStack(spacing: 1) {
                Image(systemName: "bolt.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(Self.green.opacity(t > Self.hit ? 1 : 0.4))
                HStack(alignment: .firstTextBaseline, spacing: 0.5) {
                    Text("\(Int((level * 100).rounded()))").font(.system(size: percent == 100 ? 17 : 20, weight: .bold, design: .rounded).monospacedDigit())
                    Text("%").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.6))
                }.foregroundStyle(.white)
            }.offset(y: -1)
        }
        .padding(3.5).frame(width: 70, height: 70).scaleEffect(pop)
        .offset(x: hot ? (Int(t / 0.045) % 2 == 0 ? 0.6 : -0.2) : 0)
    }

    private func dot(_ ctx: GraphicsContext, _ x: Double, _ y: Double, _ s: Double, _ c: Color) {
        ctx.fill(Path(CGRect(x: ((x - s / 2) / 2).rounded() * 2, y: ((y - s / 2) / 2).rounded() * 2, width: s, height: s)), with: .color(c))
    }
    private func eyes(_ size: CGSize) -> [CGPoint] {
        let y = Double(size.height) - 12 - 27 - lift
        return [CGPoint(x: Self.clawd - 10 + push, y: y), CGPoint(x: Self.clawd + 14 + push, y: y)]
    }

    /// Green pixels drawn in to him while he charges up.
    private func pull(_ ctx: GraphicsContext, _ size: CGSize) {
        guard t > Self.rise else { return }
        let x = Self.clawd + 2, y = eyes(size)[0].y, strength = t < Self.fire ? 1.0 : 0.5
        for i in 0..<16 {
            let age = (t - Self.rise) * 1.9 + noise(i, 1) - 0.3, q = age.truncatingRemainder(dividingBy: 1)
            guard age > 0 else { continue }
            let a = 2 * Double.pi * noise(i, 2 + Int(age)), far = 80 * (1 - q * q) + 6
            dot(ctx, x + cos(a) * far, y + sin(a) * far * 0.55, q < 0.6 ? 4 : 2, Self.green.opacity(min(1, q * 1.6) * strength))
        }
    }

    /// One beam from each eye, landing a little apart on the ring's left edge.
    private func lasers(_ ctx: GraphicsContext, _ size: CGSize) {
        let from = eyes(size), targets = [-9.0, 9.0].map { CGPoint(x: Self.ring - 29, y: Double(size.height) - 46 - $0) }
        if t > Self.aim {                                    // glow swelling in his eyes
            let g = smooth(Self.aim, Self.fire)
            for e in from { ctx.fill(Path(ellipseIn: CGRect(x: e.x - 9, y: e.y - 9, width: 18, height: 18)),
                                     with: .radialGradient(Gradient(colors: [Self.green.opacity(0.75 * g), .clear]), center: e, startRadius: 0, endRadius: 9)) }
        }
        if firing {
            let head = min(1, (t - Self.fire) / (Self.hit - Self.fire))
            let flicker = Int(t / 0.05) % 2 == 0
            for (wide, color) in [(flicker ? 10.0 : 8.0, Self.green.opacity(0.2)), (4.0, Self.green), (2.0, Self.pale)] {
                for (e, target) in zip(from, targets) {
                    let dx = target.x - e.x
                    var path = Path(), x = (e.x / 2).rounded() * 2
                    while x < e.x + dx * head {
                        let p = (x - e.x) / dx
                        path.addRect(CGRect(x: x, y: ((e.y + (target.y - e.y) * p - wide / 2) / 2).rounded() * 2, width: 2, height: wide))
                        x += 2
                    }
                    ctx.fill(path, with: .color(color))
                }
            }
        }
        let u = t - Self.hit
        guard u > 0 else { return }
        for target in targets {                                          // white-hot spot where they land
            dot(ctx, target.x, target.y, Int(t / 0.05) % 2 == 0 ? 12 : 8, Self.green.opacity(0.5))
            dot(ctx, target.x, target.y, 4, .white)
        }
        for i in 0..<10 {                                                // sparks spitting back off the ring
            let age = u * 2.4 + noise(i, 7), n = Int(age), q = age - Double(n)
            guard age > 0.3 else { continue }
            let target = targets[i % 2], a = Double.pi * (0.62 + 0.76 * noise(i, 8 + n)), out = 34 * (1 - pow(1 - q, 2)) * (0.5 + 0.6 * noise(i, 30 + n))
            dot(ctx, target.x + cos(a) * out, target.y + sin(a) * out + 10 * q * q, q < 0.5 ? 4 : 2, (i % 3 == 0 ? Self.pale : Self.green).opacity(1 - q * q))
        }
    }
}
