import Foundation

// MARK: - Activation

/// The combination that must be held to switch the trackpad into zone mode.
public struct ActivationCombo: Codable, Equatable, Hashable, Sendable {
    public var modifiers: ModifierSet
    /// Optional single key that must be held together with the modifiers.
    public var keyCode: Int?

    public init(modifiers: ModifierSet, keyCode: Int? = nil) {
        self.modifiers = modifiers; self.keyCode = keyCode
    }

    public static let `default` = ActivationCombo(modifiers: [.function, .control])

    public var display: String {
        var s = modifiers.symbols
        if let k = keyCode { s += (s.isEmpty ? "" : " + ") + KeyCodes.displayName(for: k) }
        return s.isEmpty ? "—" : s
    }

    public var isValid: Bool { !modifiers.isEmpty || keyCode != nil }
}

// MARK: - Actions

/// A configured action: which action module and with which parameters.
public struct ActionRef: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var action: String
    public var params: [String: String]

    public init(_ action: String, _ params: [String: String] = [:], id: UUID = UUID()) {
        self.id = id; self.action = action; self.params = params
    }

    public func string(_ key: String, default d: String = "") -> String { params[key] ?? d }
    public func int(_ key: String, default d: Int = 0) -> Int { params[key].flatMap { Int($0) } ?? d }
    public func double(_ key: String, default d: Double = 0) -> Double { params[key].flatMap { Double($0) } ?? d }
    public func bool(_ key: String, default d: Bool = false) -> Bool {
        guard let v = params[key]?.lowercased() else { return d }
        return v == "true" || v == "1" || v == "yes"
    }
}

/// What a button (or a grid cell) does.
public struct Bindings: Codable, Equatable, Hashable, Sendable {
    public var tap: [ActionRef]
    public var longPress: [ActionRef]
    public var forceClick: [ActionRef]?
    public var twoFinger: [ActionRef]?
    public var threeFinger: [ActionRef]?
    public var hasChord: Bool { twoFinger?.isEmpty == false || threeFinger?.isEmpty == false }
    public var allActions: [ActionRef] {
        var result = tap + longPress
        result += forceClick ?? []
        result += twoFinger ?? []
        result += threeFinger ?? []
        return result
    }
    /// Re-fire the tap actions while the finger stays down (arrows, volume steps…).
    /// Only applies when no long-press actions are set.
    public var autoRepeat: Bool

    public init(tap: [ActionRef] = [], longPress: [ActionRef] = [], autoRepeat: Bool = false) {
        self.tap = tap; self.longPress = longPress; self.autoRepeat = autoRepeat
    }

    public var isEmpty: Bool { allActions.isEmpty }
    /// Tap fires on touch-down (lowest latency) unless a long press competes with it.
    public var firesOnPress: Bool { longPress.isEmpty && forceClick?.isEmpty != false && !hasChord }
}

// MARK: - Zones

public enum ZoneKind: String, Codable, CaseIterable, Sendable {
    case button, grid, slider, swipe, input, status, label

    public var title: String {
        switch self {
        case .button: return "Button"
        case .grid: return "Button grid"
        case .slider: return "Slider"
        case .swipe: return "Swipe zone"
        case .input: return "Input field"
        case .status: return "Status"
        case .label: return "Label"
        }
    }

    /// Can a finger interact with it?
    public var isInteractive: Bool {
        switch self {
        case .button, .grid, .slider, .swipe: return true
        case .input, .status, .label: return false
        }
    }
}

public enum SwipeDirection: String, Codable, CaseIterable, Sendable {
    case left, right, up, down
}

public struct SwipeConfig: Codable, Equatable, Hashable, Sendable {
    /// Distance in normalized trackpad coordinates, independent of the zone's size.
    public var minimumDistance: Double
    public var left: [ActionRef]
    public var right: [ActionRef]
    public var up: [ActionRef]
    public var down: [ActionRef]

    public init(minimumDistance: Double = 0.12,
                left: [ActionRef] = [ActionRef("overlay.nextPage")],
                right: [ActionRef] = [ActionRef("overlay.previousPage")],
                up: [ActionRef] = [], down: [ActionRef] = []) {
        self.minimumDistance = minimumDistance
        self.left = left; self.right = right; self.up = up; self.down = down
    }

    public func actions(for direction: SwipeDirection) -> [ActionRef] {
        switch direction {
        case .left: return left
        case .right: return right
        case .up: return up
        case .down: return down
        }
    }
}

