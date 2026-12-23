import CoreGraphics
import Foundation

public struct Display {
    let bounds: CGRect
    let metresPerPoint: CGSize

    public init?(bounds: CGRect, millimetres: CGSize) {
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        self.bounds = bounds
        if millimetres.width > 0, millimetres.height > 0 {
            metresPerPoint = CGSize(width: millimetres.width / bounds.width / 1000,
                                    height: millimetres.height / bounds.height / 1000)
        } else {
            let fallback = 0.0254 / 72
            metresPerPoint = CGSize(width: fallback, height: fallback)
        }
    }

    func metres(from start: CGPoint, to end: CGPoint) -> Double {
        let dx = end.x - start.x, dy = end.y - start.y
        let length = hypot(dx * metresPerPoint.width, dy * metresPerPoint.height)
        if bounds.contains(start) && bounds.contains(end) { return length }

        // Clip the segment to this display so gaps and adjacent screens aren't billed at its scale.
        var entry = 0.0, exit = 1.0
        for (origin, delta, low, high) in [(start.x, dx, bounds.minX, bounds.maxX),
                                           (start.y, dy, bounds.minY, bounds.maxY)] {
            if delta == 0 {
                guard origin >= low && origin < high else { return 0 }
                continue
            }
            let a = (low - origin) / delta, b = (high - origin) / delta
            entry = max(entry, min(a, b))
            exit = min(exit, max(a, b))
            if exit <= entry { return 0 }
        }
        return length * (exit - entry)
    }
}

public struct CursorPath {
    private var previous: CGPoint?
    private let displays: [Display]

    public init(displays: [Display]) {
        self.displays = displays
    }

    public mutating func reset() { previous = nil }

    public mutating func move(to point: CGPoint) -> Double {
        defer { previous = point }
        guard let previous, previous != point else { return 0 }
        if let screen = displays.first(where: { $0.bounds.contains(previous) && $0.bounds.contains(point) }) {
            return screen.metres(from: previous, to: point)
        }
        return displays.reduce(0) { $0 + $1.metres(from: previous, to: point) }
    }
}
