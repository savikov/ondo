import Foundation
import ApplicationServices
import AppKit

/// Status and requests for the two permissions the app needs.
public enum Permissions {
    /// Needed to post key / mouse events, move windows and run the event tap.
    public static var accessibility: Bool { AXIsProcessTrusted() }
    /// Needed to observe the activation keys.
    public static var inputMonitoring: Bool { CGPreflightListenEventAccess() }
    public static var allGranted: Bool { accessibility && inputMonitoring }

    public static func requestAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    public static func requestInputMonitoring() { _ = CGRequestListenEventAccess() }

    public static func openAccessibilitySettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    public static func openInputMonitoringSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")
    }

    private static func open(_ url: String) {
        if let u = URL(string: url) { NSWorkspace.shared.open(u) }
    }
}
