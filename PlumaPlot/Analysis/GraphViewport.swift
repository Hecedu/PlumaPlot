//
//  GraphViewport.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation

/// The part of the plane on screen. Both axes share one scale, so circles look round.
nonisolated struct GraphViewport: Equatable {
    /// Wide enough to explore, narrow enough that Double still resolves single points.
    static let scaleRange = 1e-4...1e7
    private static let centerRange: ClosedRange<CGFloat> = -1e8...1e8

    /// The math coordinates in the middle of the view.
    private(set) var center = CGPoint.zero
    /// Screen points per math unit.
    private(set) var scale = 60.0
    /// How far the plane is turned on screen, in radians and counterclockwise, up to half a turn either way.
    private(set) var angle = 0.0
    /// Of the angle, and exact for quarter turns.
    private var cosine = 1.0
    private var sine = 0.0
    /// How far it can zoom.
    private var scaleLimits = Self.scaleRange

    init() {}

    init(
        center: CGPoint, scale: Double, angle: Double = 0, scaleRange: ClosedRange<Double> = Self.scaleRange
    ) {
        scaleLimits = scaleRange
        self.scale = scale.clamped(to: scaleRange)
        turn(to: angle)
        self.center(on: center)
    }

    /// Shows all of an area, as large as possible.
    init(fitting area: CGRect, in size: CGSize, scaleRange: ClosedRange<Double>) {
        center = area.center
        scaleLimits = scaleRange
        scale = min(size.width / area.width, size.height / area.height).clamped(to: scaleRange)
    }

    /// Shows a part of the plane as wide as the view, with the same limits.
    mutating func show(center: CGPoint, width: Double, in size: CGSize) {
        self.center(on: center)
        zoom(to: size.width / width)
    }

    func screenPoint(x: Double, y: Double, in size: CGSize) -> CGPoint {
        var (right, up) = (x - center.x, y - center.y)
        // Points can be infinitely far away, which only works out without turning them.
        if angle != 0 { (right, up) = (right * cosine - up * sine, right * sine + up * cosine) }
        return CGPoint(x: size.width / 2 + right * scale, y: size.height / 2 - up * scale)
    }

    func mathPoint(at point: CGPoint, in size: CGSize) -> CGPoint {
        let shift = mathVector(CGVector(dx: point.x - size.width / 2, dy: point.y - size.height / 2))
        return CGPoint(x: center.x + shift.dx, y: center.y + shift.dy)
    }

    /// What is in view along an axis, if the plane isn't turned.
    func visibleRange(along axis: MathExpression.Axis, in size: CGSize) -> ClosedRange<Double> {
        let middle = center.position(along: axis), radius = size.length(along: axis) / scale / 2
        return middle - radius...middle + radius
    }

    /// How far a distance on screen goes in the plane.
    func mathVector(_ distance: CGVector) -> CGVector {
        let right = distance.dx / scale, up = -distance.dy / scale
        guard angle != 0 else { return CGVector(dx: right, dy: up) }
        return CGVector(dx: right * cosine + up * sine, dy: up * cosine - right * sine)
    }

    mutating func pan(by translation: CGSize) {
        let shift = mathVector(CGVector(dx: translation.width, dy: translation.height))
        center(on: CGPoint(x: center.x - shift.dx, y: center.y - shift.dy))
    }

    mutating func center(on point: CGPoint) {
        center = CGPoint(
            x: point.x.clamped(to: Self.centerRange),
            y: point.y.clamped(to: Self.centerRange)
        )
    }

    /// Moves and zooms so that all points are in view. A single one only needs moving.
    mutating func show(_ points: [CGPoint], in size: CGSize) {
        guard let left = points.map(\.x).min(), let right = points.map(\.x).max(),
              let bottom = points.map(\.y).min(), let top = points.map(\.y).max() else { return }
        center(on: CGPoint(x: left + (right - left) / 2, y: bottom + (top - bottom) / 2))
        let margin = 40.0
        let fitting = min(
            max(1, size.width - 2 * margin) / (right - left),
            max(1, size.height - 2 * margin) / (top - bottom)
        )
        if fitting.isFinite { zoom(to: fitting) }
    }

    /// For a view that is wider on the right. Everything stays where it is on screen.
    func widened(by width: Double) -> Self {
        var viewport = self
        viewport.pan(by: CGSize(width: -width / 2, height: 0))
        return viewport
    }

    /// Zooms around the middle of the view.
    mutating func zoom(by factor: Double) {
        zoom(to: scale * factor)
    }

    /// - Parameter scale: Screen points per math unit.
    mutating func zoom(to scale: Double) {
        self.scale = scale.clamped(to: scaleLimits)
    }

    /// Zooms so that whatever is under `anchor` stays there.
    mutating func zoom(by factor: Double, around anchor: CGPoint, in size: CGSize) {
        keep(anchor, in: size) { $0.zoom(by: factor) }
    }

    private mutating func keep(_ anchor: CGPoint, in size: CGSize, during change: (inout Self) -> Void) {
        let before = mathPoint(at: anchor, in: size)
        change(&self)
        let after = mathPoint(at: anchor, in: size)
        center(on: CGPoint(x: center.x + before.x - after.x, y: center.y + before.y - after.y))
    }

    // MARK: Turning

    /// Turns around the middle of the view. Close to a quarter turn, it is exactly that.
    mutating func turn(to angle: Double) {
        guard angle.isFinite else { return }
        let quarters = (angle / (.pi / 2)).rounded()
        guard abs(angle - quarters * .pi / 2) > 1e-9 else {
            let quarter = Int(quarters.remainder(dividingBy: 4))
            // Half a turn only goes one way.
            self.angle = quarter == -2 ? .pi : Double(quarter) * .pi / 2
            (cosine, sine) = quarter == 0 ? (1, 0) : abs(quarter) == 2 ? (-1, 0) : (0, Double(quarter))
            return
        }
        self.angle = angle.remainder(dividingBy: 2 * .pi)
        (cosine, sine) = (cos(self.angle), sin(self.angle))
    }

    /// Turns so that whatever is under `anchor` stays there.
    mutating func turn(to angle: Double, around anchor: CGPoint, in size: CGSize) {
        keep(anchor, in: size) { $0.turn(to: angle) }
    }

    /// Looks the same if the plane itself is turned by the angle.
    var upright: Self {
        guard angle != 0 else { return self }
        var viewport = self
        viewport.turn(to: 0)
        viewport.center(on: CGPoint(
            x: center.x * cosine - center.y * sine, y: center.x * sine + center.y * cosine
        ))
        return viewport
    }

    /// The one that `upright` is for.
    func turnedBack(to angle: Double) -> Self {
        var viewport = self
        viewport.turn(to: angle)
        guard viewport.angle != 0 else { return viewport }
        let (cosine, sine) = (viewport.cosine, viewport.sine)
        viewport.center(on: CGPoint(
            x: center.x * cosine + center.y * sine, y: center.y * cosine - center.x * sine
        ))
        return viewport
    }
}

/// Grid line spacing in math units: 1, 2 or 5 times a power of ten.
nonisolated struct GridSpacing {
    static let minimumMajorSpacing = 80.0

    let major: Double
    /// 1, 2 or 5.
    let leadingDigit: Int
    /// How many minor cells fit in a major one.
    let subdivisions: Int
    private let decimals: Int

    init(scale: Double) {
        self.init(major: Self.roundNumber(atLeast: Self.minimumMajorSpacing / scale))
    }

    /// The next 1, 2 or 5 times a power of ten.
    static func roundNumber(atLeast size: Double) -> Double {
        let magnitude = pow(10, floor(log10(size)))
        return ([1.0, 2, 5].first { $0 * magnitude >= size } ?? 10) * magnitude
    }

    init(major: Double) {
        self.major = major
        // The nudge keeps exact powers of ten from rounding down a decade.
        let exponent = floor(log10(major) + 1e-9)
        leadingDigit = Int((major / pow(10, exponent)).rounded())
        subdivisions = leadingDigit == 2 ? 4 : 5
        decimals = max(0, -Int(exponent))
    }

    func label(for value: Double) -> String {
        String(format: "%.\(decimals)f", value)
    }
}
