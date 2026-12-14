import SwiftUI
import TZCore
import TZPlatform

struct EditorView: View {
    @ObservedObject var model: AppModel
    @StateObject private var store: EditorStore
    @State private var pageSettingsOpen = false
    @State private var templatesOpen = false
    @State private var deletingPage = false

    init(model: AppModel) {
        self.model = model
        _store = StateObject(wrappedValue: EditorStore(model: model))
    }

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                if let error = model.saveError {
                    HStack {
                        Text(error).font(.caption).foregroundStyle(.red)
                        if model.loadFailed { Button("Export…") { model.exportProfile() } }
                        else { Button("Retry") { model.flushSave() } }
                    }.padding(8)
                }
                pageBar
                CanvasView(store: store, model: model, state: model.editorPreviewState)
                    .overlay {
                        if templatesOpen {
                            ZStack(alignment: .bottomLeading) {
                                Color.clear.contentShape(Rectangle())
                                    .onTapGesture { templatesOpen = false }
                                    .accessibilityHidden(true)
                                templatePanel
                            }
                        }
                    }
                toolbar
                HStack {
                    Toggle("Live touches", isOn: $model.editorPreviewEnabled)
                        .toggleStyle(.switch).controlSize(.small)
                    Spacer()
                    Text(model.editorPreviewEnabled ? "Touch the trackpad to test · Actions paused" :
                         "Drag to draw a \(store.newKind.title.lowercased()) · Sample values")
                        .foregroundStyle(.secondary)
                }.font(.callout).padding(.horizontal, 22).padding(.vertical, 16)
            }
            .frame(minWidth: 560, maxWidth: .infinity)
            .background(Color(nsColor: .textBackgroundColor).opacity(0.55))

            SettingsPanel(store: store, model: model)
                .frame(minWidth: 360, idealWidth: 380, maxWidth: 420)
                .background(Color(nsColor: .windowBackgroundColor))
        }
        .tint(Studio.signal)
        .environmentObject(model)
        .onChange(of: model.profile.id) { _ in store.resetHistory() }
        .onChange(of: model.currentPageID) { _ in templatesOpen = false }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            templatesOpen = false
        }
        .onAppear { model.setEditorOpen(true) }
        .onDisappear { model.setEditorOpen(false); model.flushSave() }
        .background(KeyShortcuts(store: store))
    }

    private var pageBar: some View {
        HStack(spacing: 5) {
            if model.library.profiles.count > 1 {
                Text(model.profile.name).lineLimit(1).foregroundStyle(.secondary)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
            let title = model.profile.pages[store.pageIndex].name
            if model.profile.pages.count == 1 {
                Text(title).font(.title2.weight(.semibold)).lineLimit(1)
            } else {
                Menu {
                    ForEach(model.profile.pages) { page in
                        Button { store.selectPage(page.id) } label: {
                            if page.id == model.currentPageID { Label(page.name, systemImage: "checkmark") }
                            else { Text(page.name) }
                        }
                    }
                } label: {
                    Text(title).font(.title2.weight(.semibold)).lineLimit(1)
                }
                .menuStyle(.borderlessButton).frame(maxWidth: 220, alignment: .leading).tint(.primary)
                .accessibilityLabel("Page").accessibilityValue(title)
            }
            Spacer()
            Button { store.addPage() } label: { Image(systemName: "plus.rectangle.on.rectangle") }
                .help("Add page").accessibilityLabel("Add page")
            Button { pageSettingsOpen.toggle() } label: { Image(systemName: "ellipsis") }
                .help("Page settings").accessibilityLabel("Page settings")
                .popover(isPresented: $pageSettingsOpen) { pageSettings.buttonStyle(.automatic) }
            Divider().frame(height: 18).padding(.horizontal, 7)
            Button { model.previewOverlay() } label: { Image(systemName: "eye") }
                .buttonStyle(ToolKey(active: true, round: true))
                .help("Preview current page").accessibilityLabel("Preview current page")
        }
        .buttonStyle(ToolKey())
        .padding(.horizontal, 24).padding(.top, 18)
    }

    private var pageSettings: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Page settings").font(.headline)
            TextField("Name", text: Binding(get: { model.profile.pages[store.pageIndex].name }, set: { name in
                let id = model.currentPageID
                store.edit(key: "page-name-\(id)") { p in
                    if let i = p.pages.firstIndex(where: { $0.id == id }) { p.pages[i].name = name }
                }
            })).textFieldStyle(.roundedBorder)
            Text("The first page opens when you activate the panel.").font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("Move earlier") { store.movePage(by: -1) }.disabled(store.pageIndex == 0)
                Button("Move later") { store.movePage(by: 1) }.disabled(store.pageIndex == model.profile.pages.count - 1)
            }
            Divider()
            Button("Delete page…", role: .destructive) { deletingPage = true }
                .disabled(model.profile.pages.count == 1)
                .confirmationDialog("Delete this page and its \(store.zones.count) zones?", isPresented: $deletingPage) {
                    Button("Delete page", role: .destructive) { pageSettingsOpen = false; store.deletePage() }
                }
        }.padding(16).frame(width: 290)
    }

    private var templatePanel: some View {
        VStack(spacing: 8) {
            ForEach(Templates.all) { template in
                HStack(spacing: 8) {
                    Text(template.title).lineLimit(1).help(template.detail)
                    Spacer(minLength: 16)
                    Button("Replace") { apply(template, replace: true) }
                        .accessibilityLabel("Replace layout with \(template.title)")
                        .help("Replace the current page with \(template.title)")
                    Button("Add") { apply(template, replace: false) }
                        .accessibilityLabel("Add \(template.title) to layout")
                        .help("Add \(template.title) to the current page")
                }
            }
        }
        .buttonStyle(.bordered)
        .tint(.primary)
        .padding(14)
        .fixedSize()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
        .padding(.leading, 32)
        .padding(.bottom, 6)
    }

    private func apply(_ template: ProfileTemplate, replace: Bool) {
        templatesOpen = false
        store.applyTemplate(template, replace: replace)
    }

    private var toolbar: some View {
        HStack(spacing: 5) {
            Menu {
                Picker("Draw", selection: $store.newKind) {
                    ForEach(ZoneKind.allCases, id: \.self) { Label($0.title, systemImage: $0.symbol).tag($0) }
                }.pickerStyle(.inline)
            } label: {
                Label(store.newKind.title, systemImage: store.newKind.symbol)
            }.fixedSize().accessibilityLabel("Draw")
            Button { store.addZone(store.newKind) } label: { Image(systemName: "plus") }
                .help("Add zone").accessibilityLabel("Add zone")
            Divider().frame(height: 19).padding(.horizontal, 7)
            Button { templatesOpen.toggle() } label: {
                HStack(spacing: 5) {
                    Label("Templates", systemImage: "square.grid.2x2")
                    Image(systemName: templatesOpen ? "chevron.up" : "chevron.down").font(.caption2).accessibilityHidden(true)
                }.frame(height: 32).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(templatesOpen ? .cancelAction : nil)
            .fixedSize()

            Spacer()
            Button { store.snapToGrid.toggle() } label: { Image(systemName: "grid") }
                .buttonStyle(ToolKey(active: store.snapToGrid))
                .help("Snap to grid").accessibilityLabel("Snap to grid")
                .accessibilityValue(store.snapToGrid ? "On" : "Off")
            Button { store.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                .disabled(store.undoCount == 0).help("Undo").accessibilityLabel("Undo")
            Button { store.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                .disabled(store.redoCount == 0).help("Redo").accessibilityLabel("Redo")
        }
        .menuStyle(.borderlessButton)
        .tint(.primary)
        .buttonStyle(ToolKey())
        .padding(.leading, 14).padding(.trailing, 7).padding(.vertical, 7)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(.primary.opacity(0.07)))
        .padding(.horizontal, 20)
    }
}

/// ⌘Z / ⇧⌘Z / ⌫ for the editor.
private struct KeyShortcuts: View {
    @ObservedObject var store: EditorStore
    var body: some View {
        ZStack {
            Button("") { store.undo() }.keyboardShortcut("z", modifiers: .command)
            Button("") { store.redo() }.keyboardShortcut("z", modifiers: [.command, .shift])
            Button("") { store.duplicateSelected() }.keyboardShortcut("d", modifiers: .command)
        }.opacity(0).frame(width: 0, height: 0).allowsHitTesting(false)
    }
}

private struct SettingsPanel: View {
    @ObservedObject var store: EditorStore
    @ObservedObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let titles = ["Zones", "Overlay", "Profile"]
    @Namespace private var tabs
    @State private var tab = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                ForEach(titles.indices, id: \.self) { i in
                    Button { tab = i } label: {
                        Text(titles[i])
                            .font(.body.weight(.medium))
                            .foregroundStyle(tab == i ? .primary : .secondary)
                            .frame(maxWidth: .infinity, minHeight: 32)
                            .background {
                                if tab == i {
                                    RoundedRectangle(cornerRadius: 7)
                                        .fill(Color(nsColor: .textBackgroundColor))
                                        .shadow(color: .black.opacity(0.08), radius: 2, y: 1)
                                        .matchedGeometryEffect(id: "tab", in: tabs)
                                }
                            }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityAddTraits(tab == i ? .isSelected : [])
                }
            }
            .padding(3).background(.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: 9))
            .padding(16)

            ZStack {
                switch tab {
                case 0: InspectorView(store: store, model: model).transition(Studio.reveal)
                case 1: OverlaySettings(store: store).transition(Studio.reveal)
                default: ProfileSettings(store: store, model: model).transition(Studio.reveal)
                }
            }.frame(maxHeight: .infinity, alignment: .top)
        }
        .animation(reduceMotion || !model.profile.overlay.animate ? nil : Studio.settle, value: tab)
        .onChange(of: store.selection) { if $0 != nil { tab = 0 } }
    }
}

