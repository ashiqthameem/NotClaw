import CoreAudio
import IOBluetooth
import SwiftUI

/// Where the Mac's sound goes: AirPods, the Mac itself, or the Echo.
final class SoundOutput: NSObject, ObservableObject {
    enum Spot: CaseIterable {
        case airpods, mac, alexa
        var name: String { switch self { case .airpods: return "AirPods"; case .mac: return "Mac"; case .alexa: return "Alexa" } }
        func matches(_ device: String) -> Bool {
            let n = device.lowercased()
            switch self {
            case .airpods: return n.contains("airpods") && !n.contains("find my")      // "Find My" entries are other people's
            case .alexa: return n.contains("echo") || n.contains("alexa")
            case .mac: return false                                                    // found by being built in, not by name
            }
        }
    }
    @Published private(set) var current: Spot?
    @Published private(set) var joining: Spot?
    @Published private(set) var failed: Spot?
    private var timeout: DispatchWorkItem?
    private static let system = AudioObjectID(kAudioObjectSystemObject)

    override init() {
        super.init()
        for sel in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultOutputDevice] {
            var a = Self.address(sel)
            AudioObjectAddPropertyListenerBlock(Self.system, &a, .main) { [weak self] _, _ in self?.refresh() }
        }
        refresh()
    }

    static var dry = false                                    // tests: change the look, leave the sound alone
    func choose(_ spot: Spot) {
        if Self.dry { current = spot; return }
        timeout?.cancel(); failed = nil; joining = nil
        if let id = find(spot) { finish(spot, id); return }
        guard spot != .mac else { fail(spot); return }
        joining = spot                                         // not connected yet: ask Bluetooth, then wait for it to show up as a speaker
        let w = DispatchWorkItem { [weak self] in self?.fail(spot) }
        timeout = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 30, execute: w)
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        guard let d = paired.first(where: { spot.matches($0.name ?? "") }), d.openConnection(self) == kIOReturnSuccess else { fail(spot); return }
    }
    @objc func connectionComplete(_ device: IOBluetoothDevice?, status: IOReturn) {
        DispatchQueue.main.async { if status != kIOReturnSuccess, let j = self.joining, j.matches(device?.name ?? "") { self.fail(j) } }
    }

    private func refresh() {
        if let j = joining, let id = find(j) { finish(j, id) }
        let id = Self.read(Self.system, kAudioHardwarePropertyDefaultOutputDevice, AudioObjectID(0))
        let now = Spot.allCases.first { holds($0, id) }
        if now != current { withAnimation(.spring(response: 0.38, dampingFraction: 0.7)) { current = now } }
    }
    private func finish(_ spot: Spot, _ id: AudioObjectID) {
        timeout?.cancel(); joining = nil
        var a = Self.address(kAudioHardwarePropertyDefaultOutputDevice), id = id
        if AudioObjectSetPropertyData(Self.system, &a, 0, nil, UInt32(MemoryLayout<AudioObjectID>.size), &id) != noErr { fail(spot) }
    }
    private func fail(_ spot: Spot) {
        timeout?.cancel(); joining = nil; failed = spot
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { if self.failed == spot { self.failed = nil } }
    }

    // MARK: Core Audio

    private func find(_ spot: Spot) -> AudioObjectID? { Self.outputs().first { holds(spot, $0) } }
    private func holds(_ spot: Spot, _ id: AudioObjectID) -> Bool {
        let builtIn = Self.read(id, kAudioDevicePropertyTransportType, UInt32(0)) == kAudioDeviceTransportTypeBuiltIn
        return spot == .mac ? builtIn : !builtIn && spot.matches(Self.name(id))
    }
    private static func address(_ sel: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: sel, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    private static func read(_ id: AudioObjectID, _ sel: AudioObjectPropertySelector, _ fallback: UInt32) -> UInt32 {
        var a = address(sel), v = fallback, n = UInt32(4)
        return AudioObjectGetPropertyData(id, &a, 0, nil, &n, &v) == noErr ? v : fallback
    }
    private static func name(_ id: AudioObjectID) -> String {
        var a = address(kAudioObjectPropertyName), v: Unmanaged<CFString>?, n = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &a, 0, nil, &n, &v) == noErr else { return "" }
        return (v?.takeRetainedValue() as String?) ?? ""
    }
    /// Devices that can play sound, leaving out microphones.
    private static func outputs() -> [AudioObjectID] {
        var a = address(kAudioHardwarePropertyDevices), n = UInt32(0)
        guard AudioObjectGetPropertyDataSize(system, &a, 0, nil, &n) == noErr else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(n) / 4)
        guard AudioObjectGetPropertyData(system, &a, 0, nil, &n, &ids) == noErr else { return [] }
        return ids.filter {
            var o = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput), size = UInt32(0)
            return AudioObjectGetPropertyDataSize($0, &o, 0, nil, &size) == noErr && size > 0
        }
    }
}

