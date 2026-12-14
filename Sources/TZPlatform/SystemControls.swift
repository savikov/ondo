import Foundation
import CoreAudio
import CoreGraphics

/// Volume (CoreAudio) and display brightness (private DisplayServices, loaded lazily).
/// Every call fails soft: a missing symbol or device just returns nil / false.
public enum SystemControls {
    // MARK: Volume

    private static let virtualMainVolume: AudioObjectPropertySelector = 0x766D7663 // 'vmvc'

    private static func outputDevice() -> AudioObjectID? {
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                              mScope: kAudioObjectPropertyScopeGlobal,
                                              mElement: kAudioObjectPropertyElementMain)
        let st = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id)
        return (st == noErr && id != kAudioObjectUnknown) ? id : nil
    }

    /// 0...1
    public static func volume() -> Double? {
        guard let dev = outputDevice() else { return nil }
        var addr = AudioObjectPropertyAddress(mSelector: virtualMainVolume,
                                              mScope: kAudioDevicePropertyScopeOutput,
                                              mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectHasProperty(dev, &addr) else { return nil }
        var v = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &v) == noErr else { return nil }
        return Double(v)
    }

    @discardableResult
    public static func setVolume(_ value: Double) -> Bool {
        guard let dev = outputDevice() else { return false }
        var addr = AudioObjectPropertyAddress(mSelector: virtualMainVolume,
                                              mScope: kAudioDevicePropertyScopeOutput,
                                              mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectHasProperty(dev, &addr) else { return false }
        var v = Float32(min(max(value, 0), 1))
        let st = AudioObjectSetPropertyData(dev, &addr, 0, nil, UInt32(MemoryLayout<Float32>.size), &v)
        if st == noErr, v > 0, isMuted() { setMuted(false) }
        return st == noErr
    }

    public static func isMuted() -> Bool {
        guard let dev = outputDevice() else { return false }
        var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute,
                                              mScope: kAudioDevicePropertyScopeOutput,
                                              mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectHasProperty(dev, &addr) else { return false }
        var m = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &m) == noErr else { return false }
        return m != 0
    }

    @discardableResult
    public static func setMuted(_ muted: Bool) -> Bool {
        guard let dev = outputDevice() else { return false }
        var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute,
                                              mScope: kAudioDevicePropertyScopeOutput,
                                              mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectHasProperty(dev, &addr) else { return false }
        var m = UInt32(muted ? 1 : 0)
        return AudioObjectSetPropertyData(dev, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &m) == noErr
    }

    // MARK: Brightness (private API)

    private typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightness = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private static let displayServices: UnsafeMutableRawPointer? =
        dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)

    private static let getFn: GetBrightness? = {
        guard let h = displayServices, let s = dlsym(h, "DisplayServicesGetBrightness") else { return nil }
        return unsafeBitCast(s, to: GetBrightness.self)
    }()

    private static let setFn: SetBrightness? = {
        guard let h = displayServices, let s = dlsym(h, "DisplayServicesSetBrightness") else { return nil }
        return unsafeBitCast(s, to: SetBrightness.self)
    }()

    public static var brightnessAvailable: Bool { getFn != nil && setFn != nil }

    /// The built-in display if there is one, otherwise the main display.
    private static func brightnessDisplay() -> CGDirectDisplayID {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        if CGGetActiveDisplayList(16, &ids, &count) == .success {
            for id in ids.prefix(Int(count)) where CGDisplayIsBuiltin(id) != 0 { return id }
        }
        return CGMainDisplayID()
    }

    /// 0...1
    public static func brightness() -> Double? {
        guard let fn = getFn else { return nil }
        var v: Float = 0
        return fn(brightnessDisplay(), &v) == 0 ? Double(v) : nil
    }

    @discardableResult
    public static func setBrightness(_ value: Double) -> Bool {
        guard let fn = setFn else { return false }
        return fn(brightnessDisplay(), Float(min(max(value, 0), 1))) == 0
    }
}
