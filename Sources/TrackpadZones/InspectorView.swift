import SwiftUI
import TZCore

/// Properties of the selected zone.
struct InspectorView: View {
    @ObservedObject var store: EditorStore
    @ObservedObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let zones = model.profile.zones(on: model.currentPageID)
        ScrollView {
            if let zone = zones.first(where: { $0.id == store.selection }) {
                ZoneProperties(store: store, zone: zone)
                    .groupBoxStyle(PanelGroup())
                    .padding(16).id(zone.id).transition(Studio.reveal)
            } else {
                LazyVStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(zones.enumerated()), id: \.element.id) { index, zone in
                        Button {
                            store.selectedCell = nil
                            store.selection = zone.id
                        } label: {
                            zoneRow(zone, index: index)
                        }.buttonStyle(.plain).accessibilityHint("Edit zone \(index + 1)")
                    }
                    if zones.isEmpty {
                        Text("Drag on the trackpad to draw a zone.").foregroundStyle(.secondary)
                    }
                }.padding(.horizontal, 16).transition(Studio.reveal)
            }
        }
        .animation(reduceMotion || !model.profile.overlay.animate ? nil : Studio.settle, value: store.selection)
    }

    private func zoneRow(_ zone: Zone, index: Int) -> some View {
        let color = Color(hex: zone.colorHex) ?? zone.slider?.source.pigment ?? Studio.signal
        let width: CGFloat = 52
        let height = width / model.profile.aspectRatio
        return HStack(spacing: 14) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 4).fill(.primary.opacity(0.10))
                RoundedRectangle(cornerRadius: 2)
                    .fill(color)
                    .frame(width: width * zone.rect.w, height: height * zone.rect.h)
                    .offset(x: width * zone.rect.x, y: height * zone.rect.y)
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(zone.label.isEmpty ? zone.kind.title : zone.label).font(.headline).lineLimit(1)
                Text(zone.slider.map { $0.orientation == .vertical ? "Vertical slider" : "Horizontal slider" }
                     ?? (zone.label.isEmpty ? "Zone \(index + 1)" : zone.kind.title))
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        }
        .padding(14)
        .background(Color(nsColor: .textBackgroundColor).opacity(0.7), in: RoundedRectangle(cornerRadius: 9))
        .contentShape(Rectangle())
    }
}

private struct ZoneProperties: View {
    @ObservedObject var store: EditorStore
    let zone: Zone

    private func bind<T>(_ key: String, _ get: @escaping (Zone) -> T, _ set: @escaping (inout Zone, T) -> Void) -> Binding<T> {
        Binding(get: { get(store.profile.zones.first { $0.id == zone.id } ?? zone) },
                set: { v in store.editZone(zone.id, key: key) { set(&$0, v) } })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Button { store.selection = nil; store.selectedCell = nil } label: {
                    Image(systemName: "chevron.left")
                }.help("All zones").accessibilityLabel("All zones")
                Text(zone.kind.title).font(.title2.weight(.semibold))
                Spacer()
                Button { store.duplicateSelected() } label: { Image(systemName: "plus.square.on.square") }.help("Duplicate").accessibilityLabel("Duplicate zone")
                Button(role: .destructive) { store.deleteSelected() } label: { Image(systemName: "trash") }.help("Delete").accessibilityLabel("Delete zone")
            }.buttonStyle(ToolKey())

