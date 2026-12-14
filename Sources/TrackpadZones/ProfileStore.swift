import Foundation
import TZCore

enum ProfileStore {
    static let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("TrackpadZones", isDirectory: true)
    static let fileURL = directory.appendingPathComponent("profiles.json")

    static func load() throws -> ProfileLibrary {
        if FileManager.default.fileExists(atPath: fileURL.path) {
            return try ProfileLibrary.decode(Data(contentsOf: fileURL))
        }
        let legacy = directory.appendingPathComponent("profile.json")
        guard FileManager.default.fileExists(atPath: legacy.path) else {
            return ProfileLibrary(profile: Templates.defaultProfile())
        }
        return ProfileLibrary(profile: try ProfileCodec.decode(Data(contentsOf: legacy)))
    }

    static func save(_ library: ProfileLibrary) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try library.encode().write(to: fileURL, options: .atomic)
    }
}
