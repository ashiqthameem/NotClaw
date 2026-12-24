import AppKit
import SwiftUI
import ServiceManagement

let channel = Notification.Name("local.notclaw.event")

enum Login {
    static var enabled: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set { do { if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { NSLog("NotClaw: login item: \(error)") } }
    }
}

final class Panel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ r: NSRect, to s: NSScreen?) -> NSRect { r }   // allow covering the menu bar
}
final class Host<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    static let canvas = CGSize(width: 720, height: 380)
    let model = Model()
    var panel: Panel!
    var monitors: [Any?] = []

    func applicationDidFinishLaunching(_ n: Notification) {
        panel = Panel(contentRect: CGRect(origin: .zero, size: Self.canvas), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
        panel.isMovable = false; panel.hidesOnDeactivate = false; panel.ignoresMouseEvents = true
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        let host = Host(rootView: IslandView(model: model, player: model.player))
        host.sizingOptions = []; host.safeAreaRegions = []
        panel.contentView = host
        place(); panel.orderFrontRegardless()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.place() }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(event), name: channel, object: nil, suspensionBehavior: .deliverImmediately)
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        monitors = [NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] _ in self?.track() },
                    NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] e in self?.track(); return e }]
        if let i = args.firstIndex(of: "--snapshots"), args.count > i + 1 { Snapshots.run(self, into: args[i + 1]); return }
        model.player.start()
    }

    func applicationWillTerminate(_ n: Notification) { model.light.endPulse() }

    func place() {
        guard let s = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main else { return }
        var mid = s.frame.midX
        if let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea {
            model.notch = CGSize(width: r.minX - l.maxX, height: s.safeAreaInsets.top); mid = (l.maxX + r.minX) / 2
        } else { model.notch = CGSize(width: 180, height: 28) }
        panel.setFrame(CGRect(x: mid - Self.canvas.width / 2, y: s.frame.maxY - Self.canvas.height, width: Self.canvas.width, height: Self.canvas.height), display: true)
        model.objectWillChange.send()
    }

    /// Only the visible island takes the mouse. Everything around it stays click-through.
    func track() {
        let m = NSEvent.mouseLocation, s = model.size
        let r = CGRect(x: panel.frame.midX - s.width / 2, y: panel.frame.maxY - s.height, width: s.width, height: s.height + 2)
        let inside = r.contains(m)
        if NSEvent.pressedMouseButtons == 0 || inside { panel.ignoresMouseEvents = !inside }
        if NSEvent.pressedMouseButtons == 0 { model.mouse(inside: inside) }
    }

    @objc func event(_ n: Notification) {
        let i = n.userInfo as? [String: String] ?? [:]
        switch i["event"] {
        case "resume": model.began(session: i["session"] ?? "", title: i["title"] ?? "Claude", transcript: i["transcript"] ?? "")
        case "peek": model.peek(4)
        case "charge": model.plugged(percent: PowerWatch.read()?.percent ?? 50)
        case let k?: if let kind = ClaudeAlert.Kind(rawValue: k) {
            let a = ClaudeAlert(kind: kind, title: i["title"] ?? "Claude", message: i["message"] ?? "", note: i["note"].flatMap { $0.isEmpty ? nil : $0 })
            if kind == .done, let s = i["session"] { model.finished(session: s, a) }
            else if kind == .input, let s = i["session"] { model.needsInput(session: s, a) } else { model.receive(a) }
        }
        default: break
        }
    }
}

// MARK: Command line, used by the Claude hooks: NotClaw --hook < hook.json

