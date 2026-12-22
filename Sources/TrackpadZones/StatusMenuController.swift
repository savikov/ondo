import AppKit
import Combine
import SwiftUI
import TZPlatform

private final class MenuPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class MenuPresentation: ObservableObject {
    @Published var visible = false
    var anchor = UnitPoint.top
}

@MainActor
final class StatusMenuController: NSObject {
    private let model: AppModel
    private let showEditor: () -> Void
    private let item = NSStatusBar.system.statusItem(withLength: Trajectory.expanded.size.width)
    private let presentation = MenuPresentation()
    private let panel = MenuPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                  backing: .buffered, defer: true)
    private var observers = Set<AnyCancellable>()
    private var localMonitor: Any?
    private var globalMonitor: Any?
    private var transition: Task<Void, Never>?
    private var isOpen = false
    private var buttonProgress: CGFloat = 0

    private var buttonFrame: CGRect? {
        guard let button = item.button, let window = button.window else { return nil }
        return window.convertToScreen(button.convert(button.bounds, to: nil))
    }

    init(model: AppModel, showEditor: @escaping () -> Void) {
        self.model = model
        self.showEditor = showEditor
        super.init()
        let button = item.button
        button?.setAccessibilityLabel("Ondo")
        button?.setAccessibilityValue("Collapsed")
        button?.toolTip = "Ondo"
        button?.imageScaling = .scaleNone
        configureButton()
        model.$isArmed.sink { [weak self] armed in
            guard let self, !self.isOpen, self.buttonProgress == 0 else { return }
            self.item.button?.image = armed ? Trajectory.active : Trajectory.resting
        }.store(in: &observers)

        // A system menu can take key focus temporarily while a profile is selected.
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .merge(with: workspace.publisher(for: NSWorkspace.activeSpaceDidChangeNotification))
            .sink { [weak self] _ in self?.close() }
            .store(in: &observers)

        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .popUpMenu
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.setAccessibilityTitle("Ondo menu")
        let content = MenuContent(model: model, presentation: presentation, edit: { [weak self] in self?.edit() },
                                  dismiss: { [weak self] in self?.close() })
        let host = NSHostingView(rootView: AnimatedMenu(content: content, presentation: presentation,
                                                       resize: { [weak self] in self?.place(height: $0) }))
        host.sizingOptions = [.intrinsicContentSize]
        panel.contentView = host
    }

    private func place(height: CGFloat) {
        guard let anchor = buttonFrame, let screen = item.button?.window?.screen else { return }
        let frame = StatusMenuPlacement.frame(button: anchor, visible: screen.visibleFrame, height: ceil(height))
        presentation.anchor = UnitPoint(x: (anchor.midX - frame.minX) / frame.width, y: 0)
        panel.setFrame(frame, display: true)
    }

    private func configureButton() {
        #if compiler(>=6.4)
        if #available(macOS 27, *) {
            item.expandedInterfaceDelegate = self
            return
        }
        #endif
        item.button?.target = self
        item.button?.action = #selector(toggle)
    }

    @objc private func toggle() {
        if isOpen { close() } else { openMenu() }
    }

    private func openMenu() {
        guard !isOpen else { return }
        guard let host = panel.contentView else { return }
        model.setMenuOpen(true)
        model.refreshPermissions()
        place(height: host.fittingSize.height)
        panel.ignoresMouseEvents = false
        panel.makeKeyAndOrderFront(nil)
        item.button?.setAccessibilityValue("Expanded")
        monitorEvents()
        animate(opening: true)
    }

    private func close() {
        guard isOpen else { return }
        #if compiler(>=6.4)
        if #available(macOS 27, *), let session = item.expandedInterfaceSession {
            session.cancel()
            return
        }
        #endif
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        localMonitor = nil
        globalMonitor = nil
        panel.ignoresMouseEvents = true
        item.button?.setAccessibilityValue("Collapsed")
        animate(opening: false)
        model.setMenuOpen(false)
    }

    private func animate(opening: Bool) {
        transition?.cancel()
        isOpen = opening
        transition = Task { [weak self] in
            // Let the hosting view attach and draw its collapsed state before animating.
            if opening { try? await Task.sleep(for: .milliseconds(16)) }
            guard !Task.isCancelled, let self else { return }
            await self.runTransition(opening: opening)
        }
    }

    private func runTransition(opening: Bool) async {
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let duration = reduce ? 0.12 : (opening ? 0.4 : 0.28)
        let motion: Animation = opening ? .timingCurve(0.20, 0.64, 0.18, 1, duration: duration)
            : .timingCurve(0.42, 0, 0.45, 1, duration: duration)
        withAnimation(reduce ? .easeOut(duration: duration) : motion) {
            presentation.visible = opening
        }
        let start = ProcessInfo.processInfo.systemUptime
        let from = buttonProgress
        let to: CGFloat = opening ? 1 : 0
        let slide = (opening ? 0.24 : 0.26) * abs(to - from)
        while !reduce && !Task.isCancelled {
            let elapsed = ProcessInfo.processInfo.systemUptime - start
            guard elapsed < slide else { break }
            let t = elapsed / slide
            buttonProgress = from + (to - from) * t * t * (3 - 2 * t)
            item.button?.image = Trajectory.button(progress: buttonProgress)
            try? await Task.sleep(for: .milliseconds(16))
        }
        guard !Task.isCancelled else { return }
        buttonProgress = to
        if opening {
            item.button?.image = Trajectory.expanded
        } else {
            item.button?.image = model.isArmed ? Trajectory.active : Trajectory.resting
            let remaining = duration - (ProcessInfo.processInfo.systemUptime - start)
            if remaining > 0 { try? await Task.sleep(for: .seconds(remaining)) }
            guard !Task.isCancelled else { return }
            panel.orderOut(nil)
        }
    }

    private func edit() {
        close()
        showEditor()
    }

    private func monitorEvents() {
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] event in
            guard let self else { return }
            // Only the legacy button sends a toggle action after the global mouse down.
            if !Trajectory.usesSystemHighlight, event.type == .leftMouseDown {
                let point = event.window?.convertPoint(toScreen: event.locationInWindow) ?? event.locationInWindow
                if self.item.button?.window?.frame.contains(point) == true { return }
            }
            self.close()
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: clicks.union(.keyDown)) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown {
                guard event.window === self.panel else { return event }
                if event.keyCode == 53 { self.close(); return nil }
                if event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command {
                    switch event.charactersIgnoringModifiers {
                    case ",": self.edit(); return nil
                    case "q": NSApp.terminate(nil); return nil
                    default: break
                    }
                }
            } else if event.window !== self.panel && event.window !== self.item.button?.window {
                self.close()
            }
            return event
        }
    }
}

private struct AnimatedMenu: View {
    let content: MenuContent
    @ObservedObject var presentation: MenuPresentation
    let resize: (CGFloat) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        content
            .background {
                GeometryReader { proxy in
                    Color.clear.onChange(of: proxy.size.height) { resize($0) }
                }
            }
            .scaleEffect(presentation.visible || reduceMotion ? 1 : 0.32, anchor: presentation.anchor)
            .opacity(presentation.visible ? 1 : 0)
            .allowsHitTesting(presentation.visible)
            .accessibilityHidden(!presentation.visible)
    }
}

#if compiler(>=6.4)
@available(macOS 27, *)
extension StatusMenuController: @MainActor NSStatusItemExpandedInterfaceDelegate {
    func statusItem(_ statusItem: NSStatusItem, didBegin session: NSStatusItemExpandedInterfaceSession) {
        openMenu()
    }

    func statusItemDidEndExpandedInterfaceSession(_ statusItem: NSStatusItem, animated: Bool) {
        close()
    }
}
#endif
