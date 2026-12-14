import Foundation

public struct ProfileTemplate: Identifiable, Sendable {
    public var id: String
    public var title: String
    public var detail: String
    public var zones: @Sendable () -> [Zone]
}

/// Ready-made layouts. Each yields zones in normalized trackpad space.
public enum Templates {
    private static func key(_ combo: String) -> [ActionRef] { [ActionRef("key.press", ["combo": combo])] }

    public static func numpad(rect: NormRect = NormRect(x: 0.62, y: 0.10, w: 0.36, h: 0.80),
                              layer: Int = 0, buffered: Bool = false) -> Zone {
        let keys = ["7", "8", "9", "4", "5", "6", "1", "2", "3", "⌫", "0", "."]
        let cells = keys.map { label -> GridCell in
            if label == "⌫" {
                let actions = buffered ? [ActionRef("overlay.backspace")] : key("delete")
                return GridCell(label: label, icon: "delete.left", bindings: Bindings(tap: actions, autoRepeat: true))
            }
            let action = buffered ? ActionRef("input.append", ["char": label]) : ActionRef("key.type", ["text": label])
            return GridCell(label: label, bindings: Bindings(tap: [action]))
        }
        var z = Zone.make(.grid, rect: rect, layer: layer)
        z.label = "Number pad"
        z.grid = GridConfig(rows: 4, cols: 3, cells: cells)
        return z
    }

    public static func slider(_ source: SliderSource, label: String, icon: String, rect: NormRect, orientation: Orientation = .vertical) -> Zone {
        var z = Zone.make(.slider, rect: rect)
        z.label = label; z.icon = icon
        z.slider = SliderConfig(source: source, orientation: orientation, rangeMin: 0, rangeMax: 100)
        return z
    }

