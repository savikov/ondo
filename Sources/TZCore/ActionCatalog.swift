import Foundation

/// Which system permission an action category needs.
public enum Permission: String, Codable, Sendable {
    case none, accessibility
}

public enum ParamKind: Equatable, Sendable {
    case text
    case multilineText
    case number
    case bool
    case choice([String])
    /// A key press such as "cmd+shift+4".
    case keyCombo
    case appPicker
    case pagePicker
    case profilePicker
}

public struct ParamSpec: Equatable, Sendable, Identifiable {
    public var key: String
    public var title: String
    public var kind: ParamKind
    public var defaultValue: String
    public var help: String

    public var id: String { key }

    public init(_ key: String, _ title: String, _ kind: ParamKind = .text, default d: String = "", help: String = "") {
        self.key = key; self.title = title; self.kind = kind; self.defaultValue = d; self.help = help
    }
}

/// Description of one action module. The editor builds its form from `params`,
/// the executor registry (in TZPlatform) provides the function that runs it.
public struct ActionSpec: Identifiable, Sendable {
    public var id: String
    public var title: String
    public var category: String
    public var symbol: String
    public var permission: Permission
    public var params: [ParamSpec]
    /// Runs user-provided code (shell, AppleScript, HTTP…). Confirmed on profile import.
    public var isScript: Bool

    public init(_ id: String, _ title: String, category: String, symbol: String,
                permission: Permission = .none, params: [ParamSpec] = [], isScript: Bool = false) {
        self.id = id; self.title = title; self.category = category; self.symbol = symbol
        self.permission = permission; self.params = params; self.isScript = isScript
    }

    public func makeRef() -> ActionRef {
        ActionRef(id, Dictionary(uniqueKeysWithValues: params.map { ($0.key, $0.defaultValue) }))
    }
}

public enum ActionCatalog {
    public static let categories = ["Keyboard", "Mouse", "System", "Media", "Apps", "Windows", "Scripts", "Overlay", "Chain"]

    public static let all: [ActionSpec] = [
        // Keyboard
        .init("key.press", "Press key / shortcut", category: "Keyboard", symbol: "keyboard",
              permission: .accessibility,
              params: [.init("combo", "Shortcut", .keyCombo, default: "return", help: "e.g. cmd+shift+4, left, f5")]),
        .init("key.type", "Type text", category: "Keyboard", symbol: "text.cursor", permission: .accessibility,
              params: [.init("text", "Text", .multilineText)]),
        .init("key.sequence", "Key sequence", category: "Keyboard", symbol: "list.number", permission: .accessibility,
              params: [.init("combos", "Shortcuts, comma separated", .text, default: "cmd+c, cmd+v"),
                       .init("delay", "Delay between, ms", .number, default: "40")]),
        .init("input.append", "Add character to input field", category: "Keyboard", symbol: "character.cursor.ibeam",
              params: [.init("char", "Character", .text, default: "1")]),

        // Mouse
        .init("mouse.click", "Mouse click", category: "Mouse", symbol: "cursorarrow.click", permission: .accessibility,
              params: [.init("button", "Button", .choice(["left", "right"]), default: "left"),
                       .init("double", "Double click", .bool, default: "false")]),
        .init("mouse.scroll", "Scroll", category: "Mouse", symbol: "arrow.up.and.down", permission: .accessibility,
              params: [.init("dy", "Vertical lines (+ up)", .number, default: "3"),
                       .init("dx", "Horizontal lines (+ left)", .number, default: "0")]),
        .init("mouse.move", "Move cursor to point", category: "Mouse", symbol: "cursorarrow.motionlines",
              permission: .accessibility,
              params: [.init("x", "X, 0…1 of the screen", .number, default: "0.5"),
                       .init("y", "Y, 0…1 of the screen", .number, default: "0.5")]),

        // System
        .init("system.volumeStep", "Volume up / down", category: "System", symbol: "speaker.wave.2",
              params: [.init("delta", "Step, % (negative = down)", .number, default: "5")]),
        .init("system.mute", "Mute / unmute", category: "System", symbol: "speaker.slash"),
        .init("system.brightnessStep", "Brightness up / down", category: "System", symbol: "sun.max",
              params: [.init("delta", "Step, % (negative = down)", .number, default: "5")]),
        .init("system.keyboardBacklight", "Keyboard backlight", category: "System", symbol: "light.max",
              permission: .accessibility,
              params: [.init("direction", "Direction", .choice(["up", "down"]), default: "up")]),
        .init("system.lockScreen", "Lock screen", category: "System", symbol: "lock"),
        .init("system.screenshot", "Screenshot", category: "System", symbol: "camera.viewfinder", permission: .accessibility,
              params: [.init("mode", "Mode", .choice(["selection", "screen", "window"]), default: "selection")]),

        // Media
        .init("media.playPause", "Play / pause", category: "Media", symbol: "playpause", permission: .accessibility),
        .init("media.next", "Next track", category: "Media", symbol: "forward.end", permission: .accessibility),
        .init("media.previous", "Previous track", category: "Media", symbol: "backward.end", permission: .accessibility),

        // Apps
        .init("app.launch", "Launch / switch to app", category: "Apps", symbol: "app.badge",
              params: [.init("app", "Application", .appPicker, help: "Name or bundle id")]),
        .init("app.open", "Open file or URL", category: "Apps", symbol: "link",
              params: [.init("target", "Path or URL", .text, default: "https://")]),

        // Windows
        .init("window.snap", "Snap window", category: "Windows", symbol: "rectangle.split.2x1",
              permission: .accessibility,
              params: [.init("position", "Position",
                             .choice(["left", "right", "top", "bottom", "topLeft", "topRight",
                                      "bottomLeft", "bottomRight", "maximize", "center"]), default: "left")]),
        .init("window.nextScreen", "Move window to next display", category: "Windows", symbol: "display.2",
              permission: .accessibility),

        // Scripts
        .init("script.shell", "Shell command", category: "Scripts", symbol: "terminal",
              params: [.init("command", "Command", .multilineText, default: "echo hello")], isScript: true),
        .init("script.applescript", "AppleScript", category: "Scripts", symbol: "applescript",
              params: [.init("source", "Script", .multilineText, default: "display notification \"Hello\"")],
              isScript: true),
        .init("script.shortcut", "Run Shortcut", category: "Scripts", symbol: "square.stack.3d.up",
              params: [.init("name", "Shortcut name", .text)], isScript: true),
        .init("script.http", "HTTP request", category: "Scripts", symbol: "network",
              params: [.init("method", "Method", .choice(["GET", "POST", "PUT", "DELETE"]), default: "GET"),
                       .init("url", "URL", .text, default: "https://"),
                       .init("body", "Body", .multilineText)], isScript: true),

        .init("chain.pause", "Pause", category: "Chain", symbol: "timer",
              params: [.init("ms", "Delay, ms", .number, default: "250")]),
        .init("overlay.profile", "Switch profile", category: "Overlay", symbol: "person.crop.rectangle",
              params: [.init("profile", "Profile", .profilePicker)]),

        // Overlay
        .init("overlay.nextPage", "Next page", category: "Overlay", symbol: "chevron.right"),
        .init("overlay.previousPage", "Previous page", category: "Overlay", symbol: "chevron.left"),
        .init("overlay.showPage", "Go to page", category: "Overlay", symbol: "rectangle.stack",
              params: [.init("page", "Page", .pagePicker)]),
        .init("overlay.clearInput", "Clear input field", category: "Overlay", symbol: "delete.left"),
        .init("overlay.backspace", "Delete last input character", category: "Overlay", symbol: "delete.left.fill"),
        .init("overlay.pasteInput", "Type input field contents now", category: "Overlay", symbol: "text.insert",
              permission: .accessibility),
        .init("overlay.copyInput", "Copy input field contents", category: "Overlay", symbol: "doc.on.clipboard"),
    ]

