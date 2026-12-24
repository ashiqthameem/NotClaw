import SwiftUI

/// `@State` is a macro in the newest SDK and needs full Xcode; the alias picks the plain property wrapper.
typealias Local<T> = SwiftUI.State<T>

/// The notch outline: flares into the screen edge at the top, rounded at the bottom.
struct NotchShape: Shape {
    var top: CGFloat, bottom: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(top, bottom) }
        set { top = newValue.first; bottom = newValue.second }
    }
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX - top, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.minY + top), control: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - bottom))
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX + bottom, y: r.maxY), radius: bottom)
        p.addLine(to: CGPoint(x: r.maxX - bottom, y: r.maxY))
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.maxX, y: r.maxY - bottom), radius: bottom)
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + top))
        p.addQuadCurve(to: CGPoint(x: r.maxX + top, y: r.minY), control: CGPoint(x: r.maxX, y: r.minY))
        p.closeSubpath()
        return p
    }
}

private struct Melt: ViewModifier {
    var on: Bool
    func body(content: Content) -> some View {
        content.blur(radius: on ? 10 : 0).opacity(on ? 0 : 1).scaleEffect(on ? 0.88 : 1, anchor: .top)
    }
}
/// Sizes the running scene with the panel itself, so the notch closes on it instead of cutting it off.
struct FitPanel: ViewModifier, Animatable {
    var height: CGFloat, full: CGFloat, closed: CGFloat
    var animatableData: CGFloat { get { height } set { height = newValue } }
    func body(content: Content) -> some View {
        let k = min(1, max(0.05, height / full))
        content.scaleEffect(k, anchor: .top).opacity(min(1, max(0, (k - closed / full - 0.03) / 0.12)))
            .frame(width: 1, height: 1, alignment: .top)            // takes no room, so it can't push the panel's other content
    }
}

extension AnyTransition {
    /// Content melts in slightly after the island grows, and leaves faster than it arrived.
    static var melt: AnyTransition {
        let m = AnyTransition.modifier(active: Melt(on: true), identity: Melt(on: false))
        return .asymmetric(insertion: m.animation(.smooth(duration: 0.34).delay(0.08)), removal: m.animation(.easeOut(duration: 0.13)))
    }
}

struct IslandView: View {
    @ObservedObject var model: Model
    @ObservedObject var player: NowPlaying
    var body: some View {
        let s = model.size, big = model.mode == .open || model.mode == .charge || model.mode == .alert || (model.mode == .nod && model.note != nil)
        let shape = NotchShape(top: big ? 10 : 6, bottom: big ? 30 : 11)
        ZStack(alignment: .top) {
            ZStack(alignment: .top) {
                Color.black
                Glow(model: model, player: player)
                if model.mode == .open {
                    if let t = player.visibleTrack { PlayerView(track: t, player: player, top: model.notch.height, aside: model.picking ? 62 : 34).transition(.melt) }
                    else { QuietView(model: model, top: model.notch.height).transition(.melt) }
                }
                if let c = model.charge, model.mode == .charge || model.chargeEnding {
                    ChargeView(charge: c, top: model.notch.height)
                        .modifier(FitPanel(height: s.height, full: model.notch.height + 92, closed: model.notch.height))
                        .transition(.melt).zIndex(1)
                }
                if model.mode == .nod, let n = model.nod { Group {
                        if let note = model.note { NoteView(start: n, note: note, top: model.notch.height, light: model.light).onTapGesture { model.openClaude() } }
                        else { NodView(start: n, notch: model.notch) }
                    }.transition(.melt) }
                if let a = model.alert { AlertView(alert: a, model: model).transition(.melt) }
                media
            }
            .frame(width: s.width, height: s.height)
            .clipShape(shape)
            .background(shape.fill(.black).shadow(color: .black.opacity(big ? 0.45 : 0), radius: 18, y: 8))
            .contextMenu { MenuItems(model: model) }
            if let a = model.alert, a.kind == .done {
                Confetti(start: a.start, origin: CGPoint(x: AppDelegate.canvas.width / 2 - 220 + 74, y: model.notch.height + 14))
            }
        }
        .frame(width: AppDelegate.canvas.width, height: AppDelegate.canvas.height, alignment: .top)
    }

