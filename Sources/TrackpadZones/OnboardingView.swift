import SwiftUI
import AppKit
import TZPlatform

/// First-run wizard: shows the status of every permission and what is missing.
struct OnboardingView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label { Text("Set up Ondo") } icon: { Image(nsImage: Trajectory.resting) }
                .font(.system(size: 22, weight: .semibold))
            if !model.accessibilityGranted || !model.inputMonitoringGranted {
                Text("Turn on Ondo in both sections of Privacy & Security.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }

            step(title: "Accessibility",
                 detail: "Lets the panel type, click and move windows.",
                 done: model.accessibilityGranted,
                 grant: { Permissions.requestAccessibility(); Permissions.openAccessibilitySettings() })

            step(title: "Input Monitoring",
                 detail: "Detects your activation keys. Reopen the app if macOS asks.",
                 done: model.inputMonitoringGranted,
                 grant: { Permissions.requestInputMonitoring(); Permissions.openInputMonitoringSettings() })

            step(title: "Trackpad",
                 detail: model.deviceCount > 0
                    ? "\(model.deviceCount) multitouch device\(model.deviceCount == 1 ? "" : "s") found."
                    : "No trackpad found yet. Plug in a Magic Trackpad or use a MacBook.",
                 done: model.deviceCount > 0, grant: nil)

            if !model.accessibilityGranted || !model.inputMonitoringGranted {
                GroupBox("If Ondo is missing or still shows as disabled") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Use + in the permission list to add this app. If an older Ondo entry is already there, remove it with −, add this copy, and enable its switch again.")
                            .font(.callout).fixedSize(horizontal: false, vertical: true)
                        HStack {
                            Button("Show this app in Finder") { model.revealApp() }
                            Spacer()
                            Button("Check again") { model.refreshPermissions() }
                            Button("Restart app") { model.restart() }
                        }
                        Text("You can drag the app from Finder into the permission list. Input Monitoring changes may need an app restart.")
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }.padding(4)
                }
            }

            if !model.needsOnboarding, model.enabled, !model.tapRunning {
                Label("Permissions are enabled, but the input service could not start. Try restarting the app.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(Studio.signal).fixedSize(horizontal: false, vertical: true)
                Button("Restart app") { model.restart() }
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Tip: system gestures", systemImage: "hand.point.up.left").font(.headline)
                    Text("Three- and four-finger macOS gestures (Mission Control, switching Spaces) can still fire while the overlay is open. Turn them off in System Settings › Trackpad › More Gestures if they get in the way.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack {
                Text(model.needsOnboarding ? "Complete the setup above to use your panel."
                     : (!model.tapRunning ? "Check the input service before using the panel." : "Switch to another app. \(model.activationHint) to use the panel."))
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                if !model.needsOnboarding {
                    Button("Done") { NSApp.keyWindow?.close() }.keyboardShortcut(.defaultAction)
                }
            }
        }
        .groupBoxStyle(PanelGroup())
        .tint(Studio.signal)
        .padding(24)
        .onAppear { model.refreshPermissions() }
    }

    private func step(title: String, detail: String, done: Bool, grant: (() -> Void)?) -> some View {
        HStack(spacing: 14) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(.title2).foregroundStyle(done ? .green : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            if !done, let grant { Button("Open Settings…", action: grant).accessibilityLabel("Open \(title) settings") }
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10))
    }
}

final class SetupWindowController: NSWindowController {
    init(model: AppModel) {
        let content = NSHostingView(rootView: OnboardingView(model: model).frame(width: 560))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 600),
                              styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "Set up Ondo"
        window.isReleasedWhenClosed = false
        window.contentView = content
        window.setContentSize(content.fittingSize)
        window.center()
        super.init(window: window)
    }

    required init?(coder: NSCoder) { nil }
}
