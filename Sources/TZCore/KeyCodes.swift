import Foundation

/// Keyboard modifiers, independent of AppKit. Serialized as a readable string array.
public struct ModifierSet: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let shift    = ModifierSet(rawValue: 1 << 0)
    public static let control  = ModifierSet(rawValue: 1 << 1)
    public static let option   = ModifierSet(rawValue: 1 << 2)
    public static let command  = ModifierSet(rawValue: 1 << 3)
    public static let function = ModifierSet(rawValue: 1 << 4)

    static let names: [(String, ModifierSet)] = [
        ("shift", .shift), ("control", .control), ("option", .option),
        ("command", .command), ("fn", .function),
    ]

    public init(from decoder: Decoder) throws {
        let list = try decoder.singleValueContainer().decode([String].self)
        var set: ModifierSet = []
        for item in list {
            if let m = ModifierSet.names.first(where: { $0.0 == item })?.1 { set.insert(m) }
        }
        self = set
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(ModifierSet.names.filter { contains($0.1) }.map { $0.0 })
    }

    /// Human readable, e.g. "⌃ fn".
    public var symbols: String {
        var out: [String] = []
        if contains(.function) { out.append("fn") }
        if contains(.control) { out.append("⌃") }
        if contains(.option) { out.append("⌥") }
        if contains(.shift) { out.append("⇧") }
        if contains(.command) { out.append("⌘") }
        return out.joined(separator: " ")
    }
}

/// Virtual key codes (ANSI layout) and name lookups.
public enum KeyCodes {
    public static let escape = 53

    /// Canonical names (one per key code) — these are what the recorder writes and the UI shows.
    static let canonical: [String: Int] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9,
        "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17,
        "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26,
        "-": 27, "8": 28, "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35,
        "return": 36, "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43,
        "/": 44, "n": 45, "m": 46, ".": 47, "tab": 48, "space": 49, "`": 50,
        "delete": 51, "escape": 53,
        "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100,
        "f9": 101, "f10": 109, "f11": 103, "f12": 111, "f13": 105, "f14": 107, "f15": 113,
        "f16": 106, "f17": 64, "f18": 79, "f19": 80, "f20": 90,
        "home": 115, "pageup": 116, "forwarddelete": 117, "end": 119, "pagedown": 121,
        "left": 123, "right": 124, "down": 125, "up": 126,
    ]

    static let aliases: [String: Int] = [
        "esc": 53, "enter": 36, "backspace": 51, "del": 117, "spacebar": 49,
        "arrowleft": 123, "arrowright": 124, "arrowup": 126, "arrowdown": 125,
    ]

    static let table: [String: Int] = canonical.merging(aliases) { a, _ in a }

    static let reverse: [Int: String] = Dictionary(uniqueKeysWithValues: canonical.map { ($0.value, $0.key) })

    public static func code(for name: String) -> Int? { table[name.lowercased()] }
    public static func name(for code: Int) -> String? { reverse[code] }

    public static func displayName(for code: Int) -> String {
        let special: [String: String] = [
            "return": "↩", "delete": "⌫", "escape": "⎋", "tab": "⇥", "space": "Space",
            "left": "←", "right": "→", "up": "↑", "down": "↓", "forwarddelete": "⌦",
        ]
        guard let n = name(for: code) else { return "key \(code)" }
        return special[n] ?? n.uppercased()
    }
}

/// A key press such as "cmd+shift+4" or "left".
public struct KeyCombo: Equatable, Sendable {
    public var keyCode: Int
    public var modifiers: ModifierSet

    public init(keyCode: Int, modifiers: ModifierSet) {
        self.keyCode = keyCode; self.modifiers = modifiers
    }

    /// Parses "cmd+shift+4", "ctrl+left", "f5", "space". Returns nil when it cannot be understood.
    public static func parse(_ text: String) -> KeyCombo? {
        var source = text.lowercased().trimmingCharacters(in: .whitespaces)
        var mods: ModifierSet = []
        var key: Int?
        // "cmd++" / "+" mean the plus key (shift + "=").
        if source == "+" || source.hasSuffix("++") {
            source = String(source.dropLast())
            if source.hasSuffix("+") { source = String(source.dropLast()) }
            key = KeyCodes.code(for: "=")
            mods.insert(.shift)
            if source.isEmpty { return KeyCombo(keyCode: key!, modifiers: mods) }
        }
        let parts = source
            .split(separator: "+", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard !parts.isEmpty else { return nil }
        for part in parts {
            if part.isEmpty { return nil }
            switch part {
            case "cmd", "command", "⌘": mods.insert(.command)
            case "ctrl", "control", "⌃": mods.insert(.control)
            case "opt", "option", "alt", "⌥": mods.insert(.option)
            case "shift", "⇧": mods.insert(.shift)
            case "fn", "function": mods.insert(.function)
            default:
                guard key == nil, let code = KeyCodes.code(for: part) else { return nil }
                key = code
            }
        }
        guard let k = key else { return nil }
        return KeyCombo(keyCode: k, modifiers: mods)
    }
}