    /// One cover and one set of bars that travel between the small and large layouts, so nothing pops.
    @ViewBuilder private var media: some View {
        let open = model.mode == .open
        if let t = player.visibleTrack, open || model.mode == .live {
            let h = model.notch.height
            ZStack(alignment: .topLeading) {
                Cover(image: player.art, radius: open ? 13 : 5)
                    .frame(width: open ? 72 : 19, height: open ? 72 : 19)
                    .scaleEffect(open && !t.playing ? 0.92 : 1)
                    .animation(.spring(response: 0.4, dampingFraction: 0.6), value: t.playing)
                    .onTapGesture { player.openSource() }
                    .offset(x: open ? 22 : 5, y: open ? h + 8 : (h - 19) / 2)
                Bars(playing: t.playing, tint: player.tint)
                    .frame(width: open ? 24 : 16, height: open ? 20 : 13)
                    .contentShape(Rectangle().inset(by: -8))
                    .onTapGesture { if open { model.togglePicker() } }
                    .pointerStyle(open ? .link : nil)
                    .accessibilityElement().accessibilityLabel("Choose where sound plays").accessibilityAddTraits(.isButton)
                    .offset(x: model.size.width - (open ? 46 : 22), y: open ? h + 12 : (h - 13) / 2)
                if open {                                    // stands on the progress bar, only while expanded
                    ZStack {
                        switch model.activity {
                        case .needsYou: WaitingView(scale: 2).modifier(Poke(light: model.light)).transition(.opacity)
                        case .working: WorkingView(scale: 2).modifier(Poke(light: model.light)).transition(.opacity)
                        case .dancing: PlaygroundView(light: model.light) { model.sag($0) }.transition(.opacity)
                        case .idle: IdleView(light: model.light, scale: 2, travel: 0).transition(.opacity)
                        }
                    }
                        .transition(.asymmetric(insertion: .scale(scale: 0.2, anchor: .bottom).combined(with: .opacity).animation(.spring(response: 0.36, dampingFraction: 0.55).delay(0.16)),
                                                removal: .opacity.animation(.easeOut(duration: 0.1))))
                        .offset(x: 267, y: h + 95.5 - 58)
                    SoundOrbit(output: model.sound, out: model.picking) { model.togglePicker(false) }
                        .frame(width: 100, height: 100).offset(x: model.size.width - 34 - 50, y: h + 22 - 50)
                        .transition(.opacity)
                }
            }
            .frame(width: model.size.width, height: model.size.height, alignment: .topLeading)
            .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.7)), removal: .opacity.animation(.easeOut(duration: 0.12))))
        }
    }
}

/// Colour behind the opened island: the album art for music, warm orange for the mascot.
/// It fades to pure black at the top so the island still blends into the physical notch.
struct Glow: View {
    @ObservedObject var model: Model
    @ObservedObject var player: NowPlaying
    @Environment(\.accessibilityReduceMotion) private var still
    private let ember = Color(red: 0.93, green: 0.42, blue: 0.24)

    var body: some View {
        let busy = model.mode == .open && model.activity == .working
        let music = model.mode == .open && player.visibleTrack != nil && !busy
        let charging = model.mode == .charge
        let warm = model.mode == .alert || (model.mode == .nod && model.note != nil) || (model.mode == .open && !music && !busy)
        let s = model.size
        TimelineView(.animation(minimumInterval: 1 / 30, paused: still || !(music || warm || busy || charging))) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            ZStack {
                if busy {
                    BusyGlow(time: still ? 1.2 : t, clawd: player.visibleTrack == nil ? 0.15 : 0.75, feet: player.visibleTrack == nil ? 12 : 32.5).transition(.opacity)
                }
                if music {
                    ZStack {
                        if let art = player.art {
                            Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
                                .frame(width: s.width, height: s.height)
                                .scaleEffect(1.5).rotationEffect(.degrees(8 * sin(t * 0.35)))
                                .offset(x: 18 * sin(t * 0.5), y: 8 * cos(t * 0.4))
                                .blur(radius: 38).saturation(1.5).opacity(0.5)
                        }
                        RadialGradient(colors: [player.tint.opacity(0.35), .clear], center: UnitPoint(x: 0.14, y: 0.75), startRadius: 0, endRadius: 210)
                    }
                    .transition(.opacity)
                }
                if charging {
                    RadialGradient(colors: [Color(red: 0.16, green: 0.75, blue: 0.4).opacity(0.5 + 0.08 * sin(t * 2.4)), Color(red: 0.1, green: 0.5, blue: 0.4).opacity(0.2), .clear],
                                   center: UnitPoint(x: 0.5, y: 1), startRadius: 0, endRadius: 280).transition(.opacity)
                }
                if warm {
                    let breath = 0.5 + 0.06 * sin(t * 1.8)
                    ZStack {
                        RadialGradient(colors: [ember.opacity(breath), ember.opacity(0.16), .clear], center: UnitPoint(x: 0.17, y: 0.95), startRadius: 0, endRadius: 250)
                        RadialGradient(colors: [Color(red: 0.75, green: 0.2, blue: 0.4).opacity(0.28), .clear], center: UnitPoint(x: 0.95, y: 1.1), startRadius: 0, endRadius: 220)
                    }
                    .transition(.opacity)
                }
            }
            .frame(width: s.width, height: s.height)
        }
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .clear, location: min(model.notch.height / max(s.height, 1), 1)),
                                     .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom))
        .allowsHitTesting(false)
    }
}