            GroupBox("Appearance") {
                VStack(alignment: .leading, spacing: 8) {
                    LabeledContent("Label") { TextField("", text: bind("label", { $0.label }, { $0.label = $1 })).textFieldStyle(.roundedBorder) }
                    if zone.kind != .input && zone.kind != .label {
                        LabeledContent("Icon") {
                            TextField("SF Symbol, e.g. play.fill", text: bind("icon", { $0.icon ?? "" }, { $0.icon = $1.isEmpty ? nil : $1 }))
                                .textFieldStyle(.roundedBorder)
                        }
                    }
                    LabeledContent("Color") {
                        HStack {
                            ColorPicker("Zone color", selection: bind("color", { Color(hex: $0.colorHex) ?? $0.slider?.source.pigment ?? Studio.signal },
                                                            { $0.colorHex = $1.hexString }), supportsOpacity: false).labelsHidden()
                            Button("Default") { store.editZone(zone.id) { $0.colorHex = nil } }.controlSize(.small)
                        }
                    }
                    LabeledContent("Layer") {
                        Stepper(value: bind("layer", { $0.layer }, { $0.layer = $1 }), in: -20...50) { Text("\(zone.layer)") }
                    }
                    Text("Where zones overlap, the higher layer wins.").font(.caption).foregroundStyle(.secondary)
                }.padding(4)
            }

            GroupBox("Position (%)") {
                HStack {
                    rectField("X", \.x); rectField("Y", \.y); rectField("W", \.w); rectField("H", \.h)
                }.padding(4)
            }