private struct OverlaySettings: View {
    @ObservedObject var store: EditorStore
    private func bind<T>(_ key: String, _ kp: WritableKeyPath<OverlayStyle, T>) -> Binding<T> {
        Binding(get: { store.profile.overlay[keyPath: kp] }, set: { v in store.edit(key: key) { $0.overlay[keyPath: kp] = v } })
    }
    var body: some View {
        Form {
            Picker("Position", selection: bind("pos", \.position)) {
                ForEach(OverlayPosition.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Picker("Theme", selection: bind("theme", \.theme)) {
                Text("Dark").tag(OverlayTheme.dark); Text("Light").tag(OverlayTheme.light); Text("System").tag(OverlayTheme.system)
            }
            Picker("Zone borders", selection: bind("borders", \.borders)) {
                ForEach(BorderVisibility.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            LabeledContent("Size \(Int(store.profile.overlay.width)) pt") {
                Slider(value: bind("width", \.width), in: 280...1000)
            }
            LabeledContent("Opacity \(Int(store.profile.overlay.opacity * 100))%") {
                Slider(value: bind("opacity", \.opacity), in: 0.3...1)
            }
            Toggle("Animate transitions", isOn: bind("anim", \.animate))
            Toggle("Show finger dots", isOn: bind("dots", \.showTouchDots))
        }.formStyle(.grouped)
    }
}

private struct ProfileSettings: View {
    @ObservedObject var store: EditorStore
    @ObservedObject var model: AppModel

    @State private var deleting = false

    private func flag(_ key: WritableKeyPath<Tuning, Bool?>) -> Binding<Bool> {
        Binding(get: { store.profile.tuning[keyPath: key] == true },
                set: { value in store.edit { $0.tuning[keyPath: key] = value } })
    }

    private func appRow(_ bundle: String, remove: @escaping () -> Void) -> some View {
        HStack {
            Text(bundle).lineLimit(1).truncationMode(.middle).help(bundle)
            Spacer()
            Button(action: remove) { Image(systemName: "minus.circle") }.buttonStyle(.borderless)
                .accessibilityLabel("Remove rule for \(bundle)")
        }
    }

    private func tune<T>(_ key: String, _ kp: WritableKeyPath<Tuning, T>) -> Binding<T> {
        Binding(get: { store.profile.tuning[keyPath: kp] }, set: { v in store.edit(key: key) { $0.tuning[keyPath: kp] = v } })
    }

    var body: some View {
        Form {
            Section("Profile") {
                Picker("Editing", selection: Binding(get: { model.profile.id }, set: { model.chooseProfile($0) })) {
                    ForEach(model.library.profiles) { Text($0.name).tag($0.id) }
                }
                HStack {
                    Button("New profile") { model.addProfile() }
                    Button("Delete…", role: .destructive) { deleting = true }
                        .disabled(model.library.profiles.count < 2)
                        .confirmationDialog("Delete \(model.profile.name) and its app rules?", isPresented: $deleting) {
                            Button("Delete profile", role: .destructive) { model.deleteProfile() }
                        }
                }
                Text("Manual selection sets the default. App rules override it when you switch apps.")
                    .font(.caption).foregroundStyle(.secondary)
                TextField("Name", text: Binding(get: { store.profile.name }, set: { v in store.edit(key: "name") { $0.name = v } }))
            }
            Section("App rules") {
                ForEach(model.library.apps.filter { $0.value == model.profile.id }.keys.sorted(), id: \.self) { bundle in
                    appRow(bundle) { model.assign(bundle, to: nil) }
                }
                Button("Use this profile in…") { chooseApplication { model.assign($0, to: model.profile.id) } }
                Text("Excluded apps · all profiles").font(.subheadline.bold())
                ForEach(model.library.excluded.sorted(), id: \.self) { bundle in
                    appRow(bundle) { model.exclude(bundle, false) }
                }
                Button("Disable panel in…") { chooseApplication { model.exclude($0, true) } }
            }
            Section("Activation") {
                ActivationRecorder(combo: Binding(get: { store.profile.activation },
                                                  set: { v in store.edit { $0.activation = v } }))
                Toggle("Sticky mode", isOn: flag(\.sticky))
                Text(store.profile.tuning.sticky == true
                     ? "Press the combination twice within 0.4 s to open or close. Esc cancels."
                     : "Hold these keys to activate the panel. Esc cancels until you let go.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Feedback") {
                Toggle("Play sound", isOn: flag(\.sound))
                Toggle("Haptic feedback", isOn: flag(\.haptic))
            }
            Section("Trackpad") {
                Picker("Shape", selection: Binding(get: { store.profile.aspectRatio }, set: { v in store.edit { $0.aspectRatio = v } })) {
                    Text("MacBook (16:10)").tag(1.6)
                    Text("Magic Trackpad (4:3)").tag(1.39)
                    Text("Square").tag(1.0)
                }
            }
            Section("Sensitivity") {
                LabeledContent("Long press \(String(format: "%.2f", store.profile.tuning.longPressSeconds)) s") {
                    Slider(value: tune("lp", \.longPressSeconds), in: 0.2...1.2)
                }
                LabeledContent("Repeat delay \(String(format: "%.2f", store.profile.tuning.repeatDelay)) s") {
                    Slider(value: tune("rd", \.repeatDelay), in: 0.15...1)
                }
                LabeledContent("Repeat every \(Int(store.profile.tuning.repeatInterval * 1000)) ms") {
                    Slider(value: tune("ri", \.repeatInterval), in: 0.03...0.3)
                }
                LabeledContent("Palm size limit \(String(format: "%.1f", store.profile.tuning.palmSize))") {
                    Slider(value: tune("palm", \.palmSize), in: 0.8...6)
                }
                Text("Contacts bigger than this are ignored. Lower it if a resting palm triggers zones.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                HStack {
                    Button("Import…") { model.importProfile() }
                    Button("Export…") { model.exportProfile() }
                    Spacer()
                    Button("Reset to default", role: .destructive) { store.edit { p in let id = p.id; p = Templates.defaultProfile(); p.id = id } }
                }
            }
        }.formStyle(.grouped)
    }
}