public struct GridCell: Codable, Equatable, Hashable, Sendable {
    public var label: String
    public var icon: String?
    public var bindings: Bindings
    public init(label: String = "", icon: String? = nil, bindings: Bindings = Bindings()) {
        self.label = label; self.icon = icon; self.bindings = bindings
    }
}

public struct GridConfig: Codable, Equatable, Hashable, Sendable {
    public var rows: Int
    public var cols: Int
    /// Row-major, `rows * cols` entries (kept in sync by `resize`).
    public var cells: [GridCell]

    public init(rows: Int, cols: Int, cells: [GridCell]? = nil) {
        self.rows = max(1, rows); self.cols = max(1, cols)
        var c = cells ?? []
        let need = self.rows * self.cols
        if c.count < need { c += Array(repeating: GridCell(), count: need - c.count) }
        if c.count > need { c = Array(c.prefix(need)) }
        self.cells = c
    }

    public mutating func resize(rows newRows: Int, cols newCols: Int) {
        let r = max(1, min(newRows, 12)), c = max(1, min(newCols, 12))
        var out: [GridCell] = []
        for row in 0..<r {
            for col in 0..<c {
                out.append(row < rows && col < cols ? cells[row * cols + col] : GridCell())
            }
        }
        rows = r; cols = c; cells = out
    }
}

public enum SliderSource: String, Codable, CaseIterable, Sendable {
    case volume, brightness, script
    public var title: String {
        switch self {
        case .volume: return "Volume"
        case .brightness: return "Brightness"
        case .script: return "Script"
        }
    }
}

public enum Orientation: String, Codable, CaseIterable, Sendable {
    case vertical, horizontal
}

public enum SliderAppearance: String, Codable, Sendable {
    case wave, tide
}

public struct SliderConfig: Codable, Equatable, Hashable, Sendable {
    public var source: SliderSource
    public var orientation: Orientation
    // An absent override keeps profiles saved before 0.4 readable.
    private var style: SliderAppearance?
    public var appearance: SliderAppearance {
        get { style ?? .wave }
        set { style = newValue == .wave ? nil : newValue }
    }
    /// System ranges use percentages, script ranges use the command’s units.
    public var rangeMin: Double
    public var rangeMax: Double
    /// `script` source: command run on every change; `$TZ_VALUE` / `{value}` carry the value.
    public var setCommand: String
    /// `script` source: command printing the current value (read when the overlay appears).
    public var getCommand: String
    public var showValue: Bool

    public init(source: SliderSource = .volume, orientation: Orientation = .vertical,
                rangeMin: Double = 0, rangeMax: Double = 100,
                setCommand: String = "", getCommand: String = "", showValue: Bool = true) {
        self.source = source; self.orientation = orientation
        self.rangeMin = rangeMin; self.rangeMax = rangeMax
        self.setCommand = setCommand; self.getCommand = getCommand; self.showValue = showValue
    }

    /// Maps a normalized 0...1 position to the user's range.
    public func mapped(_ normalized: Double) -> Double {
        let value = rangeMin + (rangeMax - rangeMin) * normalized
        return source == .script ? value : min(100, max(0, value))
    }

    public func position(for value: Double) -> Double {
        let span = rangeMax - rangeMin
        return span == 0 ? 0 : min(1, max(0, (value - rangeMin) / span))
    }
}

public enum InputExitBehavior: String, Codable, CaseIterable, Sendable {
    case type, copy, discard
    public var title: String {
        switch self {
        case .type: return "Type into the front app"
        case .copy: return "Copy to clipboard"
        case .discard: return "Do nothing"
        }
    }
}

public struct InputConfig: Codable, Equatable, Hashable, Sendable {
    public var maxLength: Int
    /// What happens to the typed buffer when the mode ends.
    public var onExit: InputExitBehavior
    /// Empty the buffer after `onExit` ran (otherwise it is kept for the next time).
    public var clearOnExit: Bool

    public init(maxLength: Int = 24, onExit: InputExitBehavior = .type, clearOnExit: Bool = true) {
        self.maxLength = maxLength; self.onExit = onExit; self.clearOnExit = clearOnExit
    }
}

public enum StatusSource: String, Codable, CaseIterable, Sendable {
    case time, volume, brightness, frontApp, keyboard, track, script
    public var title: String {
        switch self {
        case .time: return "Time"
        case .volume: return "Volume"
        case .brightness: return "Brightness"
        case .frontApp: return "Front app"
        case .keyboard: return "Keyboard layout"
        case .track: return "Current track in Music"
        case .script: return "Script output"
        }
    }
}

