import Foundation

/// The characters typed into the overlay's input field.
public final class InputBuffer {
    public private(set) var text = ""
    public var maxLength = 24
    public var onChange: (() -> Void)?

    public init() {}

    public func append(_ s: String) {
        guard !s.isEmpty else { return }
        text += s
        if text.count > maxLength { text = String(text.suffix(maxLength)) }
        onChange?()
    }

    public func backspace() {
        guard !text.isEmpty else { return }
        text.removeLast()
        onChange?()
    }

    public func clear() {
        guard !text.isEmpty else { return }
        text = ""
        onChange?()
    }
}
