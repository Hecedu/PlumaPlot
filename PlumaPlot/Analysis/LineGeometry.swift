//
//  LineGeometry.swift
//  PlumaPlot
//

import CoreGraphics

nonisolated extension CGPoint {
    /// The closest point to this one on a straight line between two others.
    func closestPoint(from start: CGPoint, to end: CGPoint) -> CGPoint {
        let (dx, dy) = (end.x - start.x, end.y - start.y)
        let lengthSquared = dx * dx + dy * dy
        guard lengthSquared > 0 else { return start }
        let part = (((x - start.x) * dx + (y - start.y) * dy) / lengthSquared).clamped(to: 0...1)
        return CGPoint(x: start.x + part * dx, y: start.y + part * dy)
    }
}