/// While Claude works: deep purple, with pixel rings spreading out from Clawd.
/// Each ring has a crisp front edge and two bright crests, then fades back towards him.
struct BusyGlow: View {
    var time: Double, clawd: CGFloat, feet: CGFloat          // where he stands: fraction across, points above the bottom
    static let cycle = 2.6
    private static let tail = 105.0

    private static func noise(_ a: Int, _ b: Int, _ c: Int) -> Double {
        let v = sin(Double(a) * 12.9898 + Double(b) * 78.233 + Double(c) * 37.719) * 43758.5453
        return v - v.rounded(.down)
    }
    /// Brightness a distance behind the ring's front edge.
    private static func crest(_ behind: Double) -> Double {
        guard behind >= 0, behind < tail else { return 0 }
        let first = exp(-pow(behind / 17, 2)), second = exp(-pow((behind - 37) / 13, 2))
        return min(1, 0.72 * first + 0.95 * second + 0.34 * (1 - behind / tail))
    }

    private func ring(_ ctx: GraphicsContext, _ size: CGSize) {
        let cell = 4.0, x = Double(size.width * clawd), y = Double(size.height - feet) - 16
        let far = max(x, Double(size.width) - x)
        let p = time.truncatingRemainder(dividingBy: Self.cycle) / Self.cycle
        let front = 14 + (far + Self.tail) * p
        let turn = min(max((front - 26) / 34, 0), 1)          // leaves him orange, purple almost at once
        let color = Color(red: 1 - 0.2 * turn, green: 0.56 + 0.16 * turn, blue: 0.4 + 0.6 * turn)
        let levels = 10
        var paths = [Path](repeating: Path(), count: levels + 1)
        for col in 0...Int(Double(size.width) / cell) {
            for row in 0...Int(Double(size.height) / cell) {
                let cx = (Double(col) + 0.5) * cell, cy = (Double(row) + 0.5) * cell
                let v = Self.crest(front - hypot(cx - x, cy - y)) * (0.78 + 0.22 * Self.noise(col, row, Int(time * 8) % 500))
                let level = Int((v * Double(levels)).rounded())
                if level > 0 { paths[level].addRect(CGRect(x: Double(col) * cell, y: Double(row) * cell, width: cell - 1, height: cell - 1)) }
            }
        }
        for l in 1...levels { ctx.fill(paths[l], with: .color(color.opacity(0.6 * Double(l) / Double(levels)))) }
    }

    /// A few tiny loose pixels thrown off as each ring leaves him.
    private func sparks(_ ctx: GraphicsContext, _ size: CGSize) {
        let x = Double(size.width * clawd), y = Double(size.height - feet) - 16, count = 9
        let since = time.truncatingRemainder(dividingBy: Self.cycle), sweep = Int(time / Self.cycle) % 1000
        for i in 0..<count {
            let r = { (k: Int) in Self.noise(i, k, sweep) }
            let angle = Double.pi * (0.96 + 1.08 * (Double(i) + 0.7 * r(1)) / Double(count))      // left side, over the top, right side
            let age = since - 0.12 * r(5), life = 0.7 + 0.35 * r(2)
            guard age > 0, age < life else { continue }
            let q = age / life, out = 1 + (0.65 + 0.45 * r(3)) * (1 - pow(1 - q, 2.5))
            let turn = min(max((age - 0.06) / 0.2, 0), 1)
            let color = Color(red: 1 - 0.1 * turn, green: 0.52 + 0.34 * turn, blue: 0.34 + 0.66 * turn)
            let s = q < 0.35 ? 3.0 : 2.0
            let at = CGRect(x: x + cos(angle) * 25 * out - s / 2, y: y + sin(angle) * 20 * out - s / 2, width: s, height: s)
            ctx.fill(Path(at), with: .color(color.opacity(1 - q * q)))
        }
    }

