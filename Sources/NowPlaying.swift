import AppKit
import SwiftUI

struct Track: Equatable {
    var title = "", artist = "", album = "", bundle = ""
    var playing = false
    var duration = 0.0, elapsed = 0.0, rate = 0.0
    var stamp = Date()

    func position(at now: Date) -> Double {
        let p = playing ? elapsed + now.timeIntervalSince(stamp) * (rate == 0 ? 1 : rate) : elapsed
        return min(max(p, 0), max(duration, 0))
    }
}

/// Talks to the helper that streams macOS "Now Playing" info.
final class NowPlaying: ObservableObject {
    @Published var track: Track?
    @Published var art: NSImage?
    @Published var tint = Color(white: 0.85)
    private var process: Process?
    private var input: FileHandle?
    private var buffer = Data()
    private var failures = 0
    private var artWork: DispatchWorkItem?

    private static let browsers = ["com.google.Chrome", "com.apple.Safari", "company.thebrowser.Browser",
                                   "org.mozilla.firefox", "com.brave.Browser", "com.microsoft.edgemac"]

    /// A browser reports videos and music alike. Spotify always sends an album name; videos don't.
    var visibleTrack: Track? {
        guard let t = track, !t.title.isEmpty else { return nil }
        if UserDefaults.standard.bool(forKey: "showVideos") { return t }
        let browser = Self.browsers.contains { t.bundle.hasPrefix($0) }
        return browser && t.album.isEmpty ? nil : t
    }

    func start() {
        guard let script = Bundle.main.path(forResource: "nowplaying", ofType: "pl"),
              let lib = Bundle.main.path(forResource: "libnowplaying", ofType: "dylib") else { return }
        let p = Process(), out = Pipe(), inp = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = [script, lib]
        p.standardOutput = out; p.standardInput = inp; p.standardError = FileHandle.nullDevice
        out.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil; return }
            DispatchQueue.main.async { self?.receive(d) }
        }
        p.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.track = nil; self.input = nil; self.buffer = Data(); self.failures += 1
                if self.failures < 5 { DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.start() } }
            }
        }
        do { try p.run(); process = p; input = inp.fileHandleForWriting } catch { NSLog("NotClaw: helper failed: \(error)") }
    }

    private func receive(_ d: Data) {
        buffer.append(d)
        while let nl = buffer.firstIndex(of: 10) {
            let line = buffer[buffer.startIndex..<nl]
            if let o = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any] { apply(o) }
            buffer = Data(buffer[buffer.index(after: nl)...])
        }
    }

    private func apply(_ o: [String: Any]) {
        if let e = o["error"] { NSLog("NotClaw: \(e)"); return }
        failures = 0
        var t = Track()
        t.title = o["title"] as? String ?? ""; t.artist = o["artist"] as? String ?? ""
        t.album = o["album"] as? String ?? ""; t.bundle = o["bundle"] as? String ?? ""
        t.playing = o["playing"] as? Bool ?? false
        t.duration = o["duration"] as? Double ?? 0; t.elapsed = o["elapsed"] as? Double ?? 0
        t.rate = o["rate"] as? Double ?? 0
        if let s = o["timestamp"] as? Double { t.stamp = Date(timeIntervalSince1970: s) }
        if t != track { track = t }
        if let b = o["art"] as? String, let data = Data(base64Encoded: b), let img = NSImage(data: data) {
            artWork?.cancel()
            withAnimation(.smooth(duration: 0.35)) { art = img; tint = img.vividColor }
        } else if o["trackChanged"] != nil {
            // Keep the old cover briefly so it cross-fades instead of flashing empty.
            artWork?.cancel()
            let w = DispatchWorkItem { [weak self] in withAnimation { self?.art = nil; self?.tint = Color(white: 0.85) } }
            artWork = w
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: w)
        }
    }

    func send(_ command: String) { try? input?.write(contentsOf: Data((command + "\n").utf8)) }

    func seek(to seconds: Double) {
        track?.elapsed = seconds; track?.stamp = Date()
        send("seek \(seconds)")
    }

    func openSource() {
        guard let b = track?.bundle, let app = NSRunningApplication.runningApplications(withBundleIdentifier: b).first else { return }
        app.activate()
    }
}

extension NSImage {
    /// Average colour, pushed bright enough to read on black.
    var vividColor: Color {
        var px = [UInt8](repeating: 0, count: 4)
        guard let cg = cgImage(forProposedRect: nil, context: nil, hints: nil),
              let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return Color(white: 0.85) }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let c = NSColor(deviceRed: CGFloat(px[0]) / 255, green: CGFloat(px[1]) / 255, blue: CGFloat(px[2]) / 255, alpha: 1)
        return Color(hue: c.hueComponent, saturation: min(c.saturationComponent * 1.4, 0.75), brightness: max(c.brightnessComponent, 0.9))
    }
}
