import AppKit
import SwiftUI

/// Poses in sprites/done: 0 stand, 1 crouch, 2 take-off, 3 apex, 4 fall, 5 land, 6 cheer, 7 stand, 8 blink.
enum Sprites {
    static let clips: [String: [CGImage]] = {
        let root = Bundle.main.resourceURL!.appendingPathComponent("sprites")
        let list = { (u: URL) in ((try? FileManager.default.contentsOfDirectory(at: u, includingPropertiesForKeys: nil)) ?? []).sorted { $0.lastPathComponent < $1.lastPathComponent } }
        return Dictionary(uniqueKeysWithValues: list(root).map { dir in
            (dir.lastPathComponent, list(dir).filter { $0.pathExtension == "png" }
                .compactMap { NSImage(contentsOf: $0)?.cgImage(forProposedRect: nil, context: nil, hints: nil) }.compactMap(enlarge))
        })
    }()
    /// Hard-edged 12x copy, so squash and stretch never blurs the pixels.
    private static func enlarge(_ i: CGImage) -> CGImage? {
        let w = i.width * 12, h = i.height * 12
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.interpolationQuality = .none
        c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h))
        return c.makeImage()
    }
}

struct Pose { var clip = "done"; var frame = 0; var lift: CGFloat = 0; var sx: CGFloat = 1; var sy: CGFloat = 1; var flip = false }

enum Choreography {
    static let drop = 0.16, land = 0.50, jump = 0.74, jumpEnd = 1.24
    static let landings = [land, jumpEnd]
    static let burst = 0.96, bubble = 1.18, exitLength = 0.5

    static func pose(_ kind: ClaudeAlert.Kind, t: Double, exit: Double?) -> Pose {
        if let e = exit {                                   // crouch, then leap back up into the notch
            if e < 0.14 { return Pose(frame: 1) }
            let p = min((e - 0.14) / 0.3, 1)
            return Pose(frame: p < 0.4 ? 2 : 3, lift: 150 * CGFloat(1 - pow(1 - p, 2)), sx: 0.95, sy: 1.06)
        }
        if t < drop { return Pose(frame: 4, lift: 150) }
        if t < land {                                       // falls out of the notch, accelerating
            let p = (t - drop) / (land - drop)
            return Pose(frame: 4, lift: 130 * CGFloat(1 - p * p), sx: 0.94, sy: 1.08)
        }
        if t < land + 0.09 { return Pose(frame: 5, sx: 1.16, sy: 0.78) }
        if t < jump { return Pose(frame: 1, sx: 1.04, sy: 0.95) }
        if t < jumpEnd {
            let p = (t - jump) / (jumpEnd - jump)
            let lift = 26 * CGFloat(4 * p * (1 - p))
            return Pose(frame: p < 0.22 ? 2 : p < 0.72 ? 3 : 4, lift: lift, sx: 0.97, sy: 1.04)
        }
        if t < jumpEnd + 0.09 { return Pose(frame: 5, sx: 1.14, sy: 0.8) }
        if t < jumpEnd + 0.17 { return Pose(frame: 1) }
        let u = t - jumpEnd - 0.17
        if kind == .done, u < 1.6 {                         // three happy little hops
            let p = u.truncatingRemainder(dividingBy: 0.4) / 0.4
            return u < 1.2 ? Pose(frame: 6, lift: 9 * CGFloat(4 * p * (1 - p))) : Pose(frame: 6)
        }
        if kind == .input {                                 // keeps hopping for attention, with rests between
            let c = u.truncatingRemainder(dividingBy: 2.0)
            if c < 0.8 {
                let p = c.truncatingRemainder(dividingBy: 0.4) / 0.4
                return Pose(frame: 4, lift: 10 * CGFloat(4 * p * (1 - p)))
            }
        }
        let b = t.truncatingRemainder(dividingBy: 2.3)
        return Pose(frame: b < 0.12 ? 8 : 0, sy: 1 + 0.015 * CGFloat(sin(t * 3)))
    }
}

struct MascotView: View {
    var alert: ClaudeAlert
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.animation) { tl in
            let pose = still ? Pose(frame: alert.kind == .done ? 6 : 4)
                : Choreography.pose(alert.kind, t: tl.date.timeIntervalSince(alert.start), exit: alert.exit.map { tl.date.timeIntervalSince($0) })
            PoseView(pose: pose)
        }
    }
}