    var body: some View {
        ZStack {
            Color(red: 0.2, green: 0.1, blue: 0.4)
            LinearGradient(colors: [.clear, Color(red: 0.34, green: 0.17, blue: 0.62)], startPoint: clawd < 0.5 ? .trailing : .leading, endPoint: clawd < 0.5 ? .leading : .trailing)
            RadialGradient(colors: [Color(red: 0.55, green: 0.33, blue: 0.95).opacity(0.75 + 0.08 * sin(time * 1.8)), .clear],
                           center: UnitPoint(x: clawd, y: 0.72), startRadius: 0, endRadius: 110)
            Canvas { ctx, size in ring(ctx, size); sparks(ctx, size) }
        }
    }
}

struct MenuItems: View {
    @ObservedObject var model: Model
    var body: some View {
        Button("Preview “task finished”") { model.receive(.init(kind: .done, title: "Preview", message: "This is how I’ll tell you a task is finished.")) }
        Toggle("Show videos too", isOn: Binding(get: { UserDefaults.standard.bool(forKey: "showVideos") },
            set: { UserDefaults.standard.set($0, forKey: "showVideos"); model.trackChanged(); model.objectWillChange.send() }))
        Picker("Celebrate tasks longer than", selection: Binding(get: { Model.partyMinutes }, set: { Model.partyMinutes = $0; model.objectWillChange.send() })) {
            ForEach([1, 3, 5, 10, 20], id: \.self) { Text($0 == 1 ? "1 minute" : "\($0) minutes").tag($0) }
        }
        if model.light.available {
            Toggle("Pulse keyboard for big tasks", isOn: Binding(get: { model.pulses }, set: { model.pulses = $0; model.objectWillChange.send() }))
            Toggle("Adjust keyboard light automatically", isOn: Binding(get: { model.light.auto }, set: { model.light.auto = $0; model.objectWillChange.send() }))
        }
        Toggle("Open at login", isOn: Binding(get: { Login.enabled }, set: { Login.enabled = $0; model.objectWillChange.send() }))
        Divider()
        Button("Quit NotClaw") { NSApp.terminate(nil) }
    }
}

