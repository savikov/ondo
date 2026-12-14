import Foundation

/// A point in normalized trackpad space.
/// Origin is the TOP-LEFT corner of the trackpad (like the editor canvas), both axes 0...1.
public struct NormPoint: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }
}

/// A rectangle in normalized trackpad space (top-left origin).
public struct NormRect: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var w: Double
    public var h: Double

    public init(x: Double, y: Double, w: Double, h: Double) {
        self.x = x; self.y = y; self.w = w; self.h = h
    }

    public var maxX: Double { x + w }
    public var maxY: Double { y + h }

    public func contains(_ p: NormPoint) -> Bool {
        p.x >= x && p.x <= maxX && p.y >= y && p.y <= maxY
    }

    /// Keeps the rect inside 0...1 and at least `minSize` big.
    public func clamped(minSize: Double = 0.02) -> NormRect {
        let nw = min(max(w, minSize), 1)
        let nh = min(max(h, minSize), 1)
        let nx = min(max(x, 0), 1 - nw)
        let ny = min(max(y, 0), 1 - nh)
        return NormRect(x: nx, y: ny, w: nw, h: nh)
    }

    /// Snaps all edges to a grid of `step` (e.g. 1/24). `step <= 0` disables snapping.
    public func snapped(to step: Double, minSize: Double = 0.02) -> NormRect {
        guard step > 0 else { return clamped(minSize: minSize) }
        func s(_ v: Double) -> Double { (v / step).rounded() * step }
        let x0 = s(x), y0 = s(y)
        let x1 = max(s(maxX), x0 + step), y1 = max(s(maxY), y0 + step)
        return NormRect(x: x0, y: y0, w: x1 - x0, h: y1 - y0).clamped(minSize: minSize)
    }
}
