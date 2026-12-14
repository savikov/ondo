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
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: model)
        } label: {
            Image(nsImage: model.isArmed ? Trajectory.active : Trajectory.resting)
                .accessibilityLabel("Ondo")
        }
        .menuBarExtraStyle(.window)

        Window("Ondo", id: "editor") {
            EditorView(model: model)
                .frame(minWidth: 980, minHeight: 640)
        }
        .defaultSize(width: 1080, height: 700)

    }
}

/// Menu-bar only: no Dock icon, no main window at launch.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        #if canImport(Sparkle)
        _ = updates
        #endif
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

struct MenuContent: View {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    private func show(_ id: String) {
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: id)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Ondo").font(.title3.weight(.semibold))
                    HStack(spacing: 6) {
                        if !model.needsOnboarding {
                            Text(model.excluded ? "Disabled in this app" : (model.tapRunning ? "Ready" : "Paused"))
                            Text("·")
                        }
                        Text(model.activationHint)
                    }.font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("Enable Ondo", isOn: $model.enabled).toggleStyle(.switch).labelsHidden()
            }

            if model.needsOnboarding {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Setup needed", systemImage: "exclamationmark.triangle.fill").foregroundStyle(Studio.signal)
                    Button("Open setup…") { model.showSetup() }
                }
                .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(Studio.signal.opacity(0.12)))
            } else if model.enabled && !model.tapRunning {
                Label("Input service could not start", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Studio.signal).font(.callout)
                Button("Check setup…") { model.showSetup() }
            }

            if let msg = model.saveError ?? model.lastMessage {
                Text(msg).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }

            Divider()
            HStack(spacing: 4) {
                Button { show("editor") } label: {
                    Label("Edit zones", systemImage: "slider.horizontal.3")
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(.primary.opacity(0.075), in: RoundedRectangle(cornerRadius: 7))
                        .contentShape(Rectangle())
                }.keyboardShortcut(",")
                Button { model.previewOverlay() } label: { Image(systemName: "eye") }
                    .buttonStyle(ToolKey(active: true, round: true))
                    .help("Show overlay preview").accessibilityLabel("Show overlay preview")
            }.buttonStyle(.plain)
            Menu("Profile · \(model.profile.name)") {
                ForEach(model.library.profiles) { p in
                    Button { model.chooseProfile(p.id) } label: {
                        if p.id == model.profile.id { Label(p.name, systemImage: "checkmark") }
                        else { Text(p.name) }
                    }
                }
                Divider()
                Button("Import…") { model.importProfile() }
                Button("Export…") { model.exportProfile() }
            }.menuStyle(.borderlessButton).tint(.primary)
            Divider()
            #if canImport(Sparkle)
            Button("Check for updates…") { updates.checkForUpdates(nil) }
            Toggle("Automatically check for updates", isOn: Binding(
                get: { updates.updater.automaticallyChecksForUpdates },
                set: { updates.updater.automaticallyChecksForUpdates = $0 }))
            Divider()
            #endif
            Button("Quit Ondo") {
                model.flushSave()
                NSApp.terminate(nil)
            }.keyboardShortcut("q").buttonStyle(.plain).foregroundStyle(.secondary)
        }
        .tint(Studio.signal)
        .padding(16)
        .frame(width: 300)
        .onAppear { model.refreshPermissions() }
    }
}
