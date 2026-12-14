import Foundation
import AppKit
import TZCore

/// Runs actions. Every action module is one entry in `registry`: a function taking the configured
/// reference and the dispatcher. New modules are added with `register(_:_:)` — the editor form comes
/// from `ActionCatalog`, so no editor changes are needed.
public final class ActionDispatcher {
    public typealias Executor = (ActionRef, ActionDispatcher, @escaping () -> Void) -> Void
    public var onProfile: ((UUID) -> Void)?
    var frontApp: () -> String? = { NSWorkspace.shared.frontmostApplication?.bundleIdentifier }
    private var generation = 0

    public private(set) var registry: [String: Executor] = [:]
    public let input = InputBuffer()
    public var onPageNavigation: ((PageNavigation) -> Void)?

    /// Called (at most every few seconds) when an action needs Accessibility and it is not granted.
    public var onPermissionMissing: (() -> Void)?
    private var lastPermissionNag: Date = .distantPast

    private var sliderLastRun: [UUID: Date] = [:]
    private var sliderPending: [UUID: DispatchWorkItem] = [:]

    public init() { registerBuiltins() }

    public func register(_ id: String, _ executor: @escaping (ActionRef, ActionDispatcher) -> Void) {
        registry[id] = { ref, dispatcher, done in executor(ref, dispatcher); done() }
    }

    func registerAsync(_ id: String, _ executor: @escaping Executor) { registry[id] = executor }

    public func cancelPending() {
        generation += 1
        sliderPending.values.forEach { $0.cancel() }
        sliderPending.removeAll()
    }

    public func run(_ ref: ActionRef) { run([ref]) }

    /// Each gesture owns its sequence. Asynchronous actions resume it on the main queue.
    public func run(_ actions: [ActionRef]) {
        run(actions[...], generation: generation)
    }

    private func run(_ actions: ArraySlice<ActionRef>, generation token: Int) {
        guard token == generation, let ref = actions.first else { return }
        let next = { [weak self] in
            guard actions.count > 1 else { return }
            DispatchQueue.main.async { [weak self] in
                self?.run(actions.dropFirst(), generation: token)
            }
        }
        let required = ref.string("onlyInApp")
        guard required.isEmpty || frontApp() == required,
              let exec = registry[ref.action] else { next(); return }
        if ActionCatalog.spec(for: ref.action)?.permission == .accessibility, !Permissions.accessibility {
            if Date().timeIntervalSince(lastPermissionNag) > 5 {
                lastPermissionNag = Date()
                onPermissionMissing?()
            }
            return
        }
        exec(ref, self, next)
    }

    func after(_ seconds: Double, perform: @escaping () -> Void) {
        let token = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            if self?.generation == token { perform() }
        }
    }

    // MARK: Sliders

    /// Applies a slider position (0...1) to its source.
    public func setSlider(_ zone: Zone, value: Double) {
        guard let cfg = zone.slider else { return }
        switch cfg.source {
        case .volume: SystemControls.setVolume(cfg.mapped(value) / 100)
        case .brightness: SystemControls.setBrightness(cfg.mapped(value) / 100)
        case .script: throttledScript(zone: zone, cfg: cfg, value: cfg.mapped(value))
        }
    }

    /// Current value (0...1) of a slider source, if it can be read.
    public func readSlider(_ cfg: SliderConfig) -> Double? {
        switch cfg.source {
        case .volume: return SystemControls.volume().map { cfg.position(for: $0 * 100) }
        case .brightness: return SystemControls.brightness().map { cfg.position(for: $0 * 100) }
        case .script: return nil  // Use the completion overload; never run a script on the caller's thread.
        }
    }

    /// Script reads run in the background and deliver their result on the main queue.
    public func readSlider(_ cfg: SliderConfig, completion: @escaping (Double?) -> Void) {
        guard cfg.source == .script else { completion(readSlider(cfg)); return }
        guard !cfg.getCommand.isEmpty else { completion(nil); return }
        ScriptRunner.run("/bin/zsh", ["-c", cfg.getCommand], timeout: 10) { output, code in
            guard code == 0, let value = Double(output), value.isFinite else { completion(nil); return }
            completion(cfg.position(for: value))
        }
    }

    private func throttledScript(zone: Zone, cfg: SliderConfig, value: Double) {
        guard !cfg.setCommand.isEmpty else { return }
        let text = ScriptRunner.format(value)
        let command = cfg.setCommand.replacingOccurrences(of: "{value}", with: text)
        let fire = { [weak self] in
            self?.sliderLastRun[zone.id] = Date()
            ScriptRunner.shell(command, env: ["TZ_VALUE": text])
        }
        sliderPending[zone.id]?.cancel()
        let elapsed = Date().timeIntervalSince(sliderLastRun[zone.id] ?? .distantPast)
        if elapsed >= 0.1 { sliderPending[zone.id] = nil; fire() }
        else {
            let item = DispatchWorkItem(block: fire)
            sliderPending[zone.id] = item
            DispatchQueue.main.asyncAfter(deadline: .now() + (0.1 - elapsed), execute: item)
        }
    }

    // MARK: Mode end

    /// What to do with the input field's text when the mode ends.
    public func finishInput(config: InputConfig?) {
        guard let config, !input.text.isEmpty else { return }
        let text = input.text
        switch config.onExit {
        case .type:
            if Permissions.accessibility {
                // Let the physical activation keys settle before typing.
                after(0.06) { KeyInjector.type(text) }
            }
        case .copy:
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        case .discard: break
        }
        if config.clearOnExit { input.clear() }
    }
}
