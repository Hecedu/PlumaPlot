//
//  PlaneGeometry.swift
//  PlumaPlot
//

import CoreGraphics

nonisolated extension CGPoint {
    var isFinite: Bool { x.isFinite && y.isFinite }

    func distance(to other: CGPoint) -> Double { hypot(x - other.x, y - other.y) }

    /// The place at a part of the way to another point, which is at 1. It can also be past that point.
    func moved(towards end: CGPoint, by part: Double) -> CGPoint {
        CGPoint(x: x + part * (end.x - x), y: y + part * (end.y - y))
    }

    /// The closest point to this one on a straight line between two others.
    func closestPoint(onLineFrom start: CGPoint, to end: CGPoint) -> CGPoint {
        let (dx, dy) = (end.x - start.x, end.y - start.y)
        let lengthSquared = dx * dx + dy * dy
        guard lengthSquared > 0 else { return start }
        let part = ((x - start.x) * dx + (y - start.y) * dy) / lengthSquared
        return start.moved(towards: end, by: part.clamped(to: 0...1))
    }

    func distance(toLineFrom start: CGPoint, to end: CGPoint) -> Double {
        distance(to: closestPoint(onLineFrom: start, to: end))
    }

    static func + (point: CGPoint, vector: CGVector) -> CGPoint {
        CGPoint(x: point.x + vector.dx, y: point.y + vector.dy)
    }
}

nonisolated extension CGVector {
    static func * (factor: Double, vector: CGVector) -> CGVector {
        CGVector(dx: factor * vector.dx, dy: factor * vector.dy)
    }
}

nonisolated extension CGSize {
    /// Of a picture this large in points.
    /// - Parameter scale: Pixels per point.
    func pixels(at scale: Double) -> CGSize {
        CGSize(width: (width * scale).rounded(), height: (height * scale).rounded())
    }

    static func / (size: CGSize, divisor: Double) -> CGSize {
        CGSize(width: size.width / divisor, height: size.height / divisor)
    }
}

nonisolated extension CGRect {
    init(center: CGPoint, size: CGSize) {
        self.init(
            x: center.x - size.width / 2, y: center.y - size.height / 2,
            width: size.width, height: size.height
        )
    }

    init(center: CGPoint, radius: Double) {
        self.init(center: center, size: CGSize(width: 2 * radius, height: 2 * radius))
    }

    var center: CGPoint { CGPoint(x: midX, y: midY) }
}

nonisolated extension ClosedRange<Double> {
    /// The part in which a number stays within limits, as it changes evenly over the range. With one step for
    /// each axis, this finds the part of a line that is in a frame or in a cube.
    ///
    /// - Parameters:
    ///   - start: The number at 0.
    ///   - change: From 0 to 1.
    func part(from start: Double, changingBy change: Double, within limits: Self) -> Self? {
        guard change != 0 else { return limits.contains(start) ? self : nil }
        let ends = [(limits.lowerBound - start) / change, (limits.upperBound - start) / change]
        let low = Swift.max(lowerBound, ends.min()!), high = Swift.min(upperBound, ends.max()!)
        return low <= high ? low...high : nil
    }
}

/// How fast a function changes along both axes.
nonisolated func slope(of function: (CGPoint) -> Double, at point: CGPoint, step: Double) -> CGVector {
    func change(_ dx: Double, _ dy: Double) -> Double {
        (function(CGPoint(x: point.x + dx, y: point.y + dy))
            - function(CGPoint(x: point.x - dx, y: point.y - dy))) / (2 * step)
    }
    return CGVector(dx: change(step, 0), dy: change(0, step))
}

// MARK: Along the axis of a function's input

nonisolated extension CGPoint {
    init(input: Double, value: Double, along axis: MathExpression.Axis) {
        self = axis == .horizontal ? CGPoint(x: input, y: value) : CGPoint(x: value, y: input)
    }

    func position(along axis: MathExpression.Axis) -> Double { axis == .horizontal ? x : y }
}

nonisolated extension CGSize {
    func length(along axis: MathExpression.Axis) -> Double { axis == .horizontal ? width : height }
}
