import SwiftUI
import TZCore
import UniformTypeIdentifiers

func chooseApplication(_ accept: (String) -> Void) {
    let panel = NSOpenPanel()
    panel.directoryURL = URL(fileURLWithPath: "/Applications")
    panel.allowedContentTypes = [.applicationBundle]
    if panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier {
        accept(id)
    }
}

/// A form for one action, generated from its `ActionSpec` — adding an action to the catalog needs no UI work.
struct ActionRow: View {
    @Binding var ref: ActionRef
    var pages: [OverlayPage] = []
    var onDelete: () -> Void
    @State private var conditionOpen = false

    var body: some View {
        let spec = ActionCatalog.spec(for: ref.action)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Menu {
                    ForEach(ActionCatalog.categories, id: \.self) { cat in
                        Menu(cat) {
                            ForEach(ActionCatalog.specs(in: cat)) { s in
                                Button { ref = s.makeRef() } label: { Label(s.title, systemImage: s.symbol) }
                            }
                        }
                    }
                } label: {
                    Label(spec?.title ?? ref.action, systemImage: spec?.symbol ?? "questionmark")
                }
                .menuStyle(.borderlessButton).fixedSize()
                Spacer()
                if spec?.permission == .accessibility {
                    Image(systemName: "hand.raised").help("Needs Accessibility permission").foregroundStyle(.secondary)
                }
                if spec?.isScript == true {
                    Image(systemName: "exclamationmark.shield").help("Runs custom code").foregroundStyle(Studio.signal)
                }
                Button(role: .destructive, action: onDelete) { Image(systemName: "minus.circle") }.buttonStyle(.borderless)
                    .accessibilityLabel("Remove action")
            }
            if conditionOpen || !ref.string("onlyInApp").isEmpty {
                ParamField(spec: ParamSpec("onlyInApp", "Only in app", .appPicker, help: "Bundle ID"),
                           value: Binding(get: { ref.string("onlyInApp") }, set: { ref.params["onlyInApp"] = $0 }))
                Button("Remove condition") {
                    ref.params["onlyInApp"] = nil
                    conditionOpen = false
                }.controlSize(.small)
            } else {
                Button("Add app condition…") { conditionOpen = true }.buttonStyle(.link).font(.caption)
            }
            ForEach(spec?.params ?? []) { p in
                ParamField(spec: p, value: Binding(
                    get: { ref.params[p.key] ?? p.defaultValue },
                    set: { ref.params[p.key] = $0 }), pages: pages)
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
    }
}

struct ParamField: View {
    @EnvironmentObject var model: AppModel
    let spec: ParamSpec
    @Binding var value: String
    var pages: [OverlayPage] = []

    var body: some View {
        HStack(alignment: .top) {
            Text(spec.title).font(.caption).foregroundStyle(.secondary).frame(width: 110, alignment: .leading)
            field.accessibilityLabel(spec.title)
        }
    }

    @ViewBuilder private var field: some View {
        switch spec.kind {
        case .appPicker:
            HStack {
                TextField(spec.help, text: $value).textFieldStyle(.roundedBorder)
                Button("Choose…") { chooseApplication { value = $0 } }
            }
        case .profilePicker:
            Picker("", selection: $value) {
                Text("Choose profile…").tag("")
                if !value.isEmpty, !model.library.profiles.contains(where: { $0.id.uuidString == value }) {
                    Text("Missing profile").tag(value)
                }
                ForEach(model.library.profiles) { Text($0.name).tag($0.id.uuidString) }
            }.labelsHidden()
        case .text:
            TextField(spec.help, text: $value).textFieldStyle(.roundedBorder)
        case .multilineText:
            TextEditor(text: $value).font(.system(.callout, design: .monospaced))
                .frame(minHeight: 48, maxHeight: 90)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.secondary.opacity(0.3)))
        case .number:
            TextField("", text: $value).textFieldStyle(.roundedBorder).frame(maxWidth: 90)
        case .bool:
            Toggle("", isOn: Binding(get: { value == "true" }, set: { value = $0 ? "true" : "false" })).labelsHidden()
        case .choice(let options):
            Picker("", selection: $value) { ForEach(options, id: \.self) { Text($0).tag($0) } }
                .labelsHidden().frame(maxWidth: 160)
        case .keyCombo:
            HStack {
                TextField(spec.help, text: $value).textFieldStyle(.roundedBorder)
                KeyComboRecorder { value = $0 }
            }
        case .pagePicker:
            Picker("", selection: $value) {
                Text("Choose page…").tag("")
                if !value.isEmpty, !pages.contains(where: { $0.id.uuidString == value }) {
                    Text("Missing page").tag(value)
                }
                ForEach(pages) { Text($0.name).tag($0.id.uuidString) }
            }.labelsHidden()
        }
    }
}

/// An editable list of actions for one trigger.
struct ActionList: View {
    let title: String
    @Binding var actions: [ActionRef]
    var pages: [OverlayPage] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                Menu {
                    ForEach(ActionCatalog.categories, id: \.self) { cat in
                        Menu(cat) {
                            ForEach(ActionCatalog.specs(in: cat)) { s in
                                Button { actions.append(s.makeRef()) } label: { Label(s.title, systemImage: s.symbol) }
                            }
                        }
                    }
                } label: { Label("Add action", systemImage: "plus") }
                .menuStyle(.borderlessButton).fixedSize()
            }
            if actions.isEmpty {
                Text("None").font(.caption).foregroundStyle(.tertiary)
            }
            ForEach($actions) { $a in
                let id = a.id
                HStack {
                    if actions.count > 1 {
                        VStack {
                            Button { move(id, by: -1) } label: { Image(systemName: "chevron.up") }
                                .disabled(id == actions.first?.id).help("Move earlier").accessibilityLabel("Move earlier")
                            Button { move(id, by: 1) } label: { Image(systemName: "chevron.down") }
                                .disabled(id == actions.last?.id).help("Move later").accessibilityLabel("Move later")
                        }.buttonStyle(.borderless)
                    }
                    ActionRow(ref: $a, pages: pages) { actions.removeAll { $0.id == id } }
                }
            }
        }
    }

    private func move(_ id: UUID, by offset: Int) {
        guard let i = actions.firstIndex(where: { $0.id == id }), actions.indices.contains(i + offset) else { return }
        actions.swapAt(i, i + offset)
    }
}

struct BindingsEditor: View {
    @Binding var bindings: Bindings
    var pages: [OverlayPage] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ActionList(title: "On tap", actions: $bindings.tap, pages: pages)
            ActionList(title: "On long press", actions: $bindings.longPress, pages: pages)
            DisclosureGroup("Force Click and multi-finger taps") {
                VStack(spacing: 10) {
                    ActionList(title: "Force Click", actions: optional(\.forceClick), pages: pages)
                    ActionList(title: "Two fingers", actions: optional(\.twoFinger), pages: pages)
                    ActionList(title: "Three fingers", actions: optional(\.threeFinger), pages: pages)
                }
            }
            if bindings.firesOnPress {
                Toggle("Repeat while held", isOn: $bindings.autoRepeat)
                    .help("Fires the tap actions again while the finger stays down — arrows, volume steps")
            } else {
                Text("Tap fires on lift when another gesture is configured. Repeat is off.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func optional(_ key: WritableKeyPath<Bindings, [ActionRef]?>) -> Binding<[ActionRef]> {
        Binding(get: { bindings[keyPath: key] ?? [] }, set: { bindings[keyPath: key] = $0.isEmpty ? nil : $0 })
    }
}
