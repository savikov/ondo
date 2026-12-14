import Foundation
import AppKit
import ApplicationServices

/// Pure geometry for window snapping. All rects use a top-left origin (Accessibility coordinates).
public enum WindowSnap {
    public static func rect(for position: String, in v: CGRect) -> CGRect? {
        let hw = (v.width / 2).rounded(.down), hh = (v.height / 2).rounded(.down)
        switch position {
        case "left": return CGRect(x: v.minX, y: v.minY, width: hw, height: v.height)
        case "right": return CGRect(x: v.minX + hw, y: v.minY, width: v.width - hw, height: v.height)
        case "top": return CGRect(x: v.minX, y: v.minY, width: v.width, height: hh)
        case "bottom": return CGRect(x: v.minX, y: v.minY + hh, width: v.width, height: v.height - hh)
        case "topLeft": return CGRect(x: v.minX, y: v.minY, width: hw, height: hh)
        case "topRight": return CGRect(x: v.minX + hw, y: v.minY, width: v.width - hw, height: hh)
        case "bottomLeft": return CGRect(x: v.minX, y: v.minY + hh, width: hw, height: v.height - hh)
        case "bottomRight": return CGRect(x: v.minX + hw, y: v.minY + hh, width: v.width - hw, height: v.height - hh)
        case "maximize": return v
        case "center":
            let w = (v.width * 0.6).rounded(), h = (v.height * 0.7).rounded()
            return CGRect(x: v.minX + (v.width - w) / 2, y: v.minY + (v.height - h) / 2, width: w, height: h)
        default: return nil
        }
    }
}

/// Moves the focused window of the frontmost app through the Accessibility API.
public enum WindowManager {
    private static func focusedWindow() -> AXUIElement? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let el = AXUIElementCreateApplication(app.processIdentifier)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXFocusedWindowAttribute as CFString, &value) == .success,
              let value else { return nil }
        return (value as! AXUIElement)
    }

    private static func frame(of w: AXUIElement) -> CGRect? {
        var p: CFTypeRef?, s: CFTypeRef?
        guard AXUIElementCopyAttributeValue(w, kAXPositionAttribute as CFString, &p) == .success,
              AXUIElementCopyAttributeValue(w, kAXSizeAttribute as CFString, &s) == .success,
              let p, let s else { return nil }
        var pt = CGPoint.zero, sz = CGSize.zero
        AXValueGetValue(p as! AXValue, .cgPoint, &pt)
        AXValueGetValue(s as! AXValue, .cgSize, &sz)
        return CGRect(origin: pt, size: sz)
    }

    private static func set(_ w: AXUIElement, frame f: CGRect) {
        var size = f.size, origin = f.origin
        // Size → position → size: some apps clamp the size to the screen they are currently on.
        if let sv = AXValueCreate(.cgSize, &size) { AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, sv) }
        if let pv = AXValueCreate(.cgPoint, &origin) { AXUIElementSetAttributeValue(w, kAXPositionAttribute as CFString, pv) }
        if let sv = AXValueCreate(.cgSize, &size) { AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, sv) }
    }

    /// Visible area of every screen in top-left coordinates.
    private static func visibleFrames() -> [CGRect] {
        guard let primary = NSScreen.screens.first else { return [] }
        let h = primary.frame.height
        return NSScreen.screens.map { s in
            let v = s.visibleFrame
            return CGRect(x: v.minX, y: h - v.maxY, width: v.width, height: v.height)
        }
    }

    private static func screenIndex(containing r: CGRect, in frames: [CGRect]) -> Int {
        let c = CGPoint(x: r.midX, y: r.midY)
        if let i = frames.firstIndex(where: { $0.contains(c) }) { return i }
        return 0
    }

    public static func snap(_ position: String) {
        guard let w = focusedWindow(), let f = frame(of: w) else { return }
        let frames = visibleFrames()
        guard !frames.isEmpty, let target = WindowSnap.rect(for: position, in: frames[screenIndex(containing: f, in: frames)]) else { return }
        set(w, frame: target)
    }

    /// Moves the window to the next display, keeping its relative position and size.
    public static func moveToNextScreen() {
        guard let w = focusedWindow(), let f = frame(of: w) else { return }
        let frames = visibleFrames()
        guard frames.count > 1 else { return }
        let i = screenIndex(containing: f, in: frames)
        let from = frames[i], to = frames[(i + 1) % frames.count]
        let rx = (f.minX - from.minX) / from.width, ry = (f.minY - from.minY) / from.height
        let rw = f.width / from.width, rh = f.height / from.height
        set(w, frame: CGRect(x: to.minX + rx * to.width, y: to.minY + ry * to.height,
                             width: rw * to.width, height: rh * to.height))
    }
}
