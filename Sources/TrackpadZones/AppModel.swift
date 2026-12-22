import SwiftUI
import AppKit
import Carbon.HIToolbox
import TZCore
import TZPlatform

/// Wires everything together: ModeController → TouchSource → ZoneEngine → ActionDispatcher / Overlay.
final class AppModel: ObservableObject {
    @Published private(set) var library: ProfileLibrary
    @Published private(set) var profile: Profile
    @Published private(set) var excluded = false
    @Published private(set) var saveError: String?
    private(set) var loadFailed = false
    private var workspaceObservers: [NSObjectProtocol] = []
    private var nextStatus: [UUID: Double] = [:]
    private var pendingStatus: [UUID: UUID] = [:]
    private var lastFeedback = -1.0

    var activationHint: String {
        (profile.tuning.sticky == true ? "Double-press " : "Hold ") + profile.activation.display
    }
    @Published private(set) var currentPageID: UUID
    @Published private(set) var isArmed = false
    @Published private(set) var accessibilityGranted = Permissions.accessibility
    @Published private(set) var inputMonitoringGranted = Permissions.inputMonitoring
    @Published private(set) var deviceCount = 0
    @Published private(set) var tapRunning = false
    @Published var enabled = true { didSet { applyEnabled() } }
    @Published var editorPreviewEnabled = false { didSet { updateEditorPreview() } }
    @Published var lastMessage: String?

    let overlayState = OverlayState()
    let editorPreviewState = TouchPreviewState()
    private let mode = ModeController()
    private let touches = TouchSource()
    private let engine: ZoneEngine
    private let dispatcher = ActionDispatcher()
    private lazy var overlay = OverlayController(state: overlayState)
    private lazy var setupWindow = SetupWindowController(model: self)

    private var tickTimer: Timer?
    private var statusTimer: Timer?
    private var permissionTimer: Timer?
    private var saveWork: DispatchWorkItem?
    private var previewing = false
    private var editorOpen = false
    private var menuOpen = false
    private var pendingSliderReads: [UUID: UUID] = [:]
    private var appObservers: [NSObjectProtocol] = []

