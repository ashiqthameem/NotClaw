import AppKit
import SwiftUI

/// Test mode: NotClaw --snapshots <folder>. Plays sample states and saves pictures of its own window.
enum Snapshots {
    static let active = CommandLine.arguments.contains("--snapshots")
    static func run(_ d: AppDelegate, into dir: String) {
        let m = d.model, t0 = Date()
        let art = NSImage(size: CGSize(width: 200, height: 200), flipped: false) { r in
            NSGradient(colors: [.systemTeal, .systemIndigo, .systemPink])!.draw(in: r, angle: 60); return true
        }
        func at(_ s: Double, _ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: f) }
        func snap(_ name: String) {
            guard let v = d.panel.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
            v.cacheDisplay(in: v.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
        }
        if CommandLine.arguments.contains("--charge") {      // plugging in while the player is open, then closed
            m.player.art = art; m.player.tint = art.vividColor
            m.player.track = Track(title: "Midnight Sample", artist: "The Placeholders", album: "Test", bundle: "test", playing: true, duration: 214, elapsed: 73, rate: 1, stamp: Date())
            at(0.5) { m.peek(3.5) }
            at(2.5) {
                let began = Date(); m.plugged(percent: PowerWatch.read()?.percent ?? 50)
                for t in [0.6, 1.4, 2.0, 2.23, 2.32, 2.8] { at(t) { print(String(format: "%.2fs", Date().timeIntervalSince(began)), m.mode); snap("g\(t)") } }
            }
            at(9) { exit(0) }
            return
        }
        if CommandLine.arguments.contains("--demo") {        // ten seconds of the working look in the real notch
            m.player.art = art; m.player.tint = art.vividColor
            m.player.track = Track(title: "Midnight Sample", artist: "The Placeholders", album: "Test", bundle: "test", playing: true, duration: 214, elapsed: 73, rate: 1, stamp: Date())
            m.began(session: "demo", title: "Demo task", transcript: "")
            at(1) { m.peek(10); print("showing:", m.activity) }
            at(12) { exit(0) }
            return
        }
        if CommandLine.arguments.contains("--tour") {        // every feature, slowly, one at a time, in the real notch
            DistributedNotificationCenter.default().removeObserver(d)            // real Claude sessions stay out of it
            SoundOutput.dry = true; Playground.pace = 0.1
            let light = m.light, before = light.level
            func click(_ x: CGFloat, _ top: CGFloat) {
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    if let e = NSEvent.mouseEvent(with: type, location: CGPoint(x: x, y: AppDelegate.canvas.height - top), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                  windowNumber: d.panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { d.panel.sendEvent(e) }
                }
            }
            func icon(_ i: Int) { let p = SoundOrbit.spot(i); click(526 + p.width, 54 + p.height) }
            func song() {
                m.player.art = art; m.player.tint = art.vividColor
                m.player.track = Track(title: "Midnight Sample", artist: "The Placeholders", album: "Test", bundle: "test", playing: true, duration: 214, elapsed: 40, rate: 1, stamp: Date())
            }
            func trips(_ list: [Playground.Trip], intro: Double = 1) { Playground.life = nil; Playground.script = list; Playground.intro = intro }
            var t = 2.0, n = 0
            /// One feature: starts, runs, gets photographed and checked, then the notch rests before the next.
            func scene(_ name: String, _ length: Double, rest: Double = 2.5, photo: Double, ok: @escaping () -> Bool, _ go: @escaping () -> Void) {
                n += 1; let i = n
                at(t) { print(i, name); go() }
                at(t + photo) { snap(String(format: "t%02d", i)); print(ok() ? "ok  " : "FAIL", name) }
                t += length + rest
            }
            let idle: [Move] = [.hop, .magic, .headstand, .hero], idling = idle.reduce(0.8) { $0 + $1.length + Routine.rest }
            Routine.script = idle
            scene("idle, no music", idling, photo: 3, ok: { m.mode == .open && m.activity == .idle }) { m.peek(idling) }
            scene("song starts, notch closed", 4, rest: 0, photo: 2, ok: { m.mode == .live }) { song() }
            let play = Playground(trips: [.fish, .hang, .cover]).length + 4
            scene("music player and Clawd's activities", play, photo: 4, ok: { m.mode == .open && m.activity == .dancing }) { trips([.fish, .hang, .cover], intro: 5); song(); m.peek(play) }
            at(t + 2.5) { click(526, 54) }; at(t + 5) { icon(2) }; at(t + 8) { click(526, 54) }; at(t + 10.5) { icon(1) }; at(t + 13.5) { click(526, 54) }; at(t + 16) { icon(0) }
            scene("sound output icons", 19, photo: 4, ok: { m.picking }) { trips([.nap]); song(); m.peek(19) }
            at(t + 2.5) { click(459, 105) }; at(t + 5) { click(459, 105) }; at(t + 7.5) { click(459, 105) }
            scene("clicking Clawd for the keyboard light", 10, photo: 6.5, ok: { light.refresh(); return light.mode == .high }) { light.set(0); trips([.nap]); song(); m.peek(10) }
            scene("Claude working, with music", 9, photo: 4, ok: { m.activity == .working }) { song(); m.began(session: "tour", title: "Building your app", transcript: ""); m.peek(9) }
            scene("Claude working, no music", 9, photo: 4, ok: { m.activity == .working && m.mode == .open }) { m.player.track = nil; m.peek(9) }
            at(t + 7) { m.began(session: "tour", title: "Building your app", transcript: "") }
            scene("Claude needs you", 8, photo: 4, ok: { m.mode == .alert && m.activity == .needsYou }) { m.needsInput(session: "tour", .init(kind: .input, title: "Building your app", message: "Claude has a question for you")) }
            scene("small task finished", 5, photo: 2, ok: { m.nod != nil && m.mode == .nod }) { m.finished(session: "tour", .init(kind: .done, title: "Building your app", message: "", note: "Login button fixed")) }
            scene("big task finished", 7.5, photo: 3, ok: { m.mode == .alert }) {
                m.receive(.init(kind: .done, title: "Building your app", message: "Whole app built and tested", note: "Whole app built and tested")); if m.pulses { light.celebrate() }
            }
            scene("charger plugged in", 4, rest: 1, photo: 1.7, ok: { m.mode == .charge }) { m.plugged(percent: PowerWatch.read()?.percent ?? 50) }
            at(t) { light.set(before) }
            at(t + 0.6) { print("tour took", Int(Date().timeIntervalSince(t0)), "s"); exit(0) }
            return
        }
        if CommandLine.arguments.contains("--play") {        // every trip around the player, in the real notch
            Playground.script = [.fish, .hang, .cover, .bars]; Playground.pace = 0.1
            m.player.art = art; m.player.tint = art.vividColor
            m.player.track = Track(title: "Midnight Sample", artist: "The Placeholders", album: "Test", bundle: "test", playing: true, duration: 214, elapsed: 73, rate: 1, stamp: Date())
            let length = Playground(trips: Playground.script).length
            at(1) { m.peek(length); print("playing for", Int(length), "s") }
            for i in 0..<Int((length + 1) / 0.2) { at(1 + Double(i) * 0.2) { snap(String(format: "p%03d", i)) } }
            at(length + 2) { exit(0) }
            return
        }
        if CommandLine.arguments.contains("--sound") {       // clicks the bars and each floating icon; the real sound stays where it is
            Playground.script = [.bars]; SoundOutput.dry = true
            func click(_ x: CGFloat, _ top: CGFloat) {
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    if let e = NSEvent.mouseEvent(with: type, location: CGPoint(x: x, y: AppDelegate.canvas.height - top), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                  windowNumber: d.panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { d.panel.sendEvent(e) }
                }
            }
            func say(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", name) }
            func icon(_ i: Int) { let p = SoundOrbit.spot(i); click(526 + p.width, 54 + p.height) }
            m.player.art = art; m.player.tint = art.vividColor
            m.player.track = Track(title: "A Really Long Song Title That Keeps Going", artist: "The Placeholders", album: "Test", bundle: "test", playing: true, duration: 214, elapsed: 73, rate: 1, stamp: Date())
            m.peek(60)
            at(3.4) { snap("o0"); click(526, 54) }           // he is sitting on the bars by now
            for (i, t) in [0.08, 0.2, 0.4].enumerated() { at(3.4 + t) { snap("o\(i + 1)") } }
            at(4.8) { snap("o4"); say("bars bring the icons out", m.picking); icon(2) }
            at(5.3) { snap("o5"); say("Alexa", m.sound.current == .alexa); icon(1) }
            at(5.8) { snap("o6"); say("Mac", m.sound.current == .mac); icon(0) }
            at(6.3) { snap("o7"); say("AirPods", m.sound.current == .airpods) }
            at(7.8) { snap("o8"); say("icons go back in after a pick", !m.picking); click(526, 54) }
            at(8.6) { say("bars again", m.picking); click(526, 54) }
            at(9.2) { say("bars put them away", !m.picking); exit(0) }
            return
        }
        if CommandLine.arguments.contains("--clicks") {      // real click events, sent only to this window
            let light = m.light, before = light.level
            func click(_ x: CGFloat, _ top: CGFloat) {
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    if let e = NSEvent.mouseEvent(with: type, location: CGPoint(x: x, y: AppDelegate.canvas.height - top), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                  windowNumber: d.panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { d.panel.sendEvent(e) }
                }
            }
            var t = 0.2
            func step(_ name: String, _ x: CGFloat, _ top: CGFloat, _ want: KeyboardLight.Mode) {
                at(t) { click(x, top) }
                at(t + 0.45) { light.refresh(); print(light.mode == want ? "ok  " : "FAIL", name, "->", light.mode.name) }
                t += 0.6
            }
            Playground.script = [.nap]
            light.set(0); m.peek(60)
            step("Clawd idle, no music", 250, 87, .low)
            at(t) { m.began(session: "a", title: "Test", transcript: "") }; t += 0.6
            step("Clawd working", 220, 87, .high)
            at(t) { m.player.track = Track(title: "Song", artist: "Artist", album: "Test", bundle: "test", playing: true, duration: 214, elapsed: 73, rate: 1, stamp: Date()) }; t += 0.9
            step("Clawd working on the bar", 459, 105, .off)
            at(t) { m.finished(session: "a", .init(kind: .done, title: "", message: "")) }; t += 0.8
            step("Clawd with music", 459, 105, .low)
            step("Clawd napping", 459, 105, .high)
            step("Clawd napping", 459, 105, .off)
            step("empty spot by the camera", 500, 16, .off)
            at(t) { light.set(before); print("restored", light.hardwareLevel); exit(0) }
            return
        }
        if CommandLine.arguments.contains("--states") { states(m, dir, at, snap); return }
        at(0.3) { m.receive(.init(kind: .done, title: "Build the notch app", message: "Everything compiled and the tests pass.")) }
        for t in [0.12, 0.3, 0.45, 0.53, 0.98, 1.1, 1.3, 1.6, 2.6] { at(0.3 + t) { snap(String(format: "a%.2f", t)) } }
        at(3.6) { m.dismiss() }; at(3.9) { snap("a9_exit") }
        at(4.4) {
            for (s, want) in [(nil, Model.Fuss.nod), (5.0, .none), (19, .none), (20, .nod), (Double(Model.partyMinutes * 60) - 1, .nod), (Double(Model.partyMinutes * 60), .party)] as [(Double?, Model.Fuss)] {
                print(Model.fuss(seconds: s) == want ? "ok  " : "FAIL", s.map { "\($0)s" } ?? "unknown", want)
            }
        }
        at(8.0) { m.finished(.init(kind: .done, title: "", message: ""), seconds: 5); print("5s  ->", m.nod == nil && m.alert == nil ? "nothing" : "FAIL") }
        at(10.6) { m.finished(.init(kind: .done, title: "", message: ""), seconds: 60); print("60s ->", m.nod != nil && m.alert == nil ? "nod" : "FAIL") }
        at(11.2) { snap("c_nod") }
        at(5) {
            m.player.art = art; m.player.tint = art.vividColor
            m.player.track = Track(title: "Midnight Sample", artist: "The Placeholders", album: "Test", bundle: "test", playing: true, duration: 214, elapsed: 73, rate: 1, stamp: Date())
        }
        at(6) { snap("b1_live"); m.peek(2) }
        at(6.12) { snap("b2_opening") }; at(7.2) { snap("b3_open") }
        at(7.45) { snap("b3_open2"); m.player.track?.playing = false }; at(7.9) { snap("b3_paused"); m.player.track?.playing = true }
        at(8.9) { snap("b4_closed_again"); m.player.track = nil; m.peek(2) }; at(10) { snap("b5_quiet") }
        at(11.35) { m.finished(.init(kind: .done, title: "", message: "", note: "Brightness fixed, Clawd clickable"), seconds: 5) }
        at(12.6) { snap("d_note"); print(m.nod != nil && m.alert == nil ? "ok  " : "FAIL", "quick task with a note shows it")
            m.finished(.init(kind: .done, title: "", message: "", note: "A longer note that needs two whole lines to fit"), seconds: 40) }
        at(13.4) { snap("d_note_short") }
        at(17.9) { snap("d_closed"); print(m.nod == nil && m.mode == .closed ? "ok  " : "FAIL", "note closes by itself") }
        at(18) { print("snapshots took", Date().timeIntervalSince(t0)); exit(0) }
    }

    /// Checks which Clawd shows up when, and photographs each one.
    static func states(_ m: Model, _ dir: String, _ at: @escaping (Double, @escaping () -> Void) -> Void, _ snap: @escaping (String) -> Void) {
        func check(_ name: String, _ ok: Bool) { print(ok ? "ok  " : "FAIL", name) }
        let log = dir + "/t.jsonl", now = { ISO8601DateFormatter.string(from: Date().addingTimeInterval(1), timeZone: .gmt, formatOptions: [.withInternetDateTime, .withFractionalSeconds]) }
        func write(_ text: String) { try? #"{"type":"user","timestamp":"\#(now())","message":{"content":[{"type":"text","text":"\#(text)"}]}}"#.write(toFile: log, atomically: true, encoding: .utf8) }
        let song = Track(title: "Midnight Sample", artist: "The Placeholders", album: "Test", bundle: "test", playing: true, duration: 214, elapsed: 73, rate: 1, stamp: Date())
        write("hello")
        check("nothing going on -> idle", m.activity == .idle)
        m.peek(60)
        at(0.9) { snap("s1_idle"); m.began(session: "a", title: "Build the notch app", transcript: log); check("prompt sent -> working", m.activity == .working) }
        for i in 0..<3 { at(1.2 + Double(i) * 0.25) { snap("w\(i)") }; at(2.05 + Double(i) * 0.3) { snap("wm\(i)") } }
        at(1.8) { snap("s2_working"); m.player.track = song; check("working beats music", m.activity == .working) }
        at(2.8) { snap("s3_working_music")
            m.needsInput(session: "a", .init(kind: .input, title: "x", message: "")); check("question -> needs you", m.activity == .needsYou) }
        at(4.2) { write("answered"); m.checkSessions(); check("answered -> working, alert leaves", m.activity == .working && m.alert?.exit != nil) }
        at(5.2) { m.finished(session: "a", .init(kind: .done, title: "", message: "")); check("finished + music -> dancing", m.activity == .dancing) }
        at(6.0) { snap("s4_dancing"); m.player.track?.playing = false; check("paused -> idle", m.activity == .idle) }
        at(6.2) { m.plugged(percent: 72); check("plugged in -> charging panel", m.mode == .charge) }
        at(7.2) { snap("s5_charge"); m.began(session: "b", title: "B", transcript: log); check("second task -> working", m.activity == .working)
            write("[Request interrupted by user]"); m.checkSessions(); check("interrupted -> idle", m.activity == .idle)
            m.began(session: "c", title: "C", transcript: "/nope"); m.checkSessions(now: Date().addingTimeInterval(1500)); check("abandoned -> idle", m.activity == .idle)
            let steps = Routine(roams: true, night: false, count: 5000).steps
            check("never repeats a move", zip(steps, steps.dropFirst()).allSatisfy { $0.move != $1.move })
            for (text, note, rest) in [("Done.\n\n[notch]: # \"Brightness fixed\"", "Brightness fixed", "Done."), ("Just an answer.", nil, "Just an answer."),
                                       ("a\n[notch]: # \"One\"\n[notch]: # \"Two\"  \n", "Two", "a"), ("Say [notch]: # \"x\" inline", nil, "Say [notch]: # \"x\" inline")] as [(String, String?, String)] {
                let r = Summary.split(text); check("note \(note ?? "none")", r.note == note && r.rest.trimmingCharacters(in: .whitespacesAndNewlines) == rest)
            }
            let on = PowerWatch.State(plugged: true, percent: 50), off = PowerWatch.State(plugged: false, percent: 50)
            check("only plugging in triggers it", PowerWatch.justPlugged(from: off, to: on) && !PowerWatch.justPlugged(from: on, to: off) && !PowerWatch.justPlugged(from: on, to: on) && !PowerWatch.justPlugged(from: nil, to: on))
            let charge = VStack(spacing: 6) { ForEach([[0.5, 0.95], [1.2, 1.4], [1.6, 2.05]], id: \.self) { pair in HStack(spacing: 6) { ForEach(pair, id: \.self) { t in
                ChargeScene(t: t, percent: 72, top: 32).background(.black).clipped()
            } } } }
            if let c = MainActor.assumeIsolated({ () -> CGImage? in let r = ImageRenderer(content: charge); r.scale = 2; return r.cgImage }) { try? NSBitmapImageRep(cgImage: c).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/charge.png")) }
            check("uses every move", Set(steps.map(\.move)).count == Move.allCases.count)
            var missing = Set<String>()
            for mv in Move.allCases { for u in stride(from: 0, to: mv.length, by: 0.01) { for to in [CGFloat(0), 1] {
                let (p, x) = Routine.pose(.init(move: mv, start: 0, from: 1 - to, to: to), u)
                if p.clip != "none", Sprites.clips[p.clip]?.indices.contains(p.frame) != true { missing.insert("\(p.clip) \(p.frame)") }
                if x < 0 || x > 1 { missing.insert("\(mv) off stage") }
            } } }
            check("every frame exists \(missing)", missing.isEmpty)
            let strip = VStack(spacing: 6) { ForEach([[0.08, 0.25], [0.6, 1.0], [1.5, 2.1]], id: \.self) { pair in HStack(spacing: 6) { ForEach(pair, id: \.self) { dt in
                ZStack(alignment: .bottomLeading) {
                    Color.black
                    BusyGlow(time: 26 + dt, clawd: 0.75, feet: 32.5)
                        .mask(LinearGradient(stops: [.init(color: .clear, location: 0.2), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom))
                    PoseView(pose: Pose(clip: "work", frame: 0), scale: 2).padding(.leading, 267).padding(.bottom, 32.5)
                }.frame(width: 400, height: 160)
            } } } }
            if let c = MainActor.assumeIsolated({ () -> CGImage? in let r = ImageRenderer(content: strip); r.scale = 2; return r.cgImage }) { try? NSBitmapImageRep(cgImage: c).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/sparks.png")) }
            let peek = PoseView(pose: { var p = Routine.pose(.init(move: .peekaboo, start: 0, from: 0, to: 0), 1.3).0; p.lift *= 2; return p }(), scale: 2)
                .padding(.bottom, 12).frame(width: 200, height: 92, alignment: .bottom).background(.black).clipped()
            if let c = MainActor.assumeIsolated({ ImageRenderer(content: peek).cgImage }) { try? NSBitmapImageRep(cgImage: c).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/peek.png")) }
            for mv in [Move.nap, .fish, .headstand] { for u in stride(from: 0, to: 40, by: 0.02) {
                let p = Routine.pose(.init(move: mv, start: 0, from: 0, to: 0, held: 40), u).0
                if Sprites.clips[p.clip]?.indices.contains(p.frame) != true { missing.insert("long \(p.clip) \(p.frame) at \(u)") }
            } }
            check("long versions have every frame \(missing)", missing.isEmpty)
            let ground = Playground(count: 40)
            var spent: [String: Double] = [:]
            for s in ground.steps { let k: String; switch s.act { case .dance: k = "dance"; case .stay, .dangle, .look: k = "calm"; default: k = "moving" }; spent[k, default: 0] += s.length / ground.length * 100 }
            print("time spent %", spent.mapValues { Int($0.rounded()) })
            check("mostly calm activities, little dancing", spent["calm"]! > 65 && spent["dance"]! < 25)
            var bad = Set<String>(), before = ground.at(0), seen = Set<String>()
            for i in 1..<Int(ground.length * 60) {
                let l = ground.at(Double(i) / 60)
                if Sprites.clips[l.pose.clip]?.indices.contains(l.pose.frame) != true { bad.insert("no frame \(l.pose.clip) \(l.pose.frame)") }
                if hypot(l.at.x - before.at.x, l.at.y - before.at.y) > 13 { bad.insert("jumps \(Int(before.at.x)),\(Int(before.at.y)) to \(Int(l.at.x)),\(Int(l.at.y))") }
                if l.at.x < 30 || l.at.x > 370 || l.at.y < 0 || l.at.y > 141 { bad.insert("outside \(Int(l.at.x)),\(Int(l.at.y))") }
                if Playground.covers(l) { bad.insert("covers the buttons at \(Int(l.at.x)),\(Int(l.at.y)) \(l.pose.clip)") }
                seen.insert(l.pose.clip); before = l
            }
            check("playground moves smoothly and stays inside \(bad.prefix(4))", bad.isEmpty && seen.contains("hang"))
            let tour = Playground(trips: [.hang, .tiles])
            let moves = tour.steps.filter { if case .jump = $0.act { return true }; return $0.act == .drop || $0.act == .flipUp }
            let paths = VStack(spacing: 6) { ForEach(0..<(moves.count + 1) / 2, id: \.self) { row in HStack(spacing: 6) { ForEach(0..<2, id: \.self) { col in
                ZStack(alignment: .topLeading) {
                    Color(white: 0.12)
                    Color(white: 0.3).frame(width: 72, height: 72).offset(x: 22, y: 40)
                    ForEach([152, 200, 248], id: \.self) { x in Color(white: 0.45).frame(width: 18, height: 14).offset(x: CGFloat(x) - 9, y: 88) }
                    Color(white: 0.45).frame(width: 24, height: 20).offset(x: 354, y: 44)
                    Color(white: 0.45).frame(width: 262, height: 5).offset(x: 69, y: 127.5)
                    if row * 2 + col < moves.count {
                        let s = moves[row * 2 + col], n = Int(s.length / 0.055)
                        ForEach(0...n, id: \.self) { i in
                            let l = Playground.look(s, Double(i) * 0.055, clock: 0)
                            PoseView(pose: l.pose, scale: 2).rotationEffect(.degrees(l.tilt), anchor: UnitPoint(x: 0.5, y: l.hanging ? 0.24 : 0.7))
                                .opacity(0.35 + 0.5 * Double(i) / Double(n)).offset(x: l.at.x - 32, y: 32 + l.at.y - 58)
                        }
                    }
                }.frame(width: 400, height: 174).clipped()
            } } } }
            if let c = MainActor.assumeIsolated({ () -> CGImage? in let r = ImageRenderer(content: paths); r.scale = 2; return r.cgImage }) { try? NSBitmapImageRep(cgImage: c).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/jumps.png")) }
            let sheet = VStack(spacing: 2) { ForEach(Array(Move.allCases.enumerated()), id: \.offset) { _, mv in
                HStack(spacing: 2) { ForEach(0..<7, id: \.self) { i in
                    let (p, x) = Routine.pose(.init(move: mv, start: 0, from: 0, to: 1), mv.length * (Double(i) + 0.4) / 7)
                    PoseView(pose: Pose(clip: p.clip, frame: p.frame, lift: p.lift * 2, sx: p.sx, sy: p.sy, flip: p.flip), scale: 2).offset(x: x * 90)
                        .frame(width: 200, height: 90, alignment: .bottomLeading).padding(.leading, 18).background(Color(white: 0.1)).clipped()
                } } } }
            if let c = MainActor.assumeIsolated({ ImageRenderer(content: sheet).cgImage }) { try? NSBitmapImageRep(cgImage: c).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/moves.png")) }
            exit(0)
        }
    }
}