/// Three tiny icons that drift out of the sound bars and hover around them. White is playing, grey is not.
struct SoundOrbit: View {
    static let radius: CGFloat = 34
    @ObservedObject var output: SoundOutput
    var out: Bool, done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var still

    /// Where each icon rests, measured from the middle of the bars: an arc from above, round the left, to below.
    static func spot(_ i: Int) -> CGSize {
        let a = (100 + 80 * Double(i)) * .pi / 180
        return CGSize(width: radius * cos(a), height: -radius * sin(a))
    }
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !out || still)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            ZStack {
                Circle().trim(from: 0.29, to: 0.71).stroke(.white.opacity(out ? 0.13 : 0), lineWidth: 0.8)        // a faint orbit they sit on
                    .frame(width: Self.radius * 2, height: Self.radius * 2).scaleEffect(out ? 1 : 0.4)
                    .animation(.spring(response: 0.42, dampingFraction: 0.75), value: out)
                ForEach(Array(SoundOutput.Spot.allCases.enumerated()), id: \.element) { i, spot in
                    let p = Self.spot(i), phase = Double(i) * 2.1
                    OrbitIcon(spot: spot, output: output)
                        .offset(x: still ? 0 : 0.6 * sin(t * 1.3 + phase), y: still ? 0 : 1.3 * sin(t * 1.9 + phase))            // barely there
                        .scaleEffect(out ? 1 : 0.15).opacity(out ? 1 : 0)
                        .offset(x: out ? p.width : 0, y: out ? p.height : 0)
                        .animation(.spring(response: out ? 0.44 : 0.28, dampingFraction: out ? 0.6 : 0.9).delay(Double(i) * (out ? 0.045 : 0.02)), value: out)
                }
            }
        }
        .allowsHitTesting(out).accessibilityHidden(!out)
        .onChange(of: output.current) { _, _ in if out { DispatchQueue.main.asyncAfter(deadline: .now() + 1.1, execute: done) } }     // picked: they float back in
    }
}

private struct OrbitIcon: View {
    var spot: SoundOutput.Spot
    @ObservedObject var output: SoundOutput
    @Local private var over = false
    @Local private var spin = false
    var body: some View {
        let on = output.current == spot, joining = output.joining == spot, failed = output.failed == spot
        Button { output.choose(spot) } label: {
            ZStack {
                Circle().fill(.black.opacity(0.4))
                Circle().fill(.white.opacity(on ? 0.96 : over ? 0.3 : 0.17))
                Circle().strokeBorder(.white.opacity(on ? 0 : 0.2), lineWidth: 0.6)
                if joining {
                    Circle().trim(from: 0, to: 0.3).stroke(.white, style: .init(lineWidth: 1.4, lineCap: .round)).padding(-2)
                        .rotationEffect(.degrees(spin ? 360 : 0)).animation(.linear(duration: 0.9).repeatForever(autoreverses: false), value: spin)
                        .onAppear { spin = true }.onDisappear { spin = false }
                }
                if failed { Text("!").font(.system(size: 13, weight: .bold)).foregroundStyle(.white) }
                else { Image(nsImage: Self.symbol(spot, on: on)) }
            }
            .frame(width: 24, height: 24)
            .shadow(color: .white.opacity(on ? 0.35 : 0), radius: 5)
            .scaleEffect(over ? 1.14 : 1)
            .contentShape(Circle().inset(by: -3))
        }
        .buttonStyle(.plain).pointerStyle(.link)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: on)
        .onHover { h in withAnimation(.spring(response: 0.28, dampingFraction: 0.55)) { over = h } }
        .accessibilityLabel(failed ? "Can’t reach \(spot.name)" : joining ? "Connecting \(spot.name)" : "Play sound on \(spot.name)").accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Apple's own symbols in two tones, drawn to a bitmap: as a live symbol the MacBook disappears on the white disc.
    private static var drawn: [String: NSImage] = [:]
    private static func symbol(_ spot: SoundOutput.Spot, on: Bool) -> NSImage {
        let name = switch spot { case .airpods: "airpods.gen4"; case .mac: "macbook"; case .alexa: "hifispeaker.fill" }
        if let i = drawn[name + "\(on)"] { return i }
        let look = NSImage.SymbolConfiguration(pointSize: spot == .mac ? 10 : 11.5, weight: .medium).applying(.init(hierarchicalColor: on ? NSColor(white: 0.12, alpha: 1) : .white))
        guard let s = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(look),
              let bits = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(s.size.width * 4), pixelsHigh: Int(s.size.height * 4), bitsPerSample: 8, samplesPerPixel: 4,
                                          hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return NSImage() }
        bits.size = s.size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bits)
        s.draw(in: CGRect(origin: .zero, size: s.size))
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: s.size); image.addRepresentation(bits)
        drawn[name + "\(on)"] = image
        return image
    }
}
