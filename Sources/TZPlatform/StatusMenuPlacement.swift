import CoreGraphics

public enum StatusMenuPlacement {
    public static let width: CGFloat = 294

    /// AppKit screen coordinates. Keep the top fixed when setup or status messages change.
    public static func frame(button: CGRect, visible: CGRect, height: CGFloat) -> CGRect {
        let x = min(max(button.midX - width / 2, visible.minX + 8), visible.maxX - width - 8)
        let top = min(button.minY, visible.maxY) - 6
        return CGRect(x: x, y: top - height, width: width, height: height)
    }
}