struct Cover: View {
    var image: NSImage?; var radius: CGFloat
    var body: some View {
        ZStack {
            Color(white: 0.16)
            if let image { Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fill).transition(.opacity).id(ObjectIdentifier(image)) }
            else { Image(systemName: "music.note").foregroundStyle(.white.opacity(0.5)) }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// Decorative level bars: they move while music plays and settle flat when it pauses.
struct Bars: View {
    var playing: Bool; var tint: Color
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !playing || still)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            GeometryReader { g in
                HStack(spacing: g.size.width * 0.1) {
                    ForEach(0..<5, id: \.self) { i in
                        let d = Double(i)
                        let v = 0.5 + 0.28 * sin(t * (5.1 + d * 0.9) + d * 1.7) + 0.22 * sin(t * (8.3 - d * 0.7) + d * 2.9)
                        Capsule().fill(tint).frame(height: g.size.height * (playing ? 0.2 + 0.8 * v : 0.18))
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: playing)
        }
    }
}

struct PlayerView: View {
    var track: Track
    @ObservedObject var player: NowPlaying
    var top: CGFloat, aside: CGFloat             // room kept free on the right of the title
    @Local private var scrub: Double?
    @Local private var overBar = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white).padding(.trailing, aside)
                    Text(track.artist).font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.6)).padding(.trailing, aside)
                    HStack(spacing: 14) {
                        PressButton(icon: "backward.fill", size: 15, name: "Previous") { player.send("prev") }
                        PressButton(icon: track.playing ? "pause.fill" : "play.fill", size: 21, name: track.playing ? "Pause" : "Play") { player.send("toggle") }
                        PressButton(icon: "forward.fill", size: 15, name: "Next") { player.send("next") }
                    }
                    .frame(maxWidth: .infinity)
                    .offset(x: -(72 + 14) / 2)               // centre on the panel, not on the space beside the cover
                    .padding(.top, 3)
                }
                .lineLimit(1)
                .contentTransition(.opacity)
                .animation(.smooth(duration: 0.3), value: track.title)
            }
            .padding(.leading, 72 + 14)
            .frame(height: 72)
            progress.padding(.top, 10)
        }
        .padding(.horizontal, 22)
        .padding(.top, top + 8)
    }

    private var progress: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { tl in
            let pos = scrub ?? track.position(at: tl.date)
            let f = track.duration > 0 ? pos / track.duration : 0
            HStack(spacing: 9) {
                Text(clock(pos)).frame(width: 38, alignment: .leading)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.18))
                        Capsule().fill(player.tint).frame(width: max(5, g.size.width * f))
                    }
                    .frame(height: overBar || scrub != nil ? 8 : 5)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { scrub = min(max($0.location.x / g.size.width, 0), 1) * track.duration }
                        .onEnded { _ in if let s = scrub { player.seek(to: s) }; scrub = nil })
                    .animation(.linear(duration: scrub == nil ? 0.5 : 0), value: f)
                }
                .onHover { h in withAnimation(.spring(response: 0.3, dampingFraction: 0.65)) { overBar = h } }
                Text(clock(track.duration)).frame(width: 38, alignment: .trailing)
            }
            .font(.system(size: 10.5, weight: .medium).monospacedDigit())
            .foregroundStyle(.white.opacity(0.55))
        }
        .frame(height: 16)
    }

    private func clock(_ s: Double) -> String {
        let n = Int(max(s, 0))
        return n >= 3600 ? String(format: "%d:%02d:%02d", n / 3600, n / 60 % 60, n % 60) : String(format: "%d:%02d", n / 60, n % 60)
    }
}

struct PressButton: View {
    var icon: String, size: CGFloat, name: String, action: () -> Void
    @Local private var over = false
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: size)).contentTransition(.symbolEffect(.replace.downUp))
                .foregroundStyle(.white).frame(width: 34, height: 30)
                .background(Circle().fill(.white.opacity(over ? 0.14 : 0)).frame(width: 34, height: 34))
        }
        .buttonStyle(Squish())
        .onHover { h in withAnimation(.smooth(duration: 0.15)) { over = h } }
        .accessibilityLabel(name)
    }
}
private struct Squish: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.8 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.5), value: configuration.isPressed)
    }
}

/// What got done, in a few words, in the full panel: Clawd cheers, the tick pops, then it all closes.
struct NoteView: View {
    var start: Date, note: String, top: CGFloat, light: KeyboardLight
    @Local private var ticked = false
    @Local private var shown = false
    var body: some View {
        HStack(spacing: 16) {
            TimelineView(.animation) { tl in
                let t = tl.date.timeIntervalSince(start) - 0.35, p = t.truncatingRemainder(dividingBy: 0.4) / 0.4
                let blink = t.truncatingRemainder(dividingBy: 1.7) > 1.58
                PoseView(pose: t > 0 && t < 1.2 ? Pose(frame: 6, lift: 9 * CGFloat(sin(p * .pi))) : Pose(frame: blink ? 8 : 0), scale: 2)
            }
            .modifier(Poke(light: light))
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(Color(red: 0.45, green: 0.85, blue: 0.55))
                    .scaleEffect(ticked ? 1 : 0.2).opacity(ticked ? 1 : 0)
                Text(note).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white)
                    .lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
                    .offset(x: shown ? 0 : -10).opacity(shown ? 1 : 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 26).padding(.trailing, 24).padding(.bottom, 12)
        .frame(width: 400, height: top + 92, alignment: .bottom)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore).accessibilityLabel("Claude finished: \(note)")
        .onAppear {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.5).delay(0.3)) { ticked = true }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.75).delay(0.38)) { shown = true }
        }
    }
}

