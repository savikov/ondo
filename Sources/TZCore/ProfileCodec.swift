import Foundation

public enum ProfileCodec {
    public enum CodecError: Error, LocalizedError {
        case unsupportedVersion(Int)
        public var errorDescription: String? {
            switch self {
            case .unsupportedVersion(let v): return "Profile version \(v) is newer than this app supports."
            }
        }
    }

    public static func encode(_ profile: Profile) throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try enc.encode(profile)
    }

    public static func decode(_ data: Data) throws -> Profile {
        try validate(JSONDecoder().decode(Profile.self, from: data))
    }

    static func validate(_ input: Profile) throws -> Profile {
        var profile = input
        guard Set(profile.pages.map(\.id)).count == profile.pages.count,
              Set(profile.zones.map(\.id)).count == profile.zones.count,
              profile.aspectRatio > 0 else { throw CocoaError(.fileReadCorruptFile) }
        if profile.version > Profile.currentVersion { throw CodecError.unsupportedVersion(profile.version) }
        let legacy = profile.version < 3
        profile.version = Profile.currentVersion
        profile.overlay.width = min(1000, max(280, profile.overlay.width))
        profile.overlay.opacity = min(1, max(0.3, profile.overlay.opacity))
        profile.tuning.repeatInterval = min(0.3, max(0.03, profile.tuning.repeatInterval))
        // Grid configs must stay consistent even for hand-edited files.
        for i in profile.zones.indices {
            if let g = profile.zones[i].grid { profile.zones[i].grid = GridConfig(rows: min(g.rows, 12), cols: min(g.cols, 12), cells: g.cells) }
            if var cfg = profile.zones[i].slider, cfg.source != .script {
                // In v2 only script sources used the stored range.
                cfg.rangeMin = legacy ? 0 : min(100, max(0, cfg.rangeMin))
                cfg.rangeMax = legacy ? 100 : min(100, max(0, cfg.rangeMax))
                profile.zones[i].slider = cfg
            }
            if let size = profile.zones[i].labelSize {
                profile.zones[i].labelSize = min(96, max(8, size))
            }
            if let interval = profile.zones[i].status?.interval {
                profile.zones[i].status?.interval = min(3600, max(0.5, interval))
            }
            if let length = profile.zones[i].input?.maxLength {
                profile.zones[i].input?.maxLength = min(200, max(1, length))
            }
            profile.zones[i].rect = profile.zones[i].rect.clamped()
            if var swipe = profile.zones[i].swipe {
                swipe.minimumDistance = min(max(swipe.minimumDistance, 0.02), 1)
                profile.zones[i].swipe = swipe
            }
        }
        return profile
    }
}
