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
    /// How far it can zoom.
    private var scaleLimits = Self.scaleRange

    init() {}

    /// Shows all of an area, as large as possible.
    init(fitting area: CGRect, in size: CGSize, scaleRange: ClosedRange<Double>) {
        center = CGPoint(x: area.midX, y: area.midY)
        scaleLimits = scaleRange
        scale = min(size.width / area.width, size.height / area.height).clamped(to: scaleRange)
    }

    /// Shows a part of the plane as wide as the view, with the same limits.
    mutating func show(center: CGPoint, width: Double, in size: CGSize) {
        moveCenter(to: center)
        scale = (size.width / width).clamped(to: scaleLimits)
    }

    func screenPoint(x: Double, y: Double, in size: CGSize) -> CGPoint {
        CGPoint(
            x: size.width / 2 + (x - center.x) * scale,
            y: size.height / 2 - (y - center.y) * scale
        )
    }

    func mathPoint(at point: CGPoint, in size: CGSize) -> CGPoint {
        CGPoint(
            x: center.x + (point.x - size.width / 2) / scale,
            y: center.y - (point.y - size.height / 2) / scale
        )
    }

    mutating func pan(by translation: CGSize) {
        moveCenter(to: CGPoint(
            x: center.x - translation.width / scale,
            y: center.y + translation.height / scale
        ))
    }

    mutating func center(on point: CGPoint) {
        moveCenter(to: point)
    }

    /// Moves and zooms so that all points are in view. A single one only needs moving.
    mutating func show(_ points: [CGPoint], in size: CGSize) {
        guard let left = points.map(\.x).min(), let right = points.map(\.x).max(),
              let bottom = points.map(\.y).min(), let top = points.map(\.y).max() else { return }
        moveCenter(to: CGPoint(x: left + (right - left) / 2, y: bottom + (top - bottom) / 2))
        let margin = 40.0
        let fitting = min(
            max(1, size.width - 2 * margin) / (right - left),
            max(1, size.height - 2 * margin) / (top - bottom)
        )
        if fitting.isFinite { scale = fitting.clamped(to: scaleLimits) }
    }

    /// Zooms around the middle of the view.
    mutating func zoom(by factor: Double) {
        scale = (scale * factor).clamped(to: scaleLimits)
    }

    /// Zooms so that whatever is under `anchor` stays there.
    mutating func zoom(by factor: Double, around anchor: CGPoint, in size: CGSize) {
        let before = mathPoint(at: anchor, in: size)
        zoom(by: factor)
        let after = mathPoint(at: anchor, in: size)
        moveCenter(to: CGPoint(x: center.x + before.x - after.x, y: center.y + before.y - after.y))
    }

    private mutating func moveCenter(to point: CGPoint) {
        center = CGPoint(
            x: point.x.clamped(to: Self.centerRange),
            y: point.y.clamped(to: Self.centerRange)
        )
    }
}

/// Grid line spacing in math units: 1, 2 or 5 times a power of ten.
nonisolated struct GridSpacing {
    static let minimumMajorSpacing = 80.0

    let major: Double
    /// How many minor cells fit in a major one.
    let subdivisions: Int
    private let decimals: Int

    init(scale: Double) {
        let smallest = Self.minimumMajorSpacing / scale
        let magnitude = pow(10, floor(log10(smallest)))
        let multiple = [1.0, 2, 5].first { $0 * magnitude >= smallest } ?? 10
        self.init(major: multiple * magnitude)
    }

    init(major: Double) {
        self.major = major
        // The nudge keeps exact powers of ten from rounding down a decade.
        let exponent = floor(log10(major) + 1e-9)
        let leadingDigit = (major / pow(10, exponent)).rounded()
        subdivisions = leadingDigit == 2 ? 4 : 5
        decimals = max(0, -Int(exponent))
    }

    func label(for value: Double) -> String {
        String(format: "%.\(decimals)f", value)
    }
}

nonisolated extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
