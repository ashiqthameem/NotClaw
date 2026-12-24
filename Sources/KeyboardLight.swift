import AppKit
import SwiftUI

@objc private protocol BrightnessClient {
    @objc(brightnessForKeyboard:) func brightness(forKeyboard id: UInt64) -> Float
    @objc(setBrightness:fadeSpeed:commit:forKeyboard:) func set(_ b: Float, fadeSpeed: Int32, commit: Bool, forKeyboard id: UInt64) -> Bool
    @objc(isAutoBrightnessEnabledForKeyboard:) func isAuto(forKeyboard id: UInt64) -> Bool
    @objc(enableAutoBrightness:forKeyboard:) func setAuto(_ on: Bool, forKeyboard id: UInt64) -> Bool
    @objc(isKeyboardBuiltIn:) func isBuiltIn(_ id: UInt64) -> Bool
}

/// The built-in keyboard's backlight, through macOS's private CoreBrightness framework.
final class KeyboardLight: ObservableObject {
    @Published private(set) var level = 0.0
    private var client: BrightnessClient?
    private var id: UInt64 = 0
    private var pulse: Timer?
    private var beforePulse = 0.0

    init() {
        guard Bundle(path: "/System/Library/PrivateFrameworks/CoreBrightness.framework")?.load() == true,
              let c = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else { return }
        let o = c.init(), list = Selector(("copyKeyboardBacklightIDs"))
        let needed = ["brightnessForKeyboard:", "setBrightness:fadeSpeed:commit:forKeyboard:", "isAutoBrightnessEnabledForKeyboard:",
                      "enableAutoBrightness:forKeyboard:", "isKeyboardBuiltIn:"]
        guard o.responds(to: list), needed.allSatisfy({ o.responds(to: NSSelectorFromString($0)) }),
              let ids = o.perform(list)?.takeRetainedValue() as? [NSNumber], !ids.isEmpty else { return }
        let k = unsafeBitCast(o, to: BrightnessClient.self)
        id = (ids.first { k.isBuiltIn($0.uint64Value) } ?? ids[0]).uint64Value
        client = k
        refresh()
    }

    var available: Bool { client != nil }
    var hardwareLevel: Double { client.map { Double($0.brightness(forKeyboard: id)) } ?? 0 }

    func refresh() {
        guard let c = client, pulse == nil else { return }
        let b = Double(c.brightness(forKeyboard: id))
        if abs(b - level) > 0.004 { level = b }
    }

    @discardableResult func set(_ value: Double, fade: Int32 = 0) -> Bool {
        guard let c = client else { return false }
        pulse?.invalidate(); pulse = nil
        level = value
        return c.set(Float(value), fadeSpeed: fade, commit: true, forKeyboard: id)
    }

    enum Mode: Double, CaseIterable {
        case off = 0, low = 0.125, high = 0.8           // low is two presses of the brightness key
        var name: String { self == .off ? "Off" : self == .low ? "Low" : "80 percent" }
    }
    /// The closest mode, since the keyboard keys and auto mode can pick levels in between.
    var mode: Mode { level < 0.02 ? .off : level < 0.45 ? .low : .high }

    /// Poking Clawd steps through the modes: off, low, 80%, and off again.
    func next() {
        refresh()                                       // the keyboard keys may have changed it
        let all = Mode.allCases
        set(all[(all.firstIndex(of: mode)! + 1) % all.count].rawValue, fade: 250)
    }

    // MARK: Celebration pulse

    /// Brightness over time, matched to Clawd: thump on landing, full at the confetti, then one beat per hop.
    /// Beats stay slower than three a second, the usual limit for flashing light.
    static func beat(_ t: Double, base: Double) -> Double? {
        let hop = Choreography.jumpEnd + 0.17
        let keys: [(Double, Double)] = [(0, base), (0.42, 0.04), (0.53, 0.6), (0.76, 0.04), (0.98, 1), (hop, 0.06), (hop + 0.2, 1), (hop + 0.4, 0.06),
                                        (hop + 0.6, 1), (hop + 0.8, 0.06), (hop + 1.0, 1), (hop + 1.7, base)]
        guard let n = keys.firstIndex(where: { $0.0 > t }), n > 0 else { return nil }
        let a = keys[n - 1], b = keys[n], q = (t - a.0) / (b.0 - a.0)
        return a.1 + (b.1 - a.1) * q * q * (3 - 2 * q)
    }

    func celebrate() {
        guard let c = client, pulse == nil, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        refresh(); beforePulse = level
        let start = Date()
        let timer = Timer(timeInterval: 1 / 40, repeats: true) { [weak self] _ in
            guard let self else { return }
            if let v = Self.beat(Date().timeIntervalSince(start), base: self.beforePulse) {
                _ = c.set(Float(v), fadeSpeed: 0, commit: false, forKeyboard: self.id)
            } else { self.endPulse() }
        }
        pulse = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    /// Puts the light back exactly where it was.
    func endPulse() { if pulse != nil { set(beforePulse) } }

    var auto: Bool {
        get { client?.isAuto(forKeyboard: id) ?? false }
        set { _ = client?.setAuto(newValue, forKeyboard: id); objectWillChange.send() }
    }
}