public struct StatusConfig: Codable, Equatable, Hashable, Sendable {
    public var source: StatusSource
    public var command: String
    public var interval: Double
    /// `time` source: a DateFormatter pattern.
    public var format: String

    public init(source: StatusSource = .time, command: String = "", interval: Double = 1, format: String = "HH:mm") {
        self.source = source; self.command = command; self.interval = max(0.5, interval); self.format = format
    }
}

public struct Zone: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var pageID: UUID?
    public var kind: ZoneKind
    public var label: String
    /// SF Symbol name.
    public var icon: String?
    /// "#RRGGBB"
    public var colorHex: String?
    public var labelSize: Double?
    public var rect: NormRect
    /// Higher layers win when zones overlap.
    public var layer: Int

    public var bindings: Bindings
    public var grid: GridConfig?
    public var slider: SliderConfig?
    public var input: InputConfig?
    public var status: StatusConfig?
    public var swipe: SwipeConfig?

    public init(id: UUID = UUID(), kind: ZoneKind, label: String = "", icon: String? = nil,
                colorHex: String? = nil, rect: NormRect, layer: Int = 0,
                bindings: Bindings = Bindings(), grid: GridConfig? = nil, slider: SliderConfig? = nil,
                input: InputConfig? = nil, status: StatusConfig? = nil,
                pageID: UUID? = nil, swipe: SwipeConfig? = nil) {
        self.id = id; self.kind = kind; self.label = label; self.icon = icon
        self.pageID = pageID; self.swipe = swipe
        self.colorHex = colorHex; self.rect = rect; self.layer = layer
        self.bindings = bindings; self.grid = grid; self.slider = slider
        self.input = input; self.status = status
    }

    /// A zone of `kind` with sensible defaults for that kind.
    public static func make(_ kind: ZoneKind, rect: NormRect, layer: Int = 0) -> Zone {
        var z = Zone(kind: kind, rect: rect, layer: layer)
        switch kind {
        case .button: z.label = "Button"
        case .grid: z.grid = GridConfig(rows: 3, cols: 3); z.label = "Grid"
        case .slider: z.slider = SliderConfig(); z.label = "Slider"
        case .swipe: z.swipe = SwipeConfig(); z.label = "Swipe pages"; z.icon = "arrow.left.arrow.right"
        case .input: z.input = InputConfig(); z.label = "Input"
        case .status: z.status = StatusConfig(); z.label = "Status"
        case .label: z.label = "Label"
        }
        return z
    }
}

// MARK: - Overlay & tuning

public enum OverlayPosition: String, Codable, CaseIterable, Sendable {
    case center, bottomCenter, nearCursor
    public var title: String {
        switch self {
        case .center: return "Screen center"
        case .bottomCenter: return "Bottom center"
        case .nearCursor: return "Near the cursor"
        }
    }
}

public enum OverlayTheme: String, Codable, CaseIterable, Sendable {
    case system, light, dark
}

public enum BorderVisibility: String, Codable, CaseIterable, Sendable {
    case always, onTouch
    public var title: String { self == .always ? "Always" : "Only when touched" }
}

public struct OverlayStyle: Codable, Equatable, Hashable, Sendable {
    public var position: OverlayPosition
    /// Overlay width in points (height follows the trackpad aspect ratio).
    public var width: Double
    public var opacity: Double
    public var theme: OverlayTheme
    public var borders: BorderVisibility
    public var animate: Bool
    public var showTouchDots: Bool

    public init(position: OverlayPosition = .center, width: Double = 560, opacity: Double = 0.92,
                theme: OverlayTheme = .dark, borders: BorderVisibility = .always,
                animate: Bool = true, showTouchDots: Bool = true) {
        self.position = position; self.width = width; self.opacity = opacity
        self.theme = theme; self.borders = borders; self.animate = animate
        self.showTouchDots = showTouchDots
    }
}

/// User-adjustable thresholds.
public struct Tuning: Codable, Equatable, Hashable, Sendable {
    public var longPressSeconds: Double
    public var repeatDelay: Double
    public var repeatInterval: Double
    /// Contacts bigger than this (MultitouchSupport "size") are treated as a palm.
    public var palmSize: Double
    /// A finger travelling farther than this (normalized) is no longer a tap.
    public var tapSlop: Double
    public var sticky: Bool?
    public var sound: Bool?
    public var haptic: Bool?