    public static func spec(for id: String) -> ActionSpec? { all.first { $0.id == id } }
    public static func specs(in category: String) -> [ActionSpec] { all.filter { $0.category == category } }

    /// Human readable one-liner for an action reference, used on overlay buttons and in the editor.
    public static func summary(of ref: ActionRef) -> String {
        guard let spec = spec(for: ref.action) else { return ref.action }
        switch ref.action {
        case "key.press": return KeyCombo.parse(ref.string("combo")) != nil ? ref.string("combo") : spec.title
        case "input.append": return "“\(ref.string("char"))”"
        case "app.launch": return ref.string("app").isEmpty ? spec.title : ref.string("app")
        case "window.snap": return "Snap \(ref.string("position"))"
        case "script.shell": return "sh: \(ref.string("command").prefix(24))"
        case "system.volumeStep": return "Volume \(ref.int("delta") >= 0 ? "+" : "")\(ref.int("delta"))%"
        case "system.brightnessStep": return "Brightness \(ref.int("delta") >= 0 ? "+" : "")\(ref.int("delta"))%"
        default: return spec.title
        }
    }

    /// Include keyboard automation and file or app launches in the import review.
    public static func actionsForImportReview(in profile: Profile) -> [ActionRef] {
        scriptActions(in: profile) + profile.allActions.filter {
            $0.action.hasPrefix("app.") || $0.action.hasPrefix("key.")
        }
    }

    /// Script-type actions inside a profile (shown for confirmation before an import).
    public static func scriptActions(in profile: Profile) -> [ActionRef] {
        var out = profile.allActions.filter { spec(for: $0.action)?.isScript == true }
        for z in profile.zones {
            if let s = z.slider, s.source == .script {
                if !s.setCommand.isEmpty { out.append(ActionRef("script.shell", ["command": s.setCommand])) }
                if !s.getCommand.isEmpty { out.append(ActionRef("script.shell", ["command": s.getCommand])) }
            }
            if let st = z.status, st.source == .script, !st.command.isEmpty {
                out.append(ActionRef("script.shell", ["command": st.command]))
            }
        }
        return out
    }
}
