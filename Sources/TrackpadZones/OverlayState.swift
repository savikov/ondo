import SwiftUI
import TZCore

/// Everything the overlay view draws. Updated by `AppModel`.
final class OverlayState: ObservableObject {
    @Published var profile: Profile = Templates.defaultProfile()
    @Published var snapshot = EngineSnapshot()
    @Published var pageID: UUID?
    @Published var inputText = ""
    @Published var statusTexts: [UUID: String] = [:]
}

final class TouchPreviewState: ObservableObject {
    @Published var snapshot = EngineSnapshot()
}
