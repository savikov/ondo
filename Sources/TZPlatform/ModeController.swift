import Foundation
import CoreGraphics
import AppKit
import TZCore

/// Idle ⇄ Armed. Watches the activation combo with a CGEventTap and, while Armed,
/// swallows mouse / scroll / gesture events so touches do not move the cursor.
public final class ModeController {
    /// Stamped on every event we post ourselves, so our own tap never swallows them.
    public static let marker: Int64 = 0x545A_4F4E

    public enum DisarmReason { case released, escape, permissionLost, cancelled }

    public var activation: ActivationCombo = .default { didSet { if oldValue != activation { forceDisarm() } } }
    public var sticky = false { didSet { if sticky != oldValue { forceDisarm() } } }
    public var onForceClick: (() -> Void)?
    var now: () -> Double = { ProcessInfo.processInfo.systemUptime }
    private var previousPress: Double?
    private var wasHeld = false
    public private(set) var isArmed = false
    public var onArm: (() -> Void)?
    public var onDisarm: ((DisarmReason) -> Void)?

    /// Settings windows use the trackpad normally, including while recording activation keys.
    public var isSuspended = false {
        didSet {
            guard isSuspended != oldValue else { return }
            resetPresses()
            if isSuspended, isArmed { disarm(.cancelled) }
            if !isSuspended { reevaluate(flags: currentFlags()) }
        }
    }

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var heldKey = false
    private var latched = false          // Esc pressed: stay Idle until the combo is released
    private var watchdog: Timer?

    public init() {}

    public var isRunning: Bool { tap != nil }

    // Event types we want. Raw values for gesture events are not in CGEventType.
    private static let swallowed: Set<UInt32> = {
        var s: Set<UInt32> = [
            CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp, .leftMouseDragged,
            .rightMouseDown, .rightMouseUp, .rightMouseDragged,
            .otherMouseDown, .otherMouseUp, .otherMouseDragged, .scrollWheel,
        ].reduce(into: Set<UInt32>()) { $0.insert($1.rawValue) }
        for raw: UInt32 in [18, 19, 20, 29, 30, 31, 32, 33, 34, 37] { s.insert(raw) } // gesture family
        return s
    }()

    /// Needs Input Monitoring + Accessibility. Returns false if the tap could not be created.
    @discardableResult
    public func start() -> Bool {
        guard tap == nil else { return true }
        var mask: CGEventMask = 0
        for t in [CGEventType.flagsChanged, .keyDown, .keyUp] { mask |= 1 << UInt64(t.rawValue) }
        for raw in ModeController.swallowed { mask |= 1 << UInt64(raw) }

        let callback: CGEventTapCallBack = { _, type, event, info in
            guard let info else { return Unmanaged.passUnretained(event) }
            let me = Unmanaged<ModeController>.fromOpaque(info).takeUnretainedValue()
            return me.handle(type: type, event: event)
        }
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                           options: .defaultTap, eventsOfInterest: mask,
                                           callback: callback,
                                           userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        tap = port
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        return true
    }

    public func stop() {
        resetPresses()
        if isArmed { disarm(.permissionLost) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil; source = nil
    }

    /// Forcibly leaves the mode (e.g. when the app quits or the editor opens).
    public func forceDisarm() {
        resetPresses()
        if isArmed { disarm(.cancelled) }
    }

    private func resetPresses() {
        previousPress = nil
        heldKey = false
        wasHeld = false
        latched = activation.keyCode == nil && modifiers(from: currentFlags()).isSuperset(of: activation.modifiers)
    }

    // MARK: Event handling (main thread)

    func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)
        if event.getIntegerValueField(.eventSourceUserData) == ModeController.marker { return pass }

        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            reevaluate(flags: currentFlags())     // we may have missed a key release
            return pass

        case .flagsChanged:
            reevaluate(flags: event.flags)
            return pass

        case .keyDown, .keyUp:
            let code = Int(event.getIntegerValueField(.keyboardEventKeycode))
            let down = type == .keyDown
            if isArmed, down, code == KeyCodes.escape {
                previousPress = nil
                latched = wasHeld
                disarm(.escape)
                return nil
            }
            if let k = activation.keyCode, code == k {
                let repeatEvent = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
                if !repeatEvent { heldKey = down }
                let wasArmed = isArmed
                reevaluate(flags: event.flags)
                return (wasArmed || isArmed || (sticky && !isSuspended && modifiers(from: event.flags).isSuperset(of: activation.modifiers))) ? nil : pass
            }
            return pass

        default:
            if isArmed, type.rawValue == 29 || type.rawValue == 34,
               let e = NSEvent(cgEvent: event), e.type == .pressure, e.stage == 2 {
                onForceClick?()
            }
            return (isArmed && ModeController.swallowed.contains(type.rawValue)) ? nil : pass
        }
    }

    private func currentFlags() -> CGEventFlags { CGEventSource.flagsState(.combinedSessionState) }

    private func modifiers(from f: CGEventFlags) -> ModifierSet {
        var m: ModifierSet = []
        if f.contains(.maskShift) { m.insert(.shift) }
        if f.contains(.maskControl) { m.insert(.control) }
        if f.contains(.maskAlternate) { m.insert(.option) }
        if f.contains(.maskCommand) { m.insert(.command) }
        if f.contains(.maskSecondaryFn) { m.insert(.function) }
        return m
    }

    private func reevaluate(flags: CGEventFlags) {
        guard activation.isValid else { if isArmed { disarm(.released) }; return }
        let held = modifiers(from: flags).isSuperset(of: activation.modifiers)
        if !held { heldKey = false }
        let comboHeld = held && (activation.keyCode == nil || heldKey)
        if !comboHeld { latched = false }

        defer { wasHeld = comboHeld }
        if sticky {
            guard comboHeld, !wasHeld, !latched, !isSuspended else { return }
            let time = now()
            if let previousPress, time - previousPress <= 0.4 {
                self.previousPress = nil
                if isArmed { disarm(.released) } else { arm() }
            } else { previousPress = time }
            return
        }
        let want = comboHeld && !latched && !isSuspended
        if want && !isArmed { arm() }
        else if !want && isArmed { disarm(.released) }
    }

    private func arm() {
        isArmed = true
        // Safety net: if a key-up is ever lost, leave the mode within a quarter second.
        watchdog = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self, self.isArmed else { return }
            let held = self.modifiers(from: self.currentFlags()).isSuperset(of: self.activation.modifiers)
            if !self.sticky {
                if let code = self.activation.keyCode, let key = CGKeyCode(exactly: code),
                   !CGEventSource.keyState(.combinedSessionState, key: key) { self.heldKey = false }
                if !held || (self.activation.keyCode != nil && !self.heldKey) {
                    self.reevaluate(flags: self.currentFlags())
                }
            }
            if self.isArmed, !Permissions.accessibility || !Permissions.inputMonitoring { self.disarm(.permissionLost) }
        }
        onArm?()
    }

    private func disarm(_ reason: DisarmReason) {
        isArmed = false
        watchdog?.invalidate(); watchdog = nil
        onDisarm?(reason)
    }
}