/// Medium tasks: a tick and two small cheers beside the notch, nothing more.
struct NodView: View {
    var start: Date, notch: CGSize
    @Local private var ticked = false
    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color(red: 0.45, green: 0.85, blue: 0.55))
                .scaleEffect(ticked ? 1 : 0.2).frame(width: 38)
            Spacer(minLength: 0)
            TimelineView(.animation) { tl in
                let t = tl.date.timeIntervalSince(start) - 0.35, p = t.truncatingRemainder(dividingBy: 0.4) / 0.4
                PoseView(pose: t > 0 && t < 0.8 ? Pose(frame: 6, lift: 3 * CGFloat(sin(p * .pi))) : Pose(frame: 0), scale: 1)
                    .offset(y: (17 - 29) / 2)
            }
            .frame(width: 38)
        }
        .frame(width: notch.width + 76, height: notch.height)
        .accessibilityElement().accessibilityLabel("Claude finished")
        .onAppear { withAnimation(.spring(response: 0.35, dampingFraction: 0.5).delay(0.2)) { ticked = true } }
    }
}

/// No music: Clawd has the whole panel. He works at his laptop, or roams around when nothing is going on.
struct QuietView: View {
    @ObservedObject var model: Model
    var top: CGFloat
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if model.activity == .idle || model.activity == .dancing {
                IdleView(light: model.light, scale: 2, travel: 400 - 64 - 2 * 24).padding(.leading, 24).transition(.opacity)
            } else {
                HStack(alignment: .bottom, spacing: 18) {
                    ZStack { if model.activity == .needsYou { WaitingView(scale: 2) } else { WorkingView(scale: 2) } }.modifier(Poke(light: model.light))
                    VStack(alignment: .leading, spacing: 3) {
                        if let s = model.busiest {
                            Text(s.title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                            if model.activity == .needsYou { Text("Waiting for you").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)) }
                            Text(s.start, style: .timer).font(.system(size: 11, weight: .medium).monospacedDigit()).foregroundStyle(.white.opacity(0.45))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 28).transition(.opacity)
            }
        }
        .padding(.bottom, 12)
        .frame(width: 400, height: top + 92, alignment: .bottomLeading)
    }
}

/// Speech bubble with stepped pixel corners and a tail, on the mascot's 3 pt grid.
struct PixelBubble: Shape {
    func path(in r: CGRect) -> Path {
        let u: CGFloat = 3
        var p = Path()
        p.addRect(CGRect(x: r.minX + 2 * u, y: r.minY, width: r.width - 4 * u, height: r.height))
        p.addRect(CGRect(x: r.minX + u, y: r.minY + u, width: r.width - 2 * u, height: r.height - 2 * u))
        p.addRect(CGRect(x: r.minX, y: r.minY + 2 * u, width: r.width, height: r.height - 4 * u))
        let y = r.midY
        p.addRect(CGRect(x: r.minX - u, y: y - 2 * u, width: u, height: 4 * u))
        p.addRect(CGRect(x: r.minX - 2 * u, y: y - u, width: u, height: 3 * u))
        p.addRect(CGRect(x: r.minX - 3 * u, y: y, width: u, height: 2 * u))
        return p
    }
}

struct AlertView: View {
    var alert: ClaudeAlert
    @ObservedObject var model: Model
    @Local private var bubble = false
    private let ink = Color(red: 0.13, green: 0.11, blue: 0.1)

    var body: some View {
        HStack(alignment: .bottom, spacing: 18) {
            MascotView(alert: alert)
            VStack(alignment: .leading, spacing: 3) {
                Text(alert.kind == .done ? "Done!" : "Got a sec?")
                    .font(.system(size: 15, weight: .bold, design: .monospaced)).foregroundStyle(ink)
                Text(alert.title).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(ink).lineLimit(1)
                if !alert.message.isEmpty {
                    Text(alert.message).font(.system(size: 11.5)).foregroundStyle(ink.opacity(0.72)).lineLimit(1)
                }
            }
            .padding(.horizontal, 15).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PixelBubble().fill(Color(red: 0.97, green: 0.94, blue: 0.89)))
            .scaleEffect(bubble ? 1 : 0.3, anchor: .leading)
            .opacity(bubble ? 1 : 0)
            .padding(.bottom, 16)
        }
        .padding(.leading, 26).padding(.trailing, 24).padding(.bottom, 12)
        .frame(width: 440, height: model.notch.height + 116 , alignment: .bottom)
        .contentShape(Rectangle())
        .onTapGesture { model.openClaude() }
        .onAppear {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.58).delay(Choreography.bubble)) { bubble = true }
        }
        .onChange(of: alert.exit) { _, e in if e != nil { withAnimation(.easeIn(duration: 0.14)) { bubble = false } } }
    }
}