    public init(longPressSeconds: Double = 0.45, repeatDelay: Double = 0.40, repeatInterval: Double = 0.08,
                palmSize: Double = 3.0, tapSlop: Double = 0.06) {
        self.longPressSeconds = longPressSeconds; self.repeatDelay = repeatDelay
        self.repeatInterval = repeatInterval; self.palmSize = palmSize; self.tapSlop = tapSlop
    }
}

// MARK: - Profile

public struct OverlayPage: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String

    public init(id: UUID = UUID(), name: String) { self.id = id; self.name = name }
}

public enum PageNavigation: Equatable, Sendable {
    case next, previous, page(UUID)
}

public struct Profile: Codable, Equatable, Identifiable, Sendable {
    public var version: Int
    public var id: UUID
    public var name: String
    public var activation: ActivationCombo
    /// width / height of the physical trackpad (MacBook ≈ 1.6, Magic Trackpad ≈ 1.39).
    public var aspectRatio: Double
    public var pages: [OverlayPage]
    public var zones: [Zone]
    public var overlay: OverlayStyle
    public var tuning: Tuning

    public static let currentVersion = 3

    public init(id: UUID = UUID(), name: String, activation: ActivationCombo = .default,
                aspectRatio: Double = 1.6, zones: [Zone] = [], overlay: OverlayStyle = OverlayStyle(),
                tuning: Tuning = Tuning(), pages: [OverlayPage] = []) {
        self.version = Profile.currentVersion
        self.id = id; self.name = name; self.activation = activation
        self.aspectRatio = aspectRatio; self.zones = zones; self.overlay = overlay; self.tuning = tuning
        self.pages = pages.isEmpty ? [OverlayPage(name: "Main")] : pages
        assignPages()
    }

    private enum CodingKeys: String, CodingKey {
        case version, id, name, activation, aspectRatio, pages, zones, overlay, tuning
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decode(Int.self, forKey: .version)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        activation = try c.decode(ActivationCombo.self, forKey: .activation)
        aspectRatio = try c.decode(Double.self, forKey: .aspectRatio)
        zones = try c.decode([Zone].self, forKey: .zones)
        overlay = try c.decode(OverlayStyle.self, forKey: .overlay)
        tuning = try c.decode(Tuning.self, forKey: .tuning)
        pages = try c.decodeIfPresent([OverlayPage].self, forKey: .pages) ?? []
        if pages.isEmpty { pages = [OverlayPage(name: "Main")] }
        assignPages()
    }

    /// Old profiles and orphaned zone assignments belong to the first page.
    private mutating func assignPages() {
        let ids = Set(pages.map(\.id))
        for i in zones.indices where zones[i].pageID.map({ !ids.contains($0) }) ?? true {
            zones[i].pageID = pages[0].id
        }
    }

    public func zones(on pageID: UUID) -> [Zone] {
        zones.filter { ($0.pageID ?? pages.first?.id) == pageID }
    }

    public func destination(for navigation: PageNavigation, from current: UUID) -> UUID? {
        guard let index = pages.firstIndex(where: { $0.id == current }) else { return nil }
        switch navigation {
        case .next: return pages[(index + 1) % pages.count].id
        case .previous: return pages[(index + pages.count - 1) % pages.count].id
        case .page(let id): return pages.contains(where: { $0.id == id }) ? id : nil
        }
    }

    @discardableResult
    public mutating func removePage(_ id: UUID) -> Bool {
        guard pages.count > 1, pages.contains(where: { $0.id == id }) else { return false }
        let zoneIDs = Set(zones(on: id).map(\.id))
        zones.removeAll { zoneIDs.contains($0.id) }
        pages.removeAll { $0.id == id }
        return true
    }

    /// The first input field, which owns the shared typing buffer.
    public var inputConfig: InputConfig? { zones.first(where: { $0.kind == .input })?.input }

    /// Every action configured anywhere in the profile.
    public var allActions: [ActionRef] {
        var out: [ActionRef] = []
        for z in zones {
            out += z.bindings.allActions
            if let swipe = z.swipe {
                for direction in SwipeDirection.allCases { out += swipe.actions(for: direction) }
            }
            for c in z.grid?.cells ?? [] { out += c.bindings.allActions }
        }
        return out
    }
}
