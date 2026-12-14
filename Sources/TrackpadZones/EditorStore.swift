import SwiftUI
import TZCore

/// Editing session: selection, undo / redo, snapping. Profile changes go through `AppModel`.
final class EditorStore: ObservableObject {
    let model: AppModel
    @Published var selection: UUID?
    @Published var selectedCell: Int?
    @Published var snapToGrid = true
    @Published var newKind: ZoneKind = .button
    @Published private(set) var undoCount = 0
    @Published private(set) var redoCount = 0

    /// Grid step in normalized units.
    let gridStep = 1.0 / 24.0

    private var undoStack: [Profile] = []
    private var redoStack: [Profile] = []
    private var lastKey: String?
    private var lastTime = Date.distantPast

    init(model: AppModel) { self.model = model }

    var profile: Profile { model.profile }
    var zones: [Zone] { profile.zones(on: model.currentPageID) }
    var selectedZone: Zone? { zones.first { $0.id == selection } }
    var pageIndex: Int { profile.pages.firstIndex(where: { $0.id == model.currentPageID }) ?? 0 }

    // MARK: History

    /// Records the current state for undo. Calls with the same `key` within a second collapse into one step.
    func checkpoint(key: String? = nil) {
        if let key, key == lastKey, Date().timeIntervalSince(lastTime) < 1.0 { lastTime = Date(); return }
        lastKey = key; lastTime = Date()
        undoStack.append(model.profile)
        if undoStack.count > 100 { undoStack.removeFirst() }
        redoStack.removeAll()
        sync()
    }

    func edit(key: String? = nil, _ change: (inout Profile) -> Void) {
        checkpoint(key: key)
        model.mutate(change)
    }

    func editZone(_ id: UUID, key: String? = nil, _ change: @escaping (inout Zone) -> Void) {
        edit(key: key.map { "\($0)-\(id)" }) { p in
            if let i = p.zones.firstIndex(where: { $0.id == id }) { change(&p.zones[i]) }
        }
    }

    /// Without recording history (used inside a drag after `checkpoint`).
    func liveEditZone(_ id: UUID, _ change: (inout Zone) -> Void) {
        model.mutate { p in
            if let i = p.zones.firstIndex(where: { $0.id == id }) { change(&p.zones[i]) }
        }
    }

    func resetHistory() {
        undoStack.removeAll(); redoStack.removeAll()
        lastKey = nil; selection = nil; selectedCell = nil
        sync()
    }

    func undo() {
        guard let prev = undoStack.popLast() else { return }
        redoStack.append(model.profile)
        model.update(prev); lastKey = nil
        fixSelection(); sync()
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(model.profile)
        model.update(next); lastKey = nil
        fixSelection(); sync()
    }

    private func sync() { undoCount = undoStack.count; redoCount = redoStack.count }
    private func fixSelection() {
        if let s = selection, !zones.contains(where: { $0.id == s }) { selection = nil; selectedCell = nil }
    }

    // MARK: Pages

    func selectPage(_ id: UUID) {
        model.selectPage(id)
        selection = nil; selectedCell = nil
    }

    func addPage() {
        let page = OverlayPage(name: "Page \(profile.pages.count + 1)")
        edit { $0.pages.append(page) }
        selectPage(page.id)
    }

    func deletePage() {
        let id = model.currentPageID
        guard profile.pages.count > 1 else { return }
        edit { $0.removePage(id) }
        selection = nil; selectedCell = nil
    }

    func movePage(by offset: Int) {
        let index = pageIndex, destination = index + offset
        guard profile.pages.indices.contains(destination) else { return }
        edit { $0.pages.swapAt(index, destination) }
    }

    // MARK: Zones

    func addZone(_ kind: ZoneKind, rect: NormRect? = nil) {
        let layer = (zones.map(\.layer).max() ?? -1) + 1
        let r = rect ?? NormRect(x: 0.3, y: 0.3, w: kind == .slider ? 0.14 : 0.3, h: kind == .slider ? 0.5 : 0.3)
        var z = Zone.make(kind, rect: r.clamped(), layer: layer)
        z.pageID = model.currentPageID
        if kind == .button { z.bindings = Bindings(tap: [ActionRef("key.press", ["combo": "return"])]) }
        edit { $0.zones.append(z) }
        selection = z.id; selectedCell = nil
    }

    func deleteSelected() {
        guard let id = selection else { return }
        edit { $0.zones.removeAll { $0.id == id } }
        selection = nil; selectedCell = nil
    }

    func duplicateSelected() {
        guard var z = selectedZone else { return }
        z.id = UUID()
        z.rect = NormRect(x: z.rect.x + 0.04, y: z.rect.y + 0.04, w: z.rect.w, h: z.rect.h).clamped()
        z.layer = (zones.map(\.layer).max() ?? 0) + 1
        z.bindings.tap = z.bindings.tap.map { var a = $0; a.id = UUID(); return a }
        edit { $0.zones.append(z) }
        selection = z.id
    }

    func applyTemplate(_ t: ProfileTemplate, replace: Bool) {
        let id = model.currentPageID
        let zones = t.zones().map { zone in var z = zone; z.pageID = id; return z }
        let oldIDs = Set(self.zones.map(\.id))
        edit { p in
            if replace { p.zones.removeAll { oldIDs.contains($0.id) }; p.zones += zones }
            else {
                let base = (p.zones(on: id).map(\.layer).max() ?? -1) + 1
                p.zones += zones.map { var z = $0; z.layer += base; return z }
            }
        }
        selection = nil; selectedCell = nil
    }

    func snap(_ r: NormRect) -> NormRect { snapToGrid ? r.snapped(to: gridStep) : r.clamped() }
}