func post(_ info: [String: String]) {
    DistributedNotificationCenter.default().postNotificationName(channel, object: nil, userInfo: info, deliverImmediately: true)
}
func oneLine(_ s: String, _ n: Int) -> String {
    let line = s.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty } ?? ""
    return String(line.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "").prefix(n))
}
/// The session's title from the end of its transcript, or the folder name.
func sessionTitle(_ h: [String: Any]) -> String {
    if let p = h["transcript_path"] as? String, let f = FileHandle(forReadingAtPath: p) {
        let end = (try? f.seekToEnd()) ?? 0
        try? f.seek(toOffset: end > 4_000_000 ? end - 4_000_000 : 0)
        let text = String(decoding: (try? f.readToEnd()) ?? Data(), as: UTF8.self)
        for key in ["\"customTitle\":", "\"aiTitle\":"] {
            for line in text.split(separator: "\n").reversed() where line.contains(key) && line.count < 2000 {
                if let o = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                   let t = (o["customTitle"] ?? o["aiTitle"]) as? String, !t.isEmpty { return oneLine(t, 80) }
            }
        }
    }
    return (h["cwd"] as? String).map { ($0 as NSString).lastPathComponent } ?? "Claude"
}

let args = CommandLine.arguments
if args.contains("--hook") {
    let h = (try? JSONSerialization.jsonObject(with: FileHandle.standardInput.readDataToEndOfFile())) as? [String: Any] ?? [:]
    switch h["hook_event_name"] as? String {
    case "Stop":
        let (note, text) = Summary.split(h["last_assistant_message"] as? String ?? "")
        post(["event": "done", "note": note ?? "", "session": h["session_id"] as? String ?? "", "title": sessionTitle(h), "message": oneLine(note ?? text, 120)])
    case "Notification": post(["event": "input", "session": h["session_id"] as? String ?? "", "title": sessionTitle(h), "message": oneLine(h["message"] as? String ?? "", 120)])
    case "UserPromptSubmit":
        post(["event": "resume", "session": h["session_id"] as? String ?? "", "title": sessionTitle(h), "transcript": h["transcript_path"] as? String ?? ""])
        // Whatever this prints is added to Claude's context, so only ask while the app is there to show it.
        if !NSRunningApplication.runningApplications(withBundleIdentifier: "local.notclaw").filter({ $0.processIdentifier != getpid() }).isEmpty,
           let out = try? JSONSerialization.data(withJSONObject: ["hookSpecificOutput": ["hookEventName": "UserPromptSubmit", "additionalContext": Summary.request]]) {
            FileHandle.standardOutput.write(out)
        }
    default: break
    }
    exit(0)
}
if let i = args.firstIndex(of: "--send"), args.count > i + 1 {
    post(["event": args[i + 1], "title": args.count > i + 2 ? args[i + 2] : "Test", "message": args.count > i + 3 ? args[i + 3] : ""])
    exit(0)
}

if args.contains("--power") { print(PowerWatch.read().map { "plugged \($0.plugged) percent \($0.percent)" } ?? "no battery"); exit(0) }
if args.contains("--keyboard-test") {      // steps the real keyboard light, then puts it back
    let k = KeyboardLight(), before = k.level
    print("available", k.available, "level", before, "auto", k.auto)
    for m in KeyboardLight.Mode.allCases {
        let ok = k.set(m.rawValue); Thread.sleep(forTimeInterval: 0.5); k.refresh()
        print(ok && abs(k.level - m.rawValue) < 0.02 && k.mode == m ? "ok  " : "FAIL", m.name, "read", k.level)
    }
    for base in [KeyboardLight.Mode.off, .high] {
        k.set(base.rawValue); Thread.sleep(forTimeInterval: 0.3)
        k.celebrate(); var seen: [Double] = []
        for _ in 0..<70 { RunLoop.main.run(until: Date().addingTimeInterval(0.05)); seen.append(k.hardwareLevel) }
        let peaks = seen.indices.dropFirst().dropLast().filter { seen[$0] > 0.5 && seen[$0] >= seen[$0 - 1] && seen[$0] > seen[$0 + 1] }.count
        print(peaks >= 5 && abs(k.hardwareLevel - base.rawValue) < 0.02 ? "ok  " : "FAIL", "pulse from", base.name, "peaks", peaks, "ends at", k.hardwareLevel)
    }
    k.set(before); Thread.sleep(forTimeInterval: 0.7); k.refresh()
    print(abs(k.level - before) < 0.05 ? "ok  " : "FAIL", "restored to", k.level, "auto", k.auto)
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
