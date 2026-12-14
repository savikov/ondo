import AppKit
import SwiftUI
import TZCore

/// A click-through, non-activating panel that mirrors the trackpad on screen.
final class OverlayController {
    private let panel: NSPanel
    private let state: OverlayState
    private var hideWork: DispatchWorkItem?

    init(state: OverlayState) {
        self.state = state
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 560, height: 350),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.contentView = NSHostingView(rootView: OverlayView(state: state))
    }

    var isVisible: Bool { panel.isVisible }

    func show() {
        hideWork?.cancel()
        let style = state.profile.overlay
        let screen = targetScreen(for: style.position)
        let vf = screen.visibleFrame
        let width = min(max(240, style.width), vf.width - 16, (vf.height - 40) * state.profile.aspectRatio)
        let height = width / max(state.profile.aspectRatio, 0.3) + (state.profile.pages.count > 1 ? 24 : 0)
        let size = NSSize(width: width, height: height)

        var origin: NSPoint
        switch style.position {
        case .center:
            origin = NSPoint(x: vf.midX - size.width / 2, y: vf.midY - size.height / 2)
        case .bottomCenter:
            origin = NSPoint(x: vf.midX - size.width / 2, y: vf.minY + 40)
        case .nearCursor:
            let m = NSEvent.mouseLocation
            origin = NSPoint(x: m.x - size.width / 2, y: m.y - size.height - 24)
        }
        origin.x = min(max(origin.x, vf.minX + 8), vf.maxX - size.width - 8)
        origin.y = min(max(origin.y, vf.minY + 8), vf.maxY - size.height - 8)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)

        panel.appearance = {
            switch style.theme {
            case .system: return nil
            case .light: return NSAppearance(named: .aqua)
            case .dark: return NSAppearance(named: .darkAqua)
            }
        }()

        if style.animate && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.09
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.18, 0.82, 0.19, 1)
                panel.animator().alphaValue = 1
            }
        } else {
            panel.alphaValue = 1
            panel.orderFrontRegardless()
        }
    }

    func hide() {
        hideWork?.cancel()
        guard panel.isVisible else { return }
        if state.profile.overlay.animate && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.14
                ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                panel.animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                // A new arm may have happened during the fade.
                if self?.panel.alphaValue == 0 { self?.panel.orderOut(nil) }
            })
        } else {
            panel.orderOut(nil)
        }
    }

    private func targetScreen(for position: OverlayPosition) -> NSScreen {
        if position == .nearCursor {
            let m = NSEvent.mouseLocation
            if let s = NSScreen.screens.first(where: { NSMouseInRect(m, $0.frame, false) }) { return s }
        }
        return NSScreen.main ?? NSScreen.screens[0]
    }
}