/// Dances while music plays, dozes with closed eyes when it is paused. The beat is made up, not read from the audio.
struct DancerView: View {
    var playing: Bool, scale: CGFloat
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !playing || still)) { tl in
            let (pose, sway) = playing && !still ? Self.dance(tl.date.timeIntervalSinceReferenceDate) : (Pose(frame: playing ? 0 : 8), 0)
            PoseView(pose: Pose(frame: pose.frame, lift: pose.lift * scale, sx: pose.sx, sy: pose.sy), scale: scale)
                .offset(x: sway * scale)
        }
    }
    /// Sixteen half-beats: groove left and right, then two arms-up hops.
    static func dance(_ time: Double) -> (Pose, CGFloat) {
        let half = 0.25, step = Int(time / half) % 16, p = (time / half).truncatingRemainder(dividingBy: 1)
        let side: CGFloat = (step / 2) % 2 == 0 ? -1.5 : 1.5
        let ease = CGFloat(sin(p * .pi / 2))
        if step < 12 {
            let sway = step % 2 == 0 ? -side + 2 * side * ease : side
            return step % 2 == 0 ? (Pose(frame: 0, lift: 1.2 * CGFloat(sin(p * .pi))), sway) : (Pose(frame: 1, sx: 1.03, sy: 0.97), sway)
        }
        return step % 2 == 0 ? (Pose(frame: 6, lift: 2.5 * CGFloat(sin(p * .pi))), 0) : (Pose(frame: 1), 0)
    }
}

/// 32x32 pixel sprite drawn at 3 pt per pixel, with its feet on the bottom edge.
struct PoseView: View {
    var pose: Pose
    var scale: CGFloat = 3
    var body: some View {
        let images = Sprites.clips[pose.clip] ?? []
        let image = images.indices.contains(pose.frame) ? images[pose.frame] : nil
        Group {
            if let image { Image(decorative: image, scale: 1).resizable().interpolation(.high) } else { Color.clear }
        }
        .frame(width: 32 * scale * CGFloat(image?.width ?? 1) / CGFloat(image?.height ?? 1), height: 32 * scale)
        .scaleEffect(x: pose.flip ? -1 : 1)
        .offset(y: 3 * scale)                               // 3 empty rows under the feet
        .scaleEffect(x: pose.sx, y: pose.sy, anchor: .bottom)
        .offset(y: -pose.lift)
        .frame(width: 32 * scale, height: 29 * scale, alignment: .bottom)
    }
}

/// Square pixel confetti. Drawn over the island and free to spill out onto the desktop.
struct Confetti: View {
    var start: Date
    var origin: CGPoint
    private static let colors: [Color] = [Color(red: 0.87, green: 0.47, blue: 0.36), Color(red: 1, green: 0.78, blue: 0.3),
        Color(red: 0.36, green: 0.78, blue: 0.7), Color(red: 0.96, green: 0.93, blue: 0.87), Color(red: 0.55, green: 0.6, blue: 1)]
    private func r(_ i: Int, _ k: Int) -> Double {
        let v = sin(Double(i) * 127.1 + Double(k) * 311.7) * 43758.5453
        return v - v.rounded(.down)
    }
    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, _ in
                let t = tl.date.timeIntervalSince(start) - Choreography.burst
                guard t > 0, t < 2.4 else { return }
                for i in 0..<64 {
                    let angle = -Double.pi / 2 + (r(i, 1) - 0.5) * 2.5
                    let speed = 130 + 230 * r(i, 2), drag = 2.2
                    let travel = (1 - exp(-drag * t)) / drag
                    let x = origin.x + cos(angle) * speed * travel + sin(t * 5 + r(i, 3) * 6) * 5
                    let y = origin.y + sin(angle) * speed * travel + 105 * t * t
                    let s = r(i, 4) > 0.6 ? 6.0 : 4.0
                    let flip = abs(cos(t * (5 + 6 * r(i, 5)) + r(i, 6) * 6))
                    ctx.opacity = min(1, max(0, (1.5 + 0.8 * r(i, 7) - t) / 0.4))
                    ctx.fill(Path(CGRect(x: x.rounded(), y: y.rounded(), width: s, height: max(1.5, s * flip))), with: .color(Self.colors[i % Self.colors.count]))
                }
            }
        }
        .allowsHitTesting(false)
    }
}
