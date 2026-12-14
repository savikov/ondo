import Foundation

/// Local routing rules stay on this Mac when an individual profile is shared.
public struct ProfileLibrary: Codable, Equatable {
    public var profiles: [Profile]
    public var defaultID: UUID
    public private(set) var apps: [String: UUID] = [:]
    public var excluded: Set<String> = []

    public init(profile: Profile) {
        profiles = [profile]
        defaultID = profile.id
    }

    public func target(for bundle: String?) -> UUID? {
        guard let bundle else { return defaultID }
        return excluded.contains(bundle) ? nil : apps[bundle] ?? defaultID
    }

    public mutating func assign(_ bundle: String, to id: UUID?) {
        guard !bundle.isEmpty else { return }
        apps[bundle] = id
    }

    public mutating func remove(_ id: UUID) {
        guard profiles.count > 1 else { return }
        profiles.removeAll { $0.id == id }
        apps = apps.filter { $0.value != id }
        if defaultID == id { defaultID = profiles[0].id }
    }

    public func encode() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    public static func decode(_ data: Data) throws -> Self {
        var library = try JSONDecoder().decode(Self.self, from: data)
        let ids = Set(library.profiles.map(\.id))
        guard ids.count == library.profiles.count, ids.contains(library.defaultID),
              library.apps.values.allSatisfy(ids.contains) else { throw CocoaError(.fileReadCorruptFile) }
        library.profiles = try library.profiles.map(ProfileCodec.validate)
        return library
    }
}
