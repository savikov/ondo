import Foundation

public enum ScriptRunner {
    private static let queue = DispatchQueue(label: "trackpadzones.scripts", qos: .userInitiated, attributes: .concurrent)

    /// Keep up to 64 KiB of stdout and request termination after the timeout.
    public static func run(_ executable: String, _ arguments: [String], env: [String: String] = [:],
                           timeout: TimeInterval = 30, completion: ((String, Int32) -> Void)? = nil) {
        queue.async {
            let (out, code) = runSync(executable, arguments, env: env, timeout: timeout)
            if let completion { DispatchQueue.main.async { completion(out, code) } }
        }
    }

    public static func runSync(_ executable: String, _ arguments: [String], env: [String: String] = [:],
                               timeout: TimeInterval = 30) -> (String, Int32) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: executable)
        p.arguments = arguments
        var environment = ProcessInfo.processInfo.environment
        for (k, v) in env { environment[k] = v }
        p.environment = environment
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return ("", -1) }

        let killer = DispatchWorkItem { if p.isRunning { p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)
        var data = Data()
        let reader = pipe.fileHandleForReading
        // Continue draining the pipe after the limit so the child can finish writing.
        while true {
            let chunk = reader.readData(ofLength: 8192)
            if chunk.isEmpty { break }
            data.append(chunk.prefix(65_536 - data.count))
        }
        p.waitUntilExit()
        killer.cancel()
        let text = String(decoding: data, as: UTF8.self)
        return (text.trimmingCharacters(in: .whitespacesAndNewlines), p.terminationStatus)
    }

    public static func shell(_ command: String, env: [String: String] = [:], completion: ((String, Int32) -> Void)? = nil) {
        run("/bin/zsh", ["-c", command], env: env, completion: completion)
    }

    public static func shellSync(_ command: String, env: [String: String] = [:], timeout: TimeInterval = 10) -> String {
        runSync("/bin/zsh", ["-c", command], env: env, timeout: timeout).0
    }

    /// Formats a number for `{value}` / `$TZ_VALUE`: no trailing ".0".
    public static func format(_ v: Double) -> String {
        String(format: v == v.rounded() ? "%.0f" : "%.3f", v)
    }
}