            switch zone.kind {
            case .button:
                GroupBox("Actions") {
                    BindingsEditor(bindings: bind("bindings", { $0.bindings }, { $0.bindings = $1 }), pages: store.profile.pages).padding(4)
                }
            case .grid: gridSection
            case .slider: sliderSection
            case .swipe: swipeSection
            case .input: inputSection
            case .status: statusSection
            case .label:
                let size = zone.labelSize ?? 16
                GroupBox("Label") {
                    VStack {
                        Slider(value: bind("size", { $0.labelSize ?? 16 }, { $0.labelSize = $1 }), in: 8...96, step: 1)
                        HStack {
                            Text(zone.labelSize == nil ? "Automatic" : "\(Int(size)) pt")
                            Spacer()
                            Button("Automatic") { store.editZone(zone.id) { $0.labelSize = nil } }
                        }
                    }.padding(4)
                }
            }
        }
    }

    private func rectField(_ title: String, _ kp: WritableKeyPath<NormRect, Double>) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            TextField(title, value: Binding(
                get: { (zone.rect[keyPath: kp] * 100).rounded() },
                set: { v in store.editZone(zone.id, key: "rect") { $0.rect[keyPath: kp] = v / 100; $0.rect = $0.rect.clamped() } }
            ), format: .number).textFieldStyle(.roundedBorder).multilineTextAlignment(.center)
        }
    }

    // MARK: Grid

    @ViewBuilder private var gridSection: some View {
        let g = zone.grid ?? GridConfig(rows: 1, cols: 1)
        GroupBox("Grid") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Stepper("Rows: \(g.rows)", value: Binding(get: { g.rows }, set: { n in
                        store.editZone(zone.id) { z in let c = z.grid?.cols ?? 1; z.grid?.resize(rows: n, cols: c) }
                        store.selectedCell = nil }), in: 1...12)
                    Stepper("Columns: \(g.cols)", value: Binding(get: { g.cols }, set: { n in
                        store.editZone(zone.id) { z in let r = z.grid?.rows ?? 1; z.grid?.resize(rows: r, cols: n) }
                        store.selectedCell = nil }), in: 1...12)
                }
                Text("Click a cell to edit it:").font(.caption).foregroundStyle(.secondary)
                VStack(spacing: 3) {
                    ForEach(0..<g.rows, id: \.self) { r in
                        HStack(spacing: 3) {
                            ForEach(0..<g.cols, id: \.self) { c in
                                let i = r * g.cols + c
                                Button {
                                    store.selectedCell = i
                                } label: {
                                    Text(g.cells[i].label.isEmpty ? " " : g.cells[i].label)
                                        .frame(maxWidth: .infinity, minHeight: 26)
                                }
                                .buttonStyle(.bordered)
                                .tint(store.selectedCell == i ? Studio.signal : .gray)
                            }
                        }
                    }
                }
                if let i = store.selectedCell, i < g.cells.count {
                    Divider()
                    Text("Cell \(i / g.cols + 1) × \(i % g.cols + 1)").font(.subheadline.weight(.semibold))
                    LabeledContent("Label") {
                        TextField("", text: Binding(get: { g.cells[i].label },
                                                    set: { v in store.editZone(zone.id, key: "cell\(i)") { $0.grid?.cells[i].label = v } }))
                            .textFieldStyle(.roundedBorder)
                    }
                    LabeledContent("Icon") {
                        TextField("SF Symbol", text: Binding(get: { g.cells[i].icon ?? "" },
                                                             set: { v in store.editZone(zone.id, key: "cellicon\(i)") { $0.grid?.cells[i].icon = v.isEmpty ? nil : v } }))
                            .textFieldStyle(.roundedBorder)
                    }
                    BindingsEditor(bindings: Binding(get: { g.cells[i].bindings },
                                                     set: { v in store.editZone(zone.id, key: "cellb\(i)") { $0.grid?.cells[i].bindings = v } }), pages: store.profile.pages)
                }
            }.padding(4)
        }
    }

    // MARK: Swipe

    private var swipeSection: some View {
        GroupBox("Swipe actions") {
            VStack(alignment: .leading, spacing: 12) {
                LabeledContent("Distance \(Int((zone.swipe?.minimumDistance ?? 0.12) * 100))%") {
                    Slider(value: bind("swipe-distance", { $0.swipe?.minimumDistance ?? 0.12 },
                                       { $0.swipe?.minimumDistance = $1 }), in: 0.03...0.5)
                }
                Text("Start inside this zone and move one finger. Each touch fires once. Distance is a fraction of the full trackpad.")
                    .font(.caption).foregroundStyle(.secondary)
                ActionList(title: "Swipe left", actions: bind("swipe-left", { $0.swipe?.left ?? [] }, { $0.swipe?.left = $1 }), pages: store.profile.pages)
                ActionList(title: "Swipe right", actions: bind("swipe-right", { $0.swipe?.right ?? [] }, { $0.swipe?.right = $1 }), pages: store.profile.pages)
                ActionList(title: "Swipe up", actions: bind("swipe-up", { $0.swipe?.up ?? [] }, { $0.swipe?.up = $1 }), pages: store.profile.pages)
                ActionList(title: "Swipe down", actions: bind("swipe-down", { $0.swipe?.down ?? [] }, { $0.swipe?.down = $1 }), pages: store.profile.pages)
            }.padding(4)
        }
    }

    // MARK: Slider

    @ViewBuilder private var sliderSection: some View {
        let s = zone.slider ?? SliderConfig()
        GroupBox("Slider") {
            VStack(alignment: .leading, spacing: 8) {
                LabeledContent("Source") {
                    Picker("", selection: bind("src", { $0.slider?.source ?? .volume }, { zone, source in
                        if zone.slider?.source == .script, source != .script {
                            zone.slider?.rangeMin = 0; zone.slider?.rangeMax = 100
                        }
                        zone.slider?.source = source
                    })) {
                        ForEach(SliderSource.allCases, id: \.self) { Text($0.title).tag($0) }
                    }.labelsHidden()
                }
                LabeledContent("Style") {
                    Picker("Style", selection: bind("style", { $0.slider?.appearance ?? .wave }, { $0.slider?.appearance = $1 })) {
                        Text("Wave").tag(SliderAppearance.wave)
                        Text("Tide").tag(SliderAppearance.tide)
                    }.pickerStyle(.segmented).labelsHidden()
                }
                LabeledContent("Direction") {
                    Picker("", selection: bind("ori", { $0.slider?.orientation ?? .vertical }, { $0.slider?.orientation = $1 })) {
                        Text("Vertical").tag(Orientation.vertical); Text("Horizontal").tag(Orientation.horizontal)
                    }.pickerStyle(.segmented).labelsHidden()
                }
                Toggle("Show value", isOn: bind("showv", { $0.slider?.showValue ?? true }, { $0.slider?.showValue = $1 }))
                HStack {
                        LabeledContent("Min") { TextField("", value: bind("rmin", { $0.slider?.rangeMin ?? 0 }, { $0.slider?.rangeMin = s.source == .script ? $1 : min(100, max(0, $1)) }), format: .number).textFieldStyle(.roundedBorder) }
                        LabeledContent("Max") { TextField("", value: bind("rmax", { $0.slider?.rangeMax ?? 100 }, { $0.slider?.rangeMax = s.source == .script ? $1 : min(100, max(0, $1)) }), format: .number).textFieldStyle(.roundedBorder) }
                }
                if s.source != .script {
                    Text("Range in percent (0–100).").font(.caption).foregroundStyle(.secondary)
                }
                if s.source == .script {
                    Text("Set command. Use {value} or $TZ_VALUE for the new value.").font(.caption).foregroundStyle(.secondary)
                    TextField("e.g. osascript -e 'set volume output volume {value}'",
                              text: bind("setc", { $0.slider?.setCommand ?? "" }, { $0.slider?.setCommand = $1 }))
                        .textFieldStyle(.roundedBorder).font(.system(.callout, design: .monospaced))
                    Text("Get command. Print the current value when the panel opens.").font(.caption).foregroundStyle(.secondary)
                    TextField("optional", text: bind("getc", { $0.slider?.getCommand ?? "" }, { $0.slider?.getCommand = $1 }))
                        .textFieldStyle(.roundedBorder).font(.system(.callout, design: .monospaced))
                } else if s.source == .brightness {
                    Text("Uses a private macOS API and may stop working after a system update.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }.padding(4)
        }
    }

    // MARK: Input & status

    @ViewBuilder private var inputSection: some View {
        GroupBox("Input field") {
            VStack(alignment: .leading, spacing: 8) {
                LabeledContent("Max length") {
                    Stepper(value: bind("maxlen", { $0.input?.maxLength ?? 24 }, { $0.input?.maxLength = $1 }), in: 1...200) {
                        Text("\(zone.input?.maxLength ?? 24)")
                    }
                }
                LabeledContent("When you let go") {
                    Picker("", selection: bind("onexit", { $0.input?.onExit ?? .type }, { $0.input?.onExit = $1 })) {
                        ForEach(InputExitBehavior.allCases, id: \.self) { Text($0.title).tag($0) }
                    }.labelsHidden()
                }
                Toggle("Clear after that", isOn: bind("clearexit", { $0.input?.clearOnExit ?? true }, { $0.input?.clearOnExit = $1 }))
                Text("Digits from “Add character to input field” actions collect here. Esc discards them.")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(4)
        }
    }

    @ViewBuilder private var statusSection: some View {
        let s = zone.status ?? StatusConfig()
        GroupBox("Status") {
            VStack(alignment: .leading, spacing: 8) {
                LabeledContent("Source") {
                    Picker("", selection: bind("ssrc", { $0.status?.source ?? .time }, { $0.status?.source = $1 })) {
                        ForEach(StatusSource.allCases, id: \.self) { Text($0.title).tag($0) }
                    }.labelsHidden()
                }
                if s.source == .time {
                    LabeledContent("Format") { TextField("HH:mm", text: bind("sfmt", { $0.status?.format ?? "HH:mm" }, { $0.status?.format = $1 })).textFieldStyle(.roundedBorder) }
                }
                if s.source == .script {
                    TextField("command printing one line", text: bind("scmd", { $0.status?.command ?? "" }, { $0.status?.command = $1 }))
                        .textFieldStyle(.roundedBorder).font(.system(.callout, design: .monospaced))
                }
                if s.source == .track {
                    Text("Music must be running. macOS may ask for Automation access.").font(.caption)
                }
                LabeledContent("Refresh interval, s") {
                    TextField("Seconds", value: bind("interval", { $0.status?.interval ?? 1 },
                                                     { $0.status?.interval = min(3600, max(0.5, $1)) }),
                              format: .number).textFieldStyle(.roundedBorder).frame(width: 80)
                }
                Text("0.5–3600 seconds, only while this page is visible.").font(.caption).foregroundStyle(.secondary)
            }.padding(4)
        }
    }
}
