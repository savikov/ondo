import SwiftUI
import AppKit
import TZCore

/// Captures the next key press (with modifiers) and returns it as "cmd+shift+4".
struct KeyComboRecorder: View {
    var onRecord: (String) -> Void
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        Button(recording ? "Press keys…" : "Record") { recording ? stop() : start() }
            .buttonStyle(.bordered).controlSize(.small)
            .onDisappear { stop() }
    }

    private func start() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            guard let name = KeyCodes.name(for: Int(e.keyCode)) else { stop(); return nil }
            var parts: [String] = []
            let f = e.modifierFlags
            if f.contains(.function) && !isArrowOrFunctionKey(e) { parts.append("fn") }
            if f.contains(.control) { parts.append("ctrl") }
            if f.contains(.option) { parts.append("opt") }
            if f.contains(.shift) { parts.append("shift") }
            if f.contains(.command) { parts.append("cmd") }
            parts.append(name)
            onRecord(parts.joined(separator: "+"))
            stop()
            return nil
        }
    }

    // Arrow keys and F-keys carry the fn flag on their own.
    private func isArrowOrFunctionKey(_ e: NSEvent) -> Bool {
        [123, 124, 125, 126, 115, 116, 117, 119, 121].contains(Int(e.keyCode))
            || (KeyCodes.name(for: Int(e.keyCode))?.hasPrefix("f") == true && (KeyCodes.name(for: Int(e.keyCode))?.count ?? 0) > 1
                && Int(String(KeyCodes.name(for: Int(e.keyCode))!.dropFirst())) != nil)
    }

    private func stop() {
        recording = false
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
    }
}

/// Records the activation combo: hold the modifiers (optionally plus one key), then let go.
struct ActivationRecorder: View {
    @Binding var combo: ActivationCombo
    @State private var recording = false
    @State private var monitor: Any?
    @State private var held: ModifierSet = []
    @State private var peak: ModifierSet = []
    @State private var key: Int?

    var body: some View {
        HStack {
            Text(recording ? (peak.isEmpty && key == nil ? "Hold the keys…" : ActivationCombo(modifiers: peak, keyCode: key).display)
                           : combo.display)
                .font(.system(.body, design: .rounded).weight(.semibold))
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 6).fill(recording ? Studio.signal.opacity(0.25) : Color.secondary.opacity(0.15)))
            Button(recording ? "Cancel" : "Change…") { recording ? stop() : start() }
        }
        .onDisappear { stop() }
    }

    private static func modifiers(_ f: NSEvent.ModifierFlags) -> ModifierSet {
        var m: ModifierSet = []
        if f.contains(.shift) { m.insert(.shift) }
        if f.contains(.control) { m.insert(.control) }
        if f.contains(.option) { m.insert(.option) }
        if f.contains(.command) { m.insert(.command) }
        if f.contains(.function) { m.insert(.function) }
        return m
    }

    private func start() {
        recording = true; peak = []; key = nil; held = []
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { e in
            if e.type == .keyDown {
                // A normal key joins the combo (arrow keys set fn on their own — ignore those).
                if KeyCodes.name(for: Int(e.keyCode)) != nil, !peak.isEmpty || !Self.modifiers(e.modifierFlags).isEmpty {
                    key = Int(e.keyCode)
                    peak.formUnion(Self.modifiers(e.modifierFlags).subtracting(.function).union(peak))
                }
                return nil
            }
            held = Self.modifiers(e.modifierFlags)
            peak.formUnion(held)
            if held.isEmpty {
                // Everything released: commit.
                let result = ActivationCombo(modifiers: peak, keyCode: key)
                if result.isValid { combo = result }
                stop()
            }
            return nil
        }
    }

    private func stop() {
        recording = false
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
    }
}
