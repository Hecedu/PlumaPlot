//
//  SpaceGrid.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation
import simd

/// Lines at round numbers on the three sides of the cube behind everything else, the axes, and where
/// their numbers and names go.
nonisolated struct SpaceGrid {
    /// In units of the cube.
    struct Line: Equatable {
        let start: SpacePoint
        let end: SpacePoint
    }

    /// A number or a name next to an edge of the cube.
    struct Label: Equatable {
        let axis: SpaceAxis
        let text: String
        /// On the edge.
        let point: CGPoint
        /// Away from the cube, with a length of one.
        let direction: CGVector
        let isName: Bool
    }

    let projection: SpaceProjection
    let spacing: GridSpacing

    init(projection: SpaceProjection) {
        self.projection = projection
        // Closer to each other than on the 2D graph, as the cube only takes up a part of the view.
        spacing = GridSpacing(scale: 1.35 * projection.mathScale)
    }

    /// How many parts of the surfaces and the grid are between two numbers.
    private var subdivisions: Int { spacing.leadingDigit == 5 ? 5 : 2 }

    /// Between the lines on surfaces, which are closer to each other than the numbers.
    var surfaceSpacing: Double { spacing.major / Double(subdivisions) }

    /// The side of the cube that is behind the others, for each axis: −1 or 1.
    var farSides: SpacePoint {
        // The lower one if both are seen from the edge.
        SpacePoint { projection.direction.towardsViewer[$0] > -1e-6 ? -1 : 1 }
    }

    /// The places of the lines along an axis, in units of the cube.
    private func places(along axis: SpaceAxis, step: Double) -> [(index: Int, unit: Double)] {
        let range = projection.region.range(along: axis)
        let first = Int((range.lowerBound / step - 1e-9).rounded(.up))
        let last = Int((range.upperBound / step + 1e-9).rounded(.down))
        guard first <= last else { return [] }
        return (first...last).map { index in
            let unit = (Double(index) * step - projection.region.center[axis]) / projection.region.radius
            return (index, unit.clamped(to: -1...1))
        }
    }

    /// On the three sides, in both directions, at places along each axis in units of the cube.
    private func lines(at places: (SpaceAxis) -> [Double]) -> [Line] {
        let far = farSides
        return SpaceAxis.allCases.flatMap { side in
            [(side.others.first, side.others.second), (side.others.second, side.others.first)].flatMap {
                (axis, across) in
                places(axis).map { place in
                    let start = far.replacing(axis, with: place).replacing(across, with: -1)
                    return Line(start: start, end: start.replacing(across, with: 1))
                }
            }
        }
    }

    var majorLines: [Line] {
        // With the outlines of the three sides.
        lines { places(along: $0, step: spacing.major).map(\.unit) } + lines { _ in [-1, 1] }
    }

    var minorLines: [Line] {
        lines { axis in
            places(along: axis, step: surfaceSpacing)
                .filter { !$0.index.isMultiple(of: subdivisions) }.map(\.unit)
        }
    }

    /// Through the origin, as far as they are in the cube.
    var axes: [Line] {
        let origin = projection.region.unit(.zero)
        return SpaceAxis.allCases.compactMap { axis in
            guard abs(origin[axis.others.first]) <= 1, abs(origin[axis.others.second]) <= 1 else { return nil }
            return Line(start: origin.replacing(axis, with: -1), end: origin.replacing(axis, with: 1))
        }
    }

    // MARK: Labels

    /// Along the edges where the grid ends, so nothing is behind them.
    var labels: [Label] {
        let middle = projection.project(unit: .zero).point
        return SpaceAxis.allCases.flatMap { axis -> [Label] in
            guard let edge = edge(along: axis) else { return [] }
            func point(_ unit: Double) -> CGPoint {
                projection.project(unit: edge.replacing(axis, with: unit)).point
            }
            let start = point(-1), end = point(1)
            let length = start.distance(to: end)
            // Seen from its end, there is no room for numbers.
            guard length > max(40, 0.4 * projection.scale) else { return [] }
            var direction = CGVector(dx: (end.y - start.y) / length, dy: (start.x - end.x) / length)
            let center = start.moved(towards: end, by: 0.5)
            if (center.x - middle.x) * direction.dx + (center.y - middle.y) * direction.dy < 0 {
                direction = -1 * direction
            }
            // Fewer if the axis points towards the viewer.
            let numbers = places(along: axis, step: spacing.major)
            let distance = length / 2 * spacing.major / projection.region.radius
            let labelInterval = distance > 0 ? max(1, Int((28 / distance).rounded(.up))) : 1
            return [Label(axis: axis, text: axis.name, point: center, direction: direction, isName: true)]
                + numbers.filter { $0.index.isMultiple(of: labelInterval) }.map { place in
                    Label(
                        axis: axis, text: spacing.label(for: Double(place.index) * spacing.major),
                        point: point(place.unit), direction: direction, isName: false
                    )
                }
        }
    }

    /// One of the two edges along an axis between a side with a grid and one without.
    private func edge(along axis: SpaceAxis) -> SpacePoint? {
        let far = farSides
        let candidates = [axis.others.first, axis.others.second].map { near in
            far.replacing(near, with: -far[near]).replacing(axis, with: 0)
        }
        let points = candidates.map { projection.project(unit: $0).point }
        // Below the cube, or left of it for z.
        if axis == .z { return points[0].x <= points[1].x ? candidates[0] : candidates[1] }
        // The one on the floor, or on the ceiling when seen from below. Seen from straight above, the floor
        // is behind everything else, so it is the one at the top of a wall.
        let floor = axis.others.first == .z ? 1 : 0
        let closest = candidates[floor].replacing(.z, with: -far.z)
        let middle = projection.project(unit: .zero).point, front = projection.project(unit: closest).point
        // Without perspective, the wall is exactly in front of the floor.
        if projection.isOrthographic, abs(projection.direction.towardsViewer.z) > 1 - 1e-9 {
            return candidates[1 - floor]
        }
        // They are as far from it when seen from the front.
        let isCloser = points[floor].distance(to: middle) < front.distance(to: middle) - 1
        return candidates[isCloser ? 1 - floor : floor]
    }
}
