import Foundation
import CoreGraphics
import AppKit
import TZCore

/// Posts synthetic keyboard, mouse and media-key events.
/// Everything we post carries `ModeController.marker` so our own event tap lets it through.
public enum KeyInjector {
    /// A private source so the physically held activation modifiers (fn, control…) do not leak into posted events.
    private static let source: CGEventSource? = {
        let s = CGEventSource(stateID: .privateState)
        s?.userData = ModeController.marker
        return s
    }()

    static func cgFlags(_ m: ModifierSet) -> CGEventFlags {
        var f: CGEventFlags = []
        if m.contains(.shift) { f.insert(.maskShift) }
        if m.contains(.control) { f.insert(.maskControl) }
        if m.contains(.option) { f.insert(.maskAlternate) }
        if m.contains(.command) { f.insert(.maskCommand) }
        if m.contains(.function) { f.insert(.maskSecondaryFn) }
        return f
    }

    /// Keys and mouse go to the session tap so the physically held activation modifiers are not merged in;
    /// system-defined (media) events only work through the HID tap.
    private static func post(_ e: CGEvent?, hid: Bool = false) {
        guard let e else { return }
        e.setIntegerValueField(.eventSourceUserData, value: ModeController.marker)
        e.post(tap: hid ? .cghidEventTap : .cgSessionEventTap)
    }

    public static func press(_ combo: KeyCombo) {
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(combo.keyCode), keyDown: down)
            e?.flags = cgFlags(combo.modifiers)
            post(e)
        }
    }

    public static func type(_ text: String) {
        let units = Array(text.utf16)
        var i = 0
        while i < units.count {
            let chunk = Array(units[i..<min(i + 16, units.count)])
            for down in [true, false] {
                let e = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down)
                e?.flags = []
                e?.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: chunk)
                post(e)
            }
            i += 16
        }
    }

    // MARK: Mouse

    public static func cursorPosition() -> CGPoint { CGEvent(source: nil)?.location ?? .zero }

    public static func click(right: Bool, double: Bool) {
        let pos = cursorPosition()
        let (down, up, button): (CGEventType, CGEventType, CGMouseButton) =
            right ? (.rightMouseDown, .rightMouseUp, .right) : (.leftMouseDown, .leftMouseUp, .left)
        for n in 1...(double ? 2 : 1) {
            for type in [down, up] {
                let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: pos, mouseButton: button)
                e?.setIntegerValueField(.mouseEventClickState, value: Int64(n))
                post(e)
            }
        }
    }

    public static func scroll(dx: Int, dy: Int) {
        let e = CGEvent(scrollWheelEvent2Source: source, units: .line, wheelCount: 2,
                        wheel1: Int32(clamping: dy), wheel2: Int32(clamping: dx), wheel3: 0)
        post(e)
    }

    /// `x`, `y` are fractions of the display under the cursor.
    public static func moveCursor(x: Double, y: Double) {
        let pos = cursorPosition()
        var id = CGMainDisplayID()
        var count: UInt32 = 0
        var ids = [CGDirectDisplayID](repeating: 0, count: 1)
        if CGGetDisplaysWithPoint(pos, 1, &ids, &count) == .success, count > 0 { id = ids[0] }
        let b = CGDisplayBounds(id)
        CGWarpMouseCursorPosition(CGPoint(x: b.minX + b.width * min(max(x, 0), 1),
                                          y: b.minY + b.height * min(max(y, 0), 1)))
    }

    // MARK: Media keys

    // NX_KEYTYPE_* from IOKit/hidsystem/ev_keymap.h
    public enum MediaKey: Int32 {
        case playPause = 16, next = 17, previous = 18
        case illuminationUp = 21, illuminationDown = 22
    }

    public static func media(_ key: MediaKey) {
        for down in [true, false] {
            let state: Int32 = down ? 0xA : 0xB
            let data1 = Int((key.rawValue << 16) | (state << 8))
            let e = NSEvent.otherEvent(with: .systemDefined, location: .zero,
                                       modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)),
                                       timestamp: 0, windowNumber: 0, context: nil,
                                       subtype: 8, data1: data1, data2: -1)
            post(e?.cgEvent, hid: true)
        }
    }
}
