import Foundation
import AppKit
import TZCore

extension ActionDispatcher {
    static let httpSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.urlCache = nil
        return URLSession(configuration: config)
    }()

    func registerBuiltins() {
        // Keyboard
        register("key.press") { ref, _ in
            if let c = KeyCombo.parse(ref.string("combo")) { KeyInjector.press(c) }
        }
        register("key.type") { ref, _ in KeyInjector.type(ref.string("text")) }
        registerAsync("key.sequence") { ref, dispatcher, done in
            let combos = ref.string("combos").split(separator: ",").compactMap { KeyCombo.parse(String($0)) }
            guard !combos.isEmpty else { done(); return }
            let delay = min(60, max(0, ref.double("delay", default: 40)) / 1000)
            for (i, c) in combos.enumerated() {
                dispatcher.after(delay * Double(i)) {
                    KeyInjector.press(c)
                    if i == combos.count - 1 { done() }
                }
            }
        }
        register("input.append") { ref, d in d.input.append(ref.string("char")) }

        // Mouse
        register("mouse.click") { ref, _ in
            KeyInjector.click(right: ref.string("button") == "right", double: ref.bool("double"))
        }
        register("mouse.scroll") { ref, _ in KeyInjector.scroll(dx: ref.int("dx"), dy: ref.int("dy", default: 3)) }
        register("mouse.move") { ref, _ in
            KeyInjector.moveCursor(x: ref.double("x", default: 0.5), y: ref.double("y", default: 0.5))
        }

        // System
        register("system.volumeStep") { ref, _ in
            let v = (SystemControls.volume() ?? 0) + ref.double("delta", default: 5) / 100
            SystemControls.setVolume(v)
        }
        register("system.mute") { _, _ in SystemControls.setMuted(!SystemControls.isMuted()) }
        register("system.brightnessStep") { ref, _ in
            let v = (SystemControls.brightness() ?? 0.5) + ref.double("delta", default: 5) / 100
            SystemControls.setBrightness(v)
        }
        register("system.keyboardBacklight") { ref, _ in
            KeyInjector.media(ref.string("direction") == "down" ? .illuminationDown : .illuminationUp)
        }
        register("system.lockScreen") { _, _ in
            KeyInjector.press(KeyCombo(keyCode: KeyCodes.code(for: "q")!, modifiers: [.control, .command]))
        }
        registerAsync("system.screenshot") { ref, dispatcher, done in
            switch ref.string("mode") {
            case "screen": KeyInjector.press(KeyCombo(keyCode: KeyCodes.code(for: "3")!, modifiers: [.command, .shift]))
            case "window":
                KeyInjector.press(KeyCombo(keyCode: KeyCodes.code(for: "4")!, modifiers: [.command, .shift]))
                dispatcher.after(0.15) {
                    KeyInjector.press(KeyCombo(keyCode: KeyCodes.code(for: "space")!, modifiers: []))
                    done()
                }
                return
            default: KeyInjector.press(KeyCombo(keyCode: KeyCodes.code(for: "4")!, modifiers: [.command, .shift]))
            }
            done()
        }

        // Media
        register("media.playPause") { _, _ in KeyInjector.media(.playPause) }
        register("media.next") { _, _ in KeyInjector.media(.next) }
        register("media.previous") { _, _ in KeyInjector.media(.previous) }

        // Apps
        registerAsync("app.launch") { ref, _, done in
            let app = ref.string("app").trimmingCharacters(in: .whitespaces)
            guard !app.isEmpty else { done(); return }
            let isBundleID = app.contains(".") && !app.contains(" ") && !app.hasSuffix(".app")
            ScriptRunner.run("/usr/bin/open", isBundleID ? ["-b", app] : ["-a", app]) { _, _ in done() }
        }
        registerAsync("app.open") { ref, _, done in
            let t = ref.string("target").trimmingCharacters(in: .whitespaces)
            guard !t.isEmpty else { done(); return }
            ScriptRunner.run("/usr/bin/open", ["--", (t as NSString).expandingTildeInPath]) { _, _ in done() }
        }

        // Windows
        register("window.snap") { ref, _ in WindowManager.snap(ref.string("position", default: "left")) }
        register("window.nextScreen") { _, _ in WindowManager.moveToNextScreen() }

        // Scripts
        registerAsync("script.shell") { ref, _, done in ScriptRunner.shell(ref.string("command")) { _, _ in done() } }
        registerAsync("script.applescript") { ref, _, done in
            ScriptRunner.run("/usr/bin/osascript", ["-e", ref.string("source")]) { _, _ in done() }
        }
        registerAsync("script.shortcut") { ref, _, done in
            let n = ref.string("name")
            guard !n.isEmpty else { done(); return }
            ScriptRunner.run("/usr/bin/shortcuts", ["run", n]) { _, _ in done() }
        }
        registerAsync("script.http") { ref, _, done in
            guard let url = URL(string: ref.string("url")), ["http", "https"].contains(url.scheme?.lowercased()) else { done(); return }
            var req = URLRequest(url: url, timeoutInterval: 15)
            req.httpMethod = ref.string("method", default: "GET")
            let body = ref.string("body")
            if !body.isEmpty, req.httpMethod != "GET" { req.httpBody = Data(body.utf8) }
            Self.httpSession.dataTask(with: req) { _, _, _ in DispatchQueue.main.async { done() } }.resume()
        }

        registerAsync("chain.pause") { ref, dispatcher, done in
            dispatcher.after(min(3600, max(0, ref.double("ms", default: 250) / 1000)), perform: done)
        }
        register("overlay.profile") { ref, d in
            if let id = UUID(uuidString: ref.string("profile")) { d.onProfile?(id) }
        }

        // Overlay
        register("overlay.nextPage") { _, d in d.onPageNavigation?(.next) }
        register("overlay.previousPage") { _, d in d.onPageNavigation?(.previous) }
        register("overlay.showPage") { ref, d in
            if let id = UUID(uuidString: ref.string("page")) { d.onPageNavigation?(.page(id)) }
        }
        register("overlay.clearInput") { _, d in d.input.clear() }
        register("overlay.backspace") { _, d in d.input.backspace() }
        register("overlay.pasteInput") { _, d in
            let text = d.input.text
            if !text.isEmpty { KeyInjector.type(text); d.input.clear() }
        }
        register("overlay.copyInput") { _, d in
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(d.input.text, forType: .string)
        }
    }
}
