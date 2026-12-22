import SwiftUI
import AppKit
import TZCore
import TZPlatform
#if canImport(Sparkle)
import Sparkle

@MainActor
private let updates = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
#endif

@main
struct TrackpadZonesApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Settings { EmptyView() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AppModel()
    private var menu: StatusMenuController?
    private var editor: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        menu = StatusMenuController(model: model) { [weak self] in self?.showEditor() }
        #if canImport(Sparkle)
        _ = updates
        #endif
    }

    private func showEditor() {
        if editor == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1080, height: 700),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: false)
            window.title = "Ondo"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: EditorView(model: model))
            window.contentMinSize = NSSize(width: 980, height: 640)
            window.center()
            window.setFrameAutosaveName("Ondo editor")
            editor = window
        }
        NSApp.activate(ignoringOtherApps: true)
        editor?.makeKeyAndOrderFront(nil)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

struct MenuContent: View {
    @ObservedObject var model: AppModel
    @ObservedObject var presentation: MenuPresentation
    let edit: () -> Void
    let dismiss: () -> Void
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 9) {
                MenuMark(visible: presentation.visible).frame(width: 16)
                Text("Ondo").font(.system(size: 16, weight: .semibold))
                Spacer()
                Toggle("Enable Ondo", isOn: $model.enabled)
                    .toggleStyle(.switch).controlSize(.small).labelsHidden()
            }
            .frame(minHeight: 26)
            .padding(.horizontal, 10)
            .padding(.top, 5)

            HStack(spacing: 5) {
                if !model.needsOnboarding {
                    Text(model.excluded ? "Disabled in this app" : (model.tapRunning ? "Ready" : "Paused"))
                    Text("·")
                }
                Text(model.activationHint)
            }
            .font(.callout).foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.bottom, 8)

            if model.needsOnboarding || (model.enabled && !model.tapRunning) {
                Button {
                    dismiss()
                    model.showSetup()
                } label: {
                    row(model.needsOnboarding ? "Open setup…" : "Check input service…",
                        "exclamationmark.triangle")
                }
                .foregroundStyle(Studio.signal)
            }

            if let message = model.saveError ?? model.lastMessage {
                Text(message).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).padding(6)
            }

            Button(action: edit) { row("Edit zones…", "slider.horizontal.3", "⌘,") }
                .keyboardShortcut(",")
            Button {
                dismiss()
                model.previewOverlay()
            } label: { row("Show overlay preview", "eye") }

            Menu {
                ForEach(model.library.profiles) { profile in
                    Button { model.chooseProfile(profile.id) } label: {
                        if profile.id == model.profile.id { Label(profile.name, systemImage: "checkmark") }
                        else { Text(profile.name) }
                    }
                }
                Divider()
                Button("Import…") { dismiss(); model.importProfile() }
                Button("Export…") { dismiss(); model.exportProfile() }
            } label: {
                Label("Profile · \(model.profile.name)", systemImage: "square.stack")
            }
            .menuStyle(.borderlessButton)
            .font(.system(size: 13, weight: .regular))
            .tint(.primary)
            .padding(.horizontal, 8)
            .frame(height: 34)
            #if canImport(Sparkle)
            Button { dismiss(); updates.checkForUpdates(nil) } label: {
                row("Check for updates…", "arrow.triangle.2.circlepath")
            }
            Toggle("Automatically check for updates", isOn: Binding(
                get: { updates.updater.automaticallyChecksForUpdates },
                set: { updates.updater.automaticallyChecksForUpdates = $0 }))
            #endif
            Button {
                model.flushSave()
                NSApp.terminate(nil)
            } label: { row("Quit Ondo", "power", "⌘Q") }
            .keyboardShortcut("q")
        }
        .buttonStyle(MenuRowStyle())
        .tint(Studio.signal)
        .padding(12)
        .frame(width: StatusMenuPlacement.width)
        .fixedSize()
        .background {
            if reduceTransparency {
                shape.fill(Color(nsColor: .windowBackgroundColor))
            } else {
                #if compiler(>=6.2)
                if #available(macOS 26.0, *) {
                    Color.clear.glassEffect(.regular, in: shape)
                } else {
                    shape.fill(.regularMaterial)
                }
                #else
                shape.fill(.regularMaterial)
                #endif
            }
        }
        .overlay { shape.strokeBorder(.primary.opacity(0.10)).allowsHitTesting(false) }
    }

    private func row(_ title: String, _ symbol: String, _ hint: String? = nil) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).frame(width: 16).foregroundStyle(.secondary)
            Text(title).layoutPriority(1)
            Spacer()
            if let hint {
                Text(hint).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 10)
        .frame(height: 34)
        .contentShape(Rectangle())
    }
}

private struct MenuRowStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(.primary.opacity(configuration.isPressed ? 0.14 : hovering ? 0.08 : 0),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.12), value: hovering)
    }
}