    // Both layouts use the same 560 × 350 design surface. The engine stores fractions.
    private static func frame(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> NormRect {
        NormRect(x: x / 560, y: y / 350, w: w / 560, h: h / 350)
    }

    private static func numpadLayout(buffered: Bool) -> [Zone] {
        let volume = slider(.volume, label: "Volume", icon: "speaker.wave.2.fill",
                            rect: frame(10, 10, 250, 161), orientation: .horizontal)
        let brightness = slider(.brightness, label: "Brightness", icon: "sun.max",
                                rect: frame(10, 179, 250, 161), orientation: .horizontal)
        let pad = numpad(rect: buffered ? frame(274, 77, 274, 263) : frame(274, 10, 274, 330), buffered: buffered)
        guard buffered else { return [volume, brightness, pad] }
        var input = Zone.make(.input, rect: frame(274, 10, 274, 64))
        input.label = "0"
        return [input, volume, brightness, pad]
    }

    public static let all: [ProfileTemplate] = [
        ProfileTemplate(id: "numpad-sliders", title: "Numpad · Direct",
                        detail: "Type each digit into the active app immediately.") {
            numpadLayout(buffered: false)
        },
        ProfileTemplate(id: "numpad-buffered", title: "Numpad · Buffered",
                        detail: "Review the number in Ondo. Release to type or press Esc to cancel.") {
            numpadLayout(buffered: true)
        },
        ProfileTemplate(id: "media-windows", title: "Media & windows",
                        detail: "Vertical sliders, current track in Music, playback and window controls.") {
            let vol = slider(.volume, label: "Volume", icon: "speaker.wave.2.fill", rect: frame(10, 10, 121, 330))
            let bri = slider(.brightness, label: "Brightness", icon: "sun.max", rect: frame(139, 10, 121, 330))
            var track = Zone.make(.status, rect: frame(274, 10, 274, 88))
            track.status = StatusConfig(source: .track, interval: 3)
            track.label = "Music"
            func button(_ label: String, _ icon: String, _ rect: NormRect, _ action: ActionRef) -> Zone {
                var zone = Zone.make(.button, rect: rect)
                zone.label = label; zone.icon = icon
                zone.bindings = Bindings(tap: [action])
                return zone
            }
            return [vol, bri, track,
                    button("", "backward.end.fill", frame(286, 104, 78, 78), ActionRef("media.previous")),
                    button("", "playpause.fill", frame(372, 104, 78, 78), ActionRef("media.playPause")),
                    button("", "forward.end.fill", frame(458, 104, 78, 78), ActionRef("media.next")),
                    button("Left half", "rectangle.lefthalf.filled", frame(274, 202, 134, 66), ActionRef("window.snap", ["position": "left"])),
                    button("Right half", "rectangle.righthalf.filled", frame(414, 202, 134, 66), ActionRef("window.snap", ["position": "right"])),
                    button("Center", "rectangle.center.inset.filled", frame(274, 274, 134, 66), ActionRef("window.snap", ["position": "center"])),
                    button("Fill", "rectangle.fill", frame(414, 274, 134, 66), ActionRef("window.snap", ["position": "maximize"]))]
        },
        ProfileTemplate(id: "volume-brightness", title: "Volume & brightness",
                        detail: "Two big vertical sliders.") {
            [slider(.volume, label: "Volume", icon: "speaker.wave.2.fill", rect: NormRect(x: 0.15, y: 0.08, w: 0.30, h: 0.84)),
             slider(.brightness, label: "Brightness", icon: "sun.max.fill", rect: NormRect(x: 0.55, y: 0.08, w: 0.30, h: 0.84))]
        },
        ProfileTemplate(id: "compact-sliders", title: "Volume & brightness · horizontal",
                        detail: "Two horizontal waves, with volume above brightness.") {
            [slider(.volume, label: "Volume", icon: "speaker.wave.2.fill",
                    rect: NormRect(x: 0.02, y: 0.17, w: 0.96, h: 0.32), orientation: .horizontal),
             slider(.brightness, label: "Brightness", icon: "sun.max.fill",
                    rect: NormRect(x: 0.02, y: 0.51, w: 0.96, h: 0.32), orientation: .horizontal)]
        },
        ProfileTemplate(id: "media", title: "Media",
                        detail: "Previous, play/pause, next.") {
            func b(_ label: String, _ icon: String, _ id: String, _ x: Double) -> Zone {
                var z = Zone.make(.button, rect: NormRect(x: x, y: 0.30, w: 0.28, h: 0.40))
                z.label = label; z.icon = icon
                z.bindings = Bindings(tap: [ActionRef(id)])
                return z
            }
            return [b("Previous", "backward.fill", "media.previous", 0.04),
                    b("Play / Pause", "playpause.fill", "media.playPause", 0.36),
                    b("Next", "forward.fill", "media.next", 0.68)]
        },
        ProfileTemplate(id: "windows", title: "Window management",
                        detail: "Left half, right half, maximize, next display.") {
            func b(_ label: String, _ icon: String, _ pos: String, _ rect: NormRect) -> Zone {
                var z = Zone.make(.button, rect: rect)
                z.label = label; z.icon = icon
                z.bindings = Bindings(tap: [ActionRef("window.snap", ["position": pos])])
                return z
            }
            return [b("Left", "rectangle.lefthalf.filled", "left", NormRect(x: 0.02, y: 0.04, w: 0.47, h: 0.60)),
                    b("Right", "rectangle.righthalf.filled", "right", NormRect(x: 0.51, y: 0.04, w: 0.47, h: 0.60)),
                    b("Maximize", "arrow.up.left.and.arrow.down.right", "maximize", NormRect(x: 0.02, y: 0.68, w: 0.47, h: 0.28)),
                    { var z = b("Next display", "display.2", "center", NormRect(x: 0.51, y: 0.68, w: 0.47, h: 0.28))
                      z.bindings = Bindings(tap: [ActionRef("window.nextScreen")]); return z }()]
        },
        ProfileTemplate(id: "arrows", title: "Arrow keys & Return",
                        detail: "A D-pad with auto-repeat.") {
            func b(_ label: String, _ icon: String, _ combo: String, _ rect: NormRect, repeatOn: Bool = true) -> Zone {
                var z = Zone.make(.button, rect: rect)
                z.label = label; z.icon = icon
                z.bindings = Bindings(tap: key(combo), autoRepeat: repeatOn)
                return z
            }
            return [b("Up", "chevron.up", "up", NormRect(x: 0.35, y: 0.04, w: 0.30, h: 0.30)),
                    b("Left", "chevron.left", "left", NormRect(x: 0.02, y: 0.36, w: 0.30, h: 0.30)),
                    b("Down", "chevron.down", "down", NormRect(x: 0.35, y: 0.68, w: 0.30, h: 0.30)),
                    b("Right", "chevron.right", "right", NormRect(x: 0.68, y: 0.36, w: 0.30, h: 0.30)),
                    b("Return", "return", "return", NormRect(x: 0.68, y: 0.68, w: 0.30, h: 0.30), repeatOn: false)]
        },
    ]

    public static func template(id: String) -> ProfileTemplate? { all.first { $0.id == id } }

    /// The profile the app starts with.
    public static func defaultProfile() -> Profile {
        Profile(name: "Default", zones: template(id: "numpad-sliders")!.zones())
    }
}
