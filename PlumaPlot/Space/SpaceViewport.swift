//
//  SpaceViewport.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation
import simd

/// The cube of space on screen. All axes share one scale, so spheres look round.
///
/// Pictures are calculated in units of the cube, which goes from −1 to 1 along each axis. Those stay
/// precise when zoomed in far, or far away from the origin.
nonisolated struct SpaceRegion: Equatable, Sendable {
    var center = SpacePoint.zero
    /// From the center to each side.
    var radius = 5.0

    func unit(_ point: SpacePoint) -> SpacePoint { (point - center) / radius }
    func point(_ unit: SpacePoint) -> SpacePoint { center + unit * radius }

    func range(along axis: SpaceAxis) -> ClosedRange<Double> {
        center[axis] - radius...center[axis] + radius
    }

    /// Allows for rounding errors on the very edge.
    func contains(_ point: SpacePoint) -> Bool { unit(point).isInCube(margin: 1e-9) }
}

nonisolated extension SpacePoint {
    /// Whether it is between −1 and 1 along each axis.
    func isInCube(margin: Double = 0) -> Bool { abs(self).max() <= 1 + margin }
}

nonisolated extension ClosedRange<Double> {
    /// The part in which a place is in the cube, as it moves evenly. It is at `start` at 0.
    func part(from start: SpacePoint, changingBy change: SpacePoint) -> Self? {
        (0..<3).reduce(self) { $0?.part(from: start[$1], changingBy: change[$1], within: -1...1) }
    }
}

nonisolated extension [SpacePoint] {
    /// Two corners of the box around them.
    var bounds: (low: SpacePoint, high: SpacePoint)? {
        guard let first else { return nil }
        return (reduce(first) { simd_min($0, $1) }, reduce(first) { simd_max($0, $1) })
    }
}

/// Where the cube is seen from.
nonisolated struct SpaceDirection: Equatable, Sendable {
    /// Around the z axis, from the x axis towards the y axis.
    var yaw: Double
    /// Up from the plane of x and y.
    var pitch: Double

    static let angled = Self(yaw: -.pi / 3, pitch: .pi / 7)
    /// Like the 2D graph.
    static let above = Self(yaw: -.pi / 2, pitch: .pi / 2)
    static let front = Self(yaw: -.pi / 2, pitch: 0)
    static let side = Self(yaw: 0, pitch: 0)

    static let choices: [(command: AppCommand, direction: Self)] = [
        (.viewAngled, .angled), (.viewFromAbove, .above), (.viewFromFront, .front), (.viewFromSide, .side),
    ]

    /// Never goes over the top, where left and right would change places.
    mutating func turn(right: Double, up: Double) {
        yaw = (yaw - right).remainder(dividingBy: 2 * .pi)
        pitch = (pitch + up).clamped(to: -.pi / 2 ... .pi / 2)
    }

    // MARK: Axes of the screen

    var towardsViewer: SpacePoint { SpacePoint(cos(pitch) * cos(yaw), cos(pitch) * sin(yaw), sin(pitch)) }
    var right: SpacePoint { SpacePoint(-sin(yaw), cos(yaw), 0) }
    var up: SpacePoint { SpacePoint(-sin(pitch) * cos(yaw), -sin(pitch) * sin(yaw), cos(pitch)) }
}

/// What the 3D graph shows, and from where.
nonisolated struct SpaceViewport: Equatable, Sendable {
    /// Like the limits of the 2D graph.
    static let radiusRange = 1e-5...1e6
    private static let centerRange = -1e8...1e8
    /// Radians for each point the mouse moves, which about follows the front of the cube.
    private static let turnSpeed = 0.008

    private(set) var region = SpaceRegion()
    var direction = SpaceDirection.angled
    /// Whether everything has the same size, no matter how far away it is, so that parallel lines stay parallel.
    var isOrthographic = false
    /// Whether a function that jumps has walls between its steps, rather than gaps.
    var hasWalls = false

    init() {}

    init(
        center: SpacePoint, radius: Double, direction: SpaceDirection, isOrthographic: Bool,
        hasWalls: Bool = false
    ) {
        region.radius = radius.clamped(to: Self.radiusRange)
        self.isOrthographic = isOrthographic
        self.hasWalls = hasWalls
        self.direction = direction
        // Keeps it in the range of directions.
        self.direction.turn(right: 0, up: 0)
        self.center(on: center)
    }

    mutating func turn(by translation: CGSize) {
        direction.turn(
            right: translation.width * Self.turnSpeed, up: translation.height * Self.turnSpeed
        )
    }

    mutating func zoom(by factor: Double) {
        guard factor > 0, factor.isFinite else { return }
        region.radius = (region.radius / factor).clamped(to: Self.radiusRange)
    }

    mutating func center(on point: SpacePoint) {
        region.center = SpacePoint { point[$0].clamped(to: Self.centerRange) }
    }

    /// Follows the mouse in the plane of the screen.
    mutating func move(by translation: CGSize, in size: CGSize) {
        let scale = SpaceProjection(viewport: self, size: size).scale
        guard scale > 0 else { return }
        center(on: region.center - region.radius / scale * (
            translation.width * direction.right - translation.height * direction.up
        ))
    }

    /// Moves and zooms so that all points are in view. A single one only needs moving.
    mutating func show(_ points: [SpacePoint]) {
        guard let (low, high) = points.bounds else { return }
        center(on: low + (high - low) / 2)
        let radius = (high - low).max() / 2
        // With some space around them.
        if radius > 0, radius.isFinite {
            region.radius = (radius * 1.2).clamped(to: Self.radiusRange)
        }
    }
}

