import Foundation
import CMultitouch
import TZCore

/// Raw trackpad contacts via the private MultitouchSupport framework (isolated behind CMultitouch).
/// Frames arrive on a MultitouchSupport thread; `onFrame` is called on the MAIN queue.
public final class TouchSource {
    public var onFrame: (([TouchPoint], Double) -> Void)?
    /// Inactive contacts are tracked only to ignore fingers already down on activation.
    public var isActive = false {
        didSet {
            lock.lock(); defer { lock.unlock() }
            guard active != isActive else { return }
            active = isActive
            generation += 1
            pending.removeAll()
            // Fingers already down when the mode starts must not trigger anything.
            ignored = isActive ? Set(devices.values.flatMap { $0.identifiers.values }) : []
        }
    }

    private let lock = NSLock()
    private struct Device {
        var identifiers: [Int32: Int] = [:]
        var points: [TouchPoint] = []
    }
    private var active = false
    private var ignored = Set<Int>()
    private var devices: [UInt64: Device] = [:]
    private var nextID = 0
    private var generation = 0
    private var pending: [([TouchPoint], Double)] = []
    private var scheduled = false
    public private(set) var deviceCount = 0

    public init() {}

    public var devicesChanged: Bool { tz_mt_devices_changed() }
    public static var isAvailable: Bool { tz_mt_available() }

    /// Starts (or refreshes) device observation. Call again to pick up a newly connected trackpad.
    @discardableResult
    public func start() -> Int {
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        deviceCount = Int(tz_mt_start({ ctx, device, builtIn, touches, count, ts in
            guard let ctx else { return }
            Unmanaged<TouchSource>.fromOpaque(ctx).takeUnretainedValue()
                .receive(device: device, touches: touches, count: Int(count), time: ts)
        }, ctx))
        return deviceCount
    }

    public func stop() {
        isActive = false
        tz_mt_stop()
        lock.lock(); devices.removeAll(); lock.unlock()
        deviceCount = 0
    }

    func receive(device: UInt64, touches: UnsafePointer<TZRawTouch>?, count: Int, time: Double) {
        lock.lock()
        let previous = devices[device] ?? Device()
        var points: [TouchPoint] = []
        var identifiers: [Int32: Int] = [:]
        if let touches {
            for i in 0..<count {
                let t = touches[i]
                // 3 = making contact, 4 = touching. Hover / breaking / leaving are not contacts.
                guard t.state == 3 || t.state == 4 else { continue }
                let id: Int
                if let existing = previous.identifiers[t.identifier] { id = existing }
                else { id = nextID; nextID += 1 }
                identifiers[t.identifier] = id
                points.append(TouchPoint(id: id, x: Double(t.x), y: 1 - Double(t.y), size: Double(t.size), deviceID: device))
            }
        }
        let lifted = Set(previous.identifiers.values).subtracting(identifiers.values)
        ignored.subtract(lifted)
        devices[device] = points.isEmpty ? nil : Device(identifiers: identifiers, points: points)
        guard active else { lock.unlock(); return }
        let combined = devices.values.flatMap(\.points).filter { !ignored.contains($0.id) }.sorted { $0.id < $1.id }
        // Keep contact transitions as well as movement; a down/up pair may arrive before the main queue runs.
        pending.append((combined, time))
        let needsSchedule = !scheduled
        scheduled = true
        lock.unlock()

        if needsSchedule {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.lock.lock()
                let frames = self.pending
                let generation = self.generation
                self.pending.removeAll(keepingCapacity: true)
                self.scheduled = false
                self.lock.unlock()
                for frame in frames {
                    self.lock.lock()
                    let deliver = self.active && self.generation == generation
                    self.lock.unlock()
                    guard deliver else { break }
                    self.onFrame?(frame.0, frame.1)
                }
            }
        }
    }
}
