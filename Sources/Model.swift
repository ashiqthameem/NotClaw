import AppKit
import SwiftUI
import Combine

struct ClaudeAlert: Equatable {
    enum Kind: String { case done, input }
    var kind: Kind, title: String, message: String
    var note: String?
    var start = Date()
    var exit: Date?
}

final class Model: ObservableObject {
    enum Mode: Equatable { case closed, live, nod, charge, open, alert }
    @Published private(set) var mode: Mode = .closed
    @Published var alert: ClaudeAlert?
    @Published private(set) var note: String?
    @Published private(set) var charge: Charge?
    @Published private(set) var chargeEnding = false
    let power = PowerWatch()
    @Published var nod: Date?                // a quiet "finished" for medium tasks
    /// Sessions working right now. Saved, so restarting the app doesn't forget them.
    @Published private(set) var sessions: [String: Session] = [:] {
        didSet { if !Snapshots.active { UserDefaults.standard.set(try? JSONEncoder().encode(sessions), forKey: "sessions") } }
    }
    private var poll: Timer?
    @Published var dip: CGFloat = 0          // the island sags a little when the mascot lands
    @Published var hovering = false
    let player = NowPlaying()
    let light = KeyboardLight()
    let sound = SoundOutput()
    @Published private(set) var picking = false             // the sound picker is out
    func togglePicker(_ on: Bool? = nil) {
        let next = on ?? !picking
        guard next != picking else { return }
        if next { Playground.makeRoom() }
        withAnimation(.smooth(duration: 0.25)) { picking = next }
    }
    var pulses: Bool {
        get { UserDefaults.standard.object(forKey: "pulseKeyboard") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "pulseKeyboard") }
    }
    var notch = CGSize(width: 180, height: 32)
    private var queue: [ClaudeAlert] = []
    private var pinnedOpen = false
    private var pauseHold: DispatchWorkItem?, hoverWork: DispatchWorkItem?, dismissWork: DispatchWorkItem?
    private var recentlyPlaying = false
    private var bag = Set<AnyCancellable>()

    static let opening = Animation.spring(response: 0.44, dampingFraction: 0.72)
    static let closing = Animation.spring(response: 0.36, dampingFraction: 0.88)
    static let flare: CGFloat = 8

    /// Working beats music, music beats idling.
    var activity: Activity {
        if sessions.values.contains(where: { $0.waiting != nil }) { return .needsYou }
        if !sessions.isEmpty { return .working }
        return player.visibleTrack?.playing == true ? .dancing : .idle
    }
    var busiest: Session? {
        let s = sessions.values
        return s.filter { $0.waiting != nil }.min { $0.start < $1.start } ?? s.max { $0.start < $1.start }
    }

    init() {
        if !Snapshots.active, let d = UserDefaults.standard.data(forKey: "sessions"), let s = try? JSONDecoder().decode([String: Session].self, from: d) { sessions = s }
        power.onPlug = { [weak self] in self?.plugged(percent: $0) }
        if !Snapshots.active { power.start() }
        poll = .scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.checkSessions() }
        poll?.tolerance = 1
        player.$track.receive(on: RunLoop.main).sink { [weak self] _ in self?.trackChanged() }.store(in: &bag)
    }

    func size(for m: Mode) -> CGSize {
        switch m {
        case .closed: return CGSize(width: notch.width, height: notch.height)
        case .charge: return CGSize(width: 400, height: notch.height + 92)
        case .nod where note != nil: return CGSize(width: 400, height: notch.height + 92)
        case .live: return CGSize(width: notch.width + 56, height: notch.height)       // slim, so it clears Chrome's Help menu
        case .nod: return CGSize(width: notch.width + 76, height: notch.height)
        case .open: return CGSize(width: 400, height: notch.height + (player.visibleTrack == nil ? 92 : 128))
        case .alert: return CGSize(width: 440, height: notch.height + 116)
        }
    }
    var size: CGSize { let s = size(for: mode); return CGSize(width: s.width, height: s.height + dip + (mode == .open && player.visibleTrack != nil ? weight : 0)) }
    /// The notch gives a little while Clawd hangs from the progress bar.
    @Published private(set) var weight: CGFloat = 0
    func sag(_ on: Bool) {
        guard (weight > 0) != on else { return }
        withAnimation(.spring(response: 0.38, dampingFraction: on ? 0.5 : 0.75)) { weight = on ? Playground.sag : 0 }
    }

    func trackChanged() {
        if player.visibleTrack?.playing == true {
            pauseHold?.cancel(); pauseHold = nil; recentlyPlaying = true
        } else if recentlyPlaying, pauseHold == nil {
            let w = DispatchWorkItem { [weak self] in self?.recentlyPlaying = false; self?.pauseHold = nil; self?.refresh() }
            pauseHold = w
            DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: w)
        }
        refresh()
    }

    func refresh() {
        let next: Mode = alert != nil ? .alert : nod != nil && note != nil ? .nod : charge != nil && !chargeEnding ? .charge : (hovering || pinnedOpen) ? .open
            : nod != nil ? .nod : (player.visibleTrack != nil && recentlyPlaying) ? .live : .closed
        guard next != mode else { return }
        let growing = size(for: next).height > size(for: mode).height || mode == .closed
        withAnimation(growing ? Self.opening : Self.closing) { mode = next; if next != .open { picking = false } }
    }

    func mouse(inside: Bool) {
        guard inside != hovering || hoverWork != nil else { return }
        hoverWork?.cancel(); hoverWork = nil
        if inside == hovering { return }
        let w = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.hoverWork = nil; self.hovering = inside
            if inside, self.alert == nil { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
            self.refresh()
        }
        hoverWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + (inside ? 0.09 : 0.22), execute: w)
    }

    func peek(_ seconds: Double) {
        pinnedOpen = true; refresh()
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { self.pinnedOpen = false; self.refresh() }
    }

    /// The charger was just connected.
    func plugged(percent: Int) {
        let c = Charge(percent: percent)
        chargeEnding = false; charge = c; refresh()
        DispatchQueue.main.asyncAfter(deadline: .now() + Charge.length) {
            guard self.charge == c else { return }
            self.chargeEnding = true; self.refresh()
            // Closing: he keeps lasering while the notch shrinks around him. Anything else opening takes over at once.
            let shrinking = self.mode == .closed || self.mode == .live
            DispatchQueue.main.asyncAfter(deadline: .now() + (shrinking ? 0.7 : 0)) {
                if self.charge == c { withAnimation(.linear(duration: 0.1)) { self.charge = nil }; self.chargeEnding = false }
            }
        }
    }

    // MARK: How big was the task?

    enum Fuss { case none, nod, party }
    /// Minutes of work that earn the full celebration.
    static var partyMinutes: Int {
        get { let m = UserDefaults.standard.integer(forKey: "partyMinutes"); return m > 0 ? m : 3 }
        set { UserDefaults.standard.set(newValue, forKey: "partyMinutes") }
    }
    static func fuss(seconds: Double?) -> Fuss {
        guard let s = seconds else { return .nod }          // started before the app did, so length unknown
        return s >= Double(partyMinutes * 60) ? .party : s >= 20 ? .nod : .none
    }

    /// A message sent while Claude is still working doesn't restart the clock.
    func began(session: String, title: String, transcript: String) {
        checkSessions()
        var s = sessions[session] ?? Session(start: Date(), title: title, transcript: transcript)
        s.title = title; s.transcript = transcript; s.waiting = nil
        withAnimation(.smooth(duration: 0.3)) { sessions[session] = s }
        resolveInput()
    }

    func needsInput(session: String, _ a: ClaudeAlert) {
        withAnimation(.smooth(duration: 0.3)) { sessions[session]?.waiting = Date() }
        receive(a)
    }

    func finished(session: String, _ a: ClaudeAlert) {
        let seconds = sessions[session].map { Date().timeIntervalSince($0.start) }
        withAnimation(.smooth(duration: 0.3)) { sessions[session] = nil }
        finished(a, seconds: seconds)
    }

    /// Notices what the hooks can't report: answered questions, interrupted turns, and sessions that went away.
    func checkSessions(now: Date = Date()) {
        for (id, s) in sessions {
            let touched = Transcript.modified(s.transcript)
            if let w = s.waiting, let t = touched, t > w.addingTimeInterval(1) { sessions[id]?.waiting = nil; resolveInput() }
            let quiet = now.timeIntervalSince(max(touched ?? s.start, s.start))
            if quiet > 20 * 60 || Transcript.interrupted(s.transcript, since: s.start) {
                withAnimation(.smooth(duration: 0.3)) { sessions[id] = nil }
            }
        }
    }

    func finished(_ a: ClaudeAlert, seconds: Double?) {
        // A note means something got done, so even a quick task shows it.
        var fuss = Self.fuss(seconds: seconds)
        if fuss == .none, a.note != nil { fuss = .nod }
        switch fuss {
        case .party: receive(a)
        case .nod:
            let now = Date()
            withAnimation(Self.opening) { note = a.note; nod = now }
            refresh()
            DispatchQueue.main.asyncAfter(deadline: .now() + (a.note == nil ? 2.6 : 4.5)) { if self.nod == now { self.nod = nil; self.refresh() } }
        case .none: break
        }
    }

    // MARK: Claude alerts

    func receive(_ a: ClaudeAlert) {
        if let c = alert, c.kind == a.kind, c.title == a.title, c.exit == nil { return }
        if alert != nil { if queue.count < 3 { queue.append(a) }; return }
        show(a)
    }

    private func show(_ a: ClaudeAlert) {
        var a = a; a.start = Date(); alert = a; refresh()
        if a.kind == .done, pulses, !Snapshots.active { light.celebrate() }
        for t in Choreography.landings {
            DispatchQueue.main.asyncAfter(deadline: .now() + t) { [weak self] in
                guard self?.alert?.start == a.start else { return }
                withAnimation(.easeOut(duration: 0.06)) { self?.dip = 7 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                    withAnimation(.interpolatingSpring(stiffness: 420, damping: 11)) { self?.dip = 0 }
                }
            }
        }
        scheduleDismiss(a.kind == .done ? 6.5 : 15)
    }

    private func scheduleDismiss(_ s: Double) {
        dismissWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if self.hovering { self.scheduleDismiss(1) } else { self.dismiss() }
        }
        dismissWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: w)
    }

    /// The user answered Claude, so a waiting alert is out of date.
    func resolveInput() {
        queue.removeAll { $0.kind == .input }
        if alert?.kind == .input { dismiss() }
    }

    func dismiss() {
        guard alert != nil, alert?.exit == nil else { return }
        dismissWork?.cancel()
        alert?.exit = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + Choreography.exitLength) { [weak self] in
            guard let self else { return }
            self.alert = nil; self.refresh()
            if !self.queue.isEmpty {
                let n = self.queue.removeFirst()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { self.receive(n) }
            }
        }
    }

    func openClaude() {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.anthropic.claudefordesktop").first?.activate()
        dismiss()
    }
}