/// From space to the screen, with mild perspective or none.
nonisolated struct SpaceProjection: Equatable, Sendable {
    let region: SpaceRegion
    let direction: SpaceDirection
    let isOrthographic: Bool
    /// The middle of the cube on screen.
    let middle: CGPoint
    /// How long half a side of the cube is on screen, in the middle.
    let scale: Double

    /// How far the viewer is from the middle, in units of the cube. Without perspective, only rays start there.
    static let viewerDistance = 9.0
    /// How far a corner can be from the middle on screen, in half sides of the cube.
    static let reach = viewerDistance * 3.0.squareRoot() / (viewerDistance * viewerDistance - 3).squareRoot()
    /// For the numbers next to the cube, in points.
    static let margin = 26.0

    /// - Parameter size: Of the part the cube is in the middle of. Points on screen are measured from its
    ///   top left corner.
    /// - Parameter margin: For the numbers next to the cube.
    /// - Parameter placement: Puts the cube elsewhere than in the middle. Shows the plane of the screen in units
    ///   of the cube, with the middle of the cube at its origin.
    init(viewport: SpaceViewport, size: CGSize, margin: Double = Self.margin, placement: GraphViewport? = nil) {
        region = viewport.region
        direction = viewport.direction
        isOrthographic = viewport.isOrthographic
        if let placement {
            middle = placement.screenPoint(x: 0, y: 0, in: size)
            scale = placement.scale
            return
        }
        middle = CGPoint(x: size.width / 2, y: size.height / 2)
        // Fits in every direction, so it doesn't change size while turning. The same without perspective, where
        // it takes up a little less.
        scale = max(1, min(size.width, size.height) / 2 - margin) / Self.reach
    }

    /// Screen points per math unit.
    var mathScale: Double { scale / region.radius }

    private var viewer: SpacePoint { Self.viewerDistance * direction.towardsViewer }

    /// For the shader: where the viewer is, or only the direction to it if the last number is zero.
    var viewerPlace: SIMD4<Double> {
        isOrthographic ? SIMD4(direction.towardsViewer, 0) : SIMD4(viewer, 1)
    }

    /// A place in units of the cube on screen, and how close it is to the viewer.
    func project(unit: SpacePoint) -> (point: CGPoint, closeness: Double) {
        let closeness = dot(unit, direction.towardsViewer)
        // How much larger something is than in the middle.
        let enlargement = isOrthographic ? 1 : Self.viewerDistance / (Self.viewerDistance - closeness)
        let zoom = scale * enlargement
        return (
            CGPoint(
                x: middle.x + zoom * dot(unit, direction.right),
                y: middle.y - zoom * dot(unit, direction.up)
            ),
            closeness
        )
    }

    func screenPoint(_ point: SpacePoint) -> CGPoint { project(unit: region.unit(point)).point }

    /// What is behind a point on screen, in units of the cube.
    func ray(at point: CGPoint) -> SpaceRay {
        let onScreen = (point.x - middle.x) / scale * direction.right
            - (point.y - middle.y) / scale * direction.up
        return ray(through: onScreen)
    }

    /// From the viewer through a place in units of the cube.
    func ray(through unit: SpacePoint) -> SpaceRay {
        guard isOrthographic else { return SpaceRay(start: viewer, direction: normalize(unit - viewer)) }
        let front = direction.towardsViewer
        return SpaceRay(start: unit + (Self.viewerDistance - dot(unit, front)) * front, direction: -front)
    }

    /// For the shader: from units of the cube to the clip space of a picture with this size.
    func matrix(for size: CGSize) -> simd_float4x4 {
        let distance = Self.viewerDistance
        // The enlargement is one over the last coordinate.
        let (right, up, front) = (direction.right, direction.up, direction.towardsViewer)
        let last = isOrthographic ? SIMD4(0, 0, 0, 1) : SIMD4(-front / distance, 1)
        let x = 2 * scale / size.width * SIMD4(right, 0) + (2 * middle.x / size.width - 1) * last
        let y = 2 * scale / size.height * SIMD4(up, 0) + (1 - 2 * middle.y / size.height) * last
        // From zero at the closest corner to one at the farthest.
        let reach = 1.8, near = (distance - reach) / distance, far = (distance + reach) / distance
        let depth = isOrthographic
            ? SIMD4(-front / (2 * reach), 0.5)
            : far / (far - near) * last + SIMD4(0, 0, 0, -far * near / (far - near))
        return simd_float4x4(rows: [x, y, depth, last].map { SIMD4<Float>($0) })
    }
}

nonisolated struct SpaceRay: Equatable, Sendable {
    let start: SpacePoint
    /// Has a length of one.
    let direction: SpacePoint

    func point(at distance: Double) -> SpacePoint { start + distance * direction }
}