    init() {
        let loaded: ProfileLibrary
        do { loaded = try ProfileStore.load() }
        catch {
            loaded = ProfileLibrary(profile: Templates.defaultProfile())
            loadFailed = true
            saveError = "Cannot read profiles. Saving is disabled to protect the original file. Export edits separately. \(error.localizedDescription)"
        }
        library = loaded
        let p = loaded.profiles.first { $0.id == loaded.defaultID } ?? loaded.profiles[0]
        profile = p
        currentPageID = p.pages[0].id
        engine = ZoneEngine(profile: p)
        overlayState.profile = p
        overlayState.pageID = currentPageID
        dispatcher.input.maxLength = p.inputConfig?.maxLength ?? 24
        mode.activation = p.activation
        mode.sticky = p.tuning.sticky == true
        mode.onForceClick = { [weak self] in self?.engine.forceClick() }
        dispatcher.onProfile = { [weak self] id in self?.chooseProfile(id) }

        engine.onEvent = { [weak self] in self?.handle($0) }
        dispatcher.input.onChange = { [weak self] in
            guard let self else { return }
            self.overlayState.inputText = self.dispatcher.input.text
        }
        dispatcher.onPermissionMissing = { [weak self] in
            self?.lastMessage = "Accessibility access is needed to run this action."
            self?.refreshPermissions()
        }
        dispatcher.onPageNavigation = { [weak self] navigation in
            guard let self, let id = self.profile.destination(for: navigation, from: self.currentPageID) else { return }
            self.selectPage(id)
        }
        mode.onArm = { [weak self] in self?.armed() }
        mode.onDisarm = { [weak self] reason in self?.disarmed(reason) }
        touches.onFrame = { [weak self] points, time in self?.frame(points, time: time) }

        mode.isSuspended = NSApp?.isActive ?? false
        let notifications = NotificationCenter.default
        appObservers.append(notifications.addObserver(forName: NSApplication.didFinishLaunchingNotification,
                                                      object: nil, queue: .main) { [weak self] _ in
            guard let self, self.needsOnboarding else { return }
            self.showSetup()
        })
        appObservers.append(notifications.addObserver(forName: NSApplication.didBecomeActiveNotification,
                                                      object: nil, queue: .main) { [weak self] _ in
            self?.dispatcher.cancelPending()
            self?.mode.isSuspended = true
            self?.updateEditorPreview()
            self?.refreshPermissions()
        })
        appObservers.append(notifications.addObserver(forName: NSApplication.didResignActiveNotification,
                                                      object: nil, queue: .main) { [weak self] _ in
            self?.updateEditorPreview()
            self?.updateSuspension()
        })
        appObservers.append(notifications.addObserver(forName: NSApplication.willTerminateNotification,
                                                      object: nil, queue: .main) { [weak self] _ in self?.flushSave() })
        let workspace = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(workspace.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                                        object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            self?.route(app)
        })
        workspaceObservers.append(workspace.addObserver(forName: NSWorkspace.willSleepNotification,
                                                        object: nil, queue: .main) { [weak self] _ in
            self?.dispatcher.cancelPending()
            self?.mode.forceDisarm()
        })
        workspaceObservers.append(workspace.addObserver(forName: NSWorkspace.didWakeNotification,
                                                        object: nil, queue: .main) { [weak self] _ in
            self?.restartDevices()
        })
        startServices()
        route(NSWorkspace.shared.frontmostApplication)
        if ProcessInfo.processInfo.environment["TZ_CHECK_SETUP"] == "1" {
            let status = "AX=\(accessibilityGranted) IM=\(inputMonitoringGranted) devices=\(deviceCount) tap=\(tapRunning)"
            FileHandle.standardError.write(Data((status + "\n").utf8))
        }
        // Permissions change while the app runs (user flips the switch in System Settings).
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.touches.devicesChanged { self.restartDevices() }
            else { self.refreshPermissions() }
        }
    }

    deinit {
        for observer in workspaceObservers { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        for observer in appObservers { NotificationCenter.default.removeObserver(observer) }
    }

    // MARK: Services

    private func startServices() {
        if TouchSource.isAvailable { deviceCount = touches.start() }
        refreshPermissions()
    }

    private func restartDevices() {
        mode.forceDisarm()
        touches.stop()
        startServices()
        updateEditorPreview()
    }

    func refreshPermissions() {
        let ax = Permissions.accessibility, im = Permissions.inputMonitoring
        if ax != accessibilityGranted { accessibilityGranted = ax }
        if im != inputMonitoringGranted { inputMonitoringGranted = im }
        if touches.deviceCount != deviceCount { deviceCount = touches.deviceCount }
        if deviceCount == 0, TouchSource.isAvailable { deviceCount = touches.start() }

        // The event tap can only be created once the permissions are in place.
        if enabled, ax, im, deviceCount > 0, !mode.isRunning { mode.start() }
        if mode.isRunning != tapRunning { tapRunning = mode.isRunning }
        if (!ax || !im || deviceCount == 0), mode.isRunning {
            dispatcher.cancelPending()
            mode.stop(); tapRunning = false
        }
    }

    private func applyEnabled() {
        if enabled { refreshPermissions() }
        else {
            dispatcher.cancelPending()
            mode.stop()
            tapRunning = false
        }
    }

    var needsOnboarding: Bool {
        !(accessibilityGranted && inputMonitoringGranted) || !TouchSource.isAvailable || deviceCount == 0
    }

    func showSetup() {
        refreshPermissions()
        setupWindow.showWindow(nil)
        setupWindow.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func revealApp() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    func restart() {
        let url = Bundle.main.bundleURL
        guard url.pathExtension == "app" else {
            lastMessage = "Open the built Ondo.app before restarting."
            return
        }
        flushSave()
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { [weak self] _, error in
            DispatchQueue.main.async {
                if let error { self?.lastMessage = "Restart failed: \(error.localizedDescription)" }
                else { NSApp.terminate(nil) }
            }
        }
    }

    // MARK: Mode lifecycle

    private func armed() {
        isArmed = true
        touches.isActive = false
        engine.cancelAll()
        engine.setPage(profile.pages[0].id)
        currentPageID = engine.pageID
        overlayState.pageID = currentPageID
        pendingSliderReads.removeAll()
        dispatcher.input.maxLength = profile.inputConfig?.maxLength ?? 24
        overlayState.inputText = dispatcher.input.text
        touches.isActive = true
        overlayState.snapshot = engine.snapshot
        overlay.show()
        startLiveValues()
    }

    private func disarmed(_ reason: ModeController.DisarmReason) {
        isArmed = false
        pendingSliderReads.removeAll()
        touches.isActive = previewing
        engine.cancelAll()        // unfinished gestures are dropped without firing
        tickTimer?.invalidate(); tickTimer = nil
        stopLiveValues()
        overlayState.snapshot = engine.snapshot
        overlay.hide()
        if reason == .released { dispatcher.finishInput(config: profile.inputConfig) }
        else { dispatcher.cancelPending(); dispatcher.input.clear() }
        overlayState.inputText = dispatcher.input.text
    }

    // MARK: Touches

    private func frame(_ points: [TouchPoint], time: Double) {
        guard isArmed || previewing else { return }
        engine.process(touches: points, time: time)
        let snap = engine.snapshot
        if isArmed { overlayState.snapshot = snap }
        if previewing { editorPreviewState.snapshot = snap }
        updateTicking()
    }

    private func updateTicking() {
        if engine.needsTick, tickTimer == nil {
            tickTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
                guard let self else { return }
                self.engine.tick(time: ProcessInfo.processInfo.systemUptime)
                if !self.engine.needsTick { self.tickTimer?.invalidate(); self.tickTimer = nil }
            }
        }
    }

    private func handle(_ event: EngineEvent) {
        switch event {
        case .fire(let actions, _, _, _):
            if isArmed { feedback(); dispatcher.run(actions) }   // the editor preview only highlights
        case .slider(let id, let value):
            guard isArmed, let zone = profile.zones.first(where: { $0.id == id }) else { return }
            if !overlayState.snapshot.pressed.contains(where: { $0.zoneID == id }) { feedback() }
            pendingSliderReads[id] = nil
            dispatcher.setSlider(zone, value: value)
        }
    }

    private func feedback() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastFeedback >= 0.06 else { return }
        lastFeedback = now
        if profile.tuning.haptic == true {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        if profile.tuning.sound == true { NSSound(named: "Tink")?.play() }
    }

    // MARK: Live values

    private func stopLiveValues() {
        statusTimer?.invalidate(); statusTimer = nil
        pendingStatus.removeAll()
        nextStatus.removeAll()
        overlayState.statusTexts = [:]
    }

    private func startLiveValues() {
        stopLiveValues()
        refreshSliders()
        refreshStatus()
    }

    private func refreshSliders() {
        for z in profile.zones(on: currentPageID) where z.kind == .slider {
            guard let cfg = z.slider else { continue }
            let token = UUID()
            pendingSliderReads[z.id] = token
            dispatcher.readSlider(cfg) { [weak self] value in
                guard let self, self.isArmed, self.pendingSliderReads[z.id] == token else { return }
                self.pendingSliderReads[z.id] = nil
                guard let value else { return }
                self.engine.setSliderValue(z.id, value)
                self.overlayState.snapshot = self.engine.snapshot
            }
        }
    }

    private func refreshStatus() {
        let now = ProcessInfo.processInfo.systemUptime
        let visibleZones = profile.zones(on: currentPageID)
        for z in visibleZones where z.kind == .status {
            guard let cfg = z.status, (nextStatus[z.id] ?? 0) <= now else { continue }
            nextStatus[z.id] = now + max(0.5, cfg.interval)
            switch cfg.source {
            case .time:
                let f = DateFormatter(); f.dateFormat = cfg.format
                overlayState.statusTexts[z.id] = f.string(from: Date())
            case .volume:
                overlayState.statusTexts[z.id] = SystemControls.volume().map { "\(Int($0 * 100))%" } ?? "—"
            case .brightness:
                overlayState.statusTexts[z.id] = SystemControls.brightness().map { "\(Int($0 * 100))%" } ?? "—"
            case .frontApp:
                overlayState.statusTexts[z.id] = NSWorkspace.shared.frontmostApplication?.localizedName ?? "—"
            case .keyboard:
                let source = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
                if let name = TISGetInputSourceProperty(source, kTISPropertyLocalizedName) {
                    overlayState.statusTexts[z.id] = Unmanaged<CFString>.fromOpaque(name).takeUnretainedValue() as String
                }
            case .script, .track:
                let id = z.id
                guard pendingStatus[id] == nil else { continue }
                let track = cfg.source == .track
                if track, NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").isEmpty {
                    overlayState.statusTexts[id] = "—"
                    continue
                }
                let script = track ? #"tell application "Music" to get name of current track"# : cfg.command
                guard !script.isEmpty else { continue }
                let token = UUID()
                pendingStatus[id] = token
                ScriptRunner.run(track ? "/usr/bin/osascript" : "/bin/zsh", [track ? "-e" : "-c", script],
                                 timeout: 5) { [weak self] out, code in
                    guard let self, self.pendingStatus[id] == token else { return }
                    self.pendingStatus[id] = nil
                    self.overlayState.statusTexts[id] = code == 0 ? String(out.prefix(80)) : (track ? "Track unavailable" : "Script failed")
                }
            }
        }
        let held = Set(engine.snapshot.pressed.map(\.zoneID))
        for z in visibleZones where z.kind == .slider && z.slider?.source != .script {
            let due = nextStatus[z.id]
            guard (due ?? 0) <= now else { continue }
            nextStatus[z.id] = now + 1
            if due != nil, !held.contains(z.id), let cfg = z.slider, let v = dispatcher.readSlider(cfg) {
                engine.setSliderValue(z.id, v)
                overlayState.snapshot = engine.snapshot
            }
        }
        if let next = nextStatus.values.min() {
            statusTimer = Timer.scheduledTimer(withTimeInterval: max(0.01, next - ProcessInfo.processInfo.systemUptime),
                                               repeats: false) { [weak self] _ in self?.refreshStatus() }
        }
    }

    // MARK: Profile routing

    private func route(_ app: NSRunningApplication?) {
        guard let app, app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        let id = library.target(for: app.bundleIdentifier)
        excluded = id == nil
        updateSuspension()
        if let id { activateProfile(id) }
        else { dispatcher.cancelPending() }
    }

    private func activateProfile(_ id: UUID) {
        guard id != profile.id, let next = library.profiles.first(where: { $0.id == id }) else { return }
        mode.forceDisarm()
        dispatcher.cancelPending()
        dispatcher.input.clear()
        update(next)
        selectPage(next.pages[0].id)
    }

    func chooseProfile(_ id: UUID) {
        guard library.profiles.contains(where: { $0.id == id }) else { return }
        library.defaultID = id
        activateProfile(id)
        scheduleSave()
    }

    func addProfile(_ imported: Profile? = nil) {
        var next = imported ?? Profile(name: "Profile \(library.profiles.count + 1)")
        if library.profiles.contains(where: { $0.id == next.id }) { next.id = UUID() }
        library.profiles.append(next)
        chooseProfile(next.id)
    }

    func deleteProfile() {
        library.remove(profile.id)
        activateProfile(library.defaultID)
        scheduleSave()
    }

    func assign(_ bundle: String, to id: UUID?) {
        library.assign(bundle, to: id)
        scheduleSave()
    }

    func exclude(_ bundle: String, _ value: Bool) {
        if value { library.excluded.insert(bundle) } else { library.excluded.remove(bundle) }
        scheduleSave()
    }

    // MARK: Editor support

    func selectPage(_ id: UUID) {
        guard engine.setPage(id) else { return }
        currentPageID = id
        overlayState.pageID = id
        pendingSliderReads.removeAll()
        tickTimer?.invalidate(); tickTimer = nil
        editorPreviewState.snapshot = engine.snapshot
        overlayState.snapshot = engine.snapshot
        if isArmed { startLiveValues() }
    }

    func setMenuOpen(_ open: Bool) {
        menuOpen = open
        if open { dispatcher.cancelPending() }
        updateSuspension()
    }

    private func updateSuspension() {
        mode.isSuspended = menuOpen || excluded || (NSApp?.isActive ?? false)
    }

    func setEditorOpen(_ on: Bool) {
        editorOpen = on
        if !on { editorPreviewEnabled = false }
        updateEditorPreview()
    }

    /// Only the canvas observes live touches; menus and settings do not update on every frame.
    private func updateEditorPreview() {
        let on = editorOpen && editorPreviewEnabled && (NSApp?.isActive ?? false)
        previewing = on
        touches.isActive = on || isArmed
        if !on { editorPreviewState.snapshot = EngineSnapshot(); if !isArmed { engine.cancelAll() } }
    }

    func update(_ newProfile: Profile) {
        pendingSliderReads.removeAll()
        guard let index = library.profiles.firstIndex(where: { $0.id == newProfile.id }) else { return }
        library.profiles[index] = newProfile
        profile = newProfile
        overlayState.profile = newProfile
        engine.setProfile(newProfile)
        currentPageID = engine.pageID
        overlayState.pageID = currentPageID
        editorPreviewState.snapshot = engine.snapshot
        overlayState.snapshot = engine.snapshot
        mode.activation = newProfile.activation
        mode.sticky = newProfile.tuning.sticky == true
        dispatcher.input.maxLength = newProfile.inputConfig?.maxLength ?? 24
        scheduleSave()
    }

    func mutate(_ change: (inout Profile) -> Void) {
        var p = profile
        change(&p)
        update(p)
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.flushSave() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func flushSave() {
        guard !loadFailed, saveWork != nil else { return }
        saveWork?.cancel()
        do { try ProfileStore.save(library); saveError = nil; saveWork = nil }
        catch { saveError = "Save failed: \(error.localizedDescription)" }
    }

    /// Shows the overlay for a few seconds without holding the combo (used by "Test overlay").
    func previewOverlay() {
        guard !isArmed else { return }
        var preview = EngineSnapshot()
        for zone in profile.zones(on: currentPageID) where zone.kind == .slider {
            guard let config = zone.slider, config.source != .script else { continue }
            preview.sliderValues[zone.id] = dispatcher.readSlider(config)
        }
        overlayState.snapshot = preview
        overlay.show()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            if self?.isArmed == false { self?.overlay.hide() }
        }
    }

    // MARK: Import / export

    func exportProfile() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(profile.name).tzprofile.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try ProfileCodec.encode(profile).write(to: url, options: .atomic) }
        catch { lastMessage = "Export failed: \(error.localizedDescription)" }
    }

    func importProfile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let p = try ProfileCodec.decode(Data(contentsOf: url))
            let actions = ActionCatalog.actionsForImportReview(in: p)
            if !actions.isEmpty {
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = "Review actions before importing"
                alert.informativeText = "Profiles can send keystrokes, open files, make requests or run commands. Only import profiles you trust."
                let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 430, height: 190))
                scroll.hasVerticalScroller = true
                let review = NSTextView(frame: scroll.contentView.bounds)
                review.isEditable = false
                review.isVerticallyResizable = true
                review.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
                review.string = actions.enumerated().map { index, ref in
                    let details = ref.params.keys.sorted().map { "\($0) = \(ref.string($0))" }
                    return (["\(index + 1). \(ref.action)"] + details).joined(separator: "\n")
                }.joined(separator: "\n\n")
                scroll.documentView = review
                alert.accessoryView = scroll
                alert.addButton(withTitle: "Cancel")
                alert.addButton(withTitle: "Import anyway")
                guard alert.runModal() == .alertSecondButtonReturn else { return }
            }
            addProfile(p)
        } catch {
            lastMessage = "Import failed: \(error.localizedDescription)"
        }
    }
}
