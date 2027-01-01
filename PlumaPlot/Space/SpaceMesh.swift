//
//  SpaceMesh.swift
//  PlumaPlot
//

import Foundation
import simd

/// A corner of a triangle, with the same layout in the shader.
nonisolated struct SpaceVertex: Sendable {
    /// In units of the cube.
    var position: SIMD3<Float>
    /// Has a length of one. Zero where the surface has no direction, such as at the tip of a cone.
    var normal: SIMD3<Float>
    /// The variables of a parametric surface, see `InputLines`.
    var inputs = SIMD2<Float>.zero
}

/// The lines on a surface for round values of one of its variables.
nonisolated struct InputLines: Equatable, Sendable {
    let start: Double
    let spacing: Double

    /// Up to 20 lines, at parts of a circle if it goes around once.
    init(range: ClosedRange<Double>) {
        let length = range.upperBound - range.lowerBound
        let halfTurns = length / .pi
        if halfTurns >= 0.99, abs(halfTurns - halfTurns.rounded()) < 1e-9 {
            start = 0
            spacing = .pi / 12 * max(1, (halfTurns / 2).rounded(.up))
        } else {
            spacing = length > 0 ? GridSpacing(scale: 4 * GridSpacing.minimumMajorSpacing / length).major / 4 : 1
            start = (range.lowerBound / spacing).rounded() * spacing
        }
    }

    /// Whole numbers are lines.
    func position(of value: Double) -> Double { (value - start) / spacing }
    func value(at position: Double) -> Double { start + position * spacing }
}

/// A place on a curve, in units of the cube.
nonisolated struct SpaceCurveSample: Equatable, Sendable {
    var input: Double
    var point: SpacePoint
}

/// What a row looks like in one cube of space. Only equal to itself, as comparing all of it would take long.
nonisolated final class SpaceMesh: Equatable, Sendable {
    let region: SpaceRegion
    let vertices: [SpaceVertex]
    /// Three for each triangle. Those of walls come last.
    let indices: [UInt32]
    /// How many of them are of walls between the two sides of a jump, which aren't part of the surface.
    let wallIndexCount: Int
    let lines: [[SpaceCurveSample]]
    /// Single points, such as the solution of `x^2 + y^2 + z^2 = 0`. In units of the cube.
    let dots: [SpacePoint]
    /// Whether the triangles are around a part of space.
    let isSolid: Bool
    /// Of the variables of a parametric, cylindrical or spherical surface.
    let inputLines: [InputLines]

    init(
        region: SpaceRegion, vertices: [SpaceVertex] = [], indices: [UInt32] = [],
        wallIndexCount: Int = 0, lines: [[SpaceCurveSample]] = [], dots: [SpacePoint] = [], isSolid: Bool = false,
        inputLines: [InputLines] = []
    ) {
        self.region = region
        self.vertices = vertices
        self.indices = indices
        self.wallIndexCount = wallIndexCount
        self.lines = lines
        self.dots = dots
        self.isSolid = isSolid
        self.inputLines = inputLines
    }

    static func == (one: SpaceMesh, other: SpaceMesh) -> Bool { one === other }

    var isEmpty: Bool { indices.isEmpty && lines.isEmpty && dots.isEmpty }

    /// Where a corner is, in math units.
    func place(ofVertex index: Int) -> SpacePoint { region.point(SpacePoint(vertices[index].position)) }

    /// Where a ray first meets the triangles, for a ray in units of the cube of `region`.
    func hit(by ray: SpaceRay) -> SpaceHit? {
        let start = SIMD3<Float>(ray.start), direction = SIMD3<Float>(ray.direction)
        var closest: (distance: Float, index: Int, weights: SIMD2<Float>)?
        vertices.withUnsafeBufferPointer { vertices in
            indices.withUnsafeBufferPointer { indices in
                var index = 0
                while index < indices.count {
                    defer { index += 3 }
                    let corner = vertices[Int(indices[index])].position
                    let first = vertices[Int(indices[index + 1])].position - corner
                    let second = vertices[Int(indices[index + 2])].position - corner
                    let side = cross(direction, second)
                    let determinant = dot(first, side)
                    guard abs(determinant) > 1e-14 else { continue }
                    let offset = start - corner
                    let u = dot(offset, side) / determinant
                    // Rays shouldn't slip through between two triangles.
                    guard u >= -1e-4, u <= 1.0001 else { continue }
                    let other = cross(offset, first)
                    let v = dot(direction, other) / determinant
                    guard v >= -1e-4, u + v <= 1.0001 else { continue }
                    let distance = dot(second, other) / determinant
                    guard distance > 0, distance < closest?.distance ?? .infinity else { continue }
                    closest = (distance, index, SIMD2(u, v))
                }
            }
        }
        guard let closest else { return nil }
        let corners = (0..<3).map { vertices[Int(indices[closest.index + $0])] }
        let weights = [1 - closest.weights.x - closest.weights.y, closest.weights.x, closest.weights.y]
        let positions = zip(corners, weights).map { $0.inputs * $1 }.reduce(.zero, +)
        return SpaceHit(
            distance: Double(closest.distance), point: ray.point(at: Double(closest.distance)),
            inputs: zip(inputLines, [positions.x, positions.y]).map { $0.value(at: Double($1)) }
        )
    }
}

nonisolated struct SpaceHit: Sendable {
    let distance: Double
    /// In units of the cube.
    let point: SpacePoint
    /// The variables of a parametric, cylindrical or spherical surface.
    let inputs: [Double]
}

/// Collects triangles, sharing the corners that several of them have.
nonisolated struct MeshBuilder<Key: Hashable & Sendable>: Sendable {
    private(set) var vertices: [SpaceVertex] = []
    private(set) var indices: [UInt32] = []
    private var known: [Key: UInt32] = [:]

    /// Missing for a new corner.
    func index(for key: Key) -> UInt32? { known[key] }

    mutating func index(for key: Key, _ vertex: () -> SpaceVertex) -> UInt32 {
        if let index = known[key] { return index }
        let index = UInt32(vertices.count)
        vertices.append(vertex())
        known[key] = index
        return index
    }

    /// Cuts off what is outside of the cube.
    mutating func addTriangle(_ first: UInt32, _ second: UInt32, _ third: UInt32) {
        guard first != second, second != third, first != third else { return }
        let corners = [first, second, third].map { vertices[Int($0)] }
        // Nothing of it would show.
        guard corners[0].position != corners[1].position, corners[1].position != corners[2].position,
              corners[0].position != corners[2].position else { return }
        let low = simd_min(simd_min(corners[0].position, corners[1].position), corners[2].position)
        let high = simd_max(simd_max(corners[0].position, corners[1].position), corners[2].position)
        guard low.max() <= 1, high.min() >= -1 else { return }
        if low.min() >= -1, high.max() <= 1 {
            indices += [first, second, third]
            return
        }
        var polygon = corners
        for axis in 0..<3 {
            for side in [Float(1), -1] { polygon = Self.clip(polygon, axis: axis, side: side) }
        }
        guard polygon.count >= 3 else { return }
        let start = UInt32(vertices.count)
        vertices += polygon
        for index in 1..<UInt32(polygon.count - 1) { indices += [start, start + index, start + index + 1] }
    }

    /// Cut into triangles from its first corner.
    mutating func addPolygon(_ corners: [UInt32]) {
        guard corners.count > 2 else { return }
        for index in 2..<corners.count { addTriangle(corners[0], corners[index - 1], corners[index]) }
    }

    private static func clip(_ polygon: [SpaceVertex], axis: Int, side: Float) -> [SpaceVertex] {
        var result: [SpaceVertex] = []
        for (index, vertex) in polygon.enumerated() {
            let next = polygon[(index + 1) % polygon.count]
            let distance = Double(1 - side * vertex.position[axis])
            let nextDistance = Double(1 - side * next.position[axis])
            if distance >= 0 { result.append(vertex) }
            guard (distance >= 0) != (nextDistance >= 0) else { continue }
            let part = distance / (distance - nextDistance)
            // Next to a pole, a corner can be too far away for single precision.
            func between(_ a: Float, _ b: Float) -> Float { Float(Double(a) + part * (Double(b) - Double(a))) }
            var cut = vertex
            for axis in 0..<3 {
                cut.position[axis] = between(vertex.position[axis], next.position[axis])
                cut.normal[axis] = between(vertex.normal[axis], next.normal[axis])
            }
            for index in 0..<2 { cut.inputs[index] = between(vertex.inputs[index], next.inputs[index]) }
            cut.position[axis] = side
            result.append(cut)
        }
        return result
    }

    /// Puts the triangles of several builders together.
    static func join(_ builders: [Self]) -> (vertices: [SpaceVertex], indices: [UInt32]) {
        var vertices: [SpaceVertex] = [], indices: [UInt32] = []
        vertices.reserveCapacity(builders.reduce(0) { $0 + $1.vertices.count })
        indices.reserveCapacity(builders.reduce(0) { $0 + $1.indices.count })
        for builder in builders {
            let start = UInt32(vertices.count)
            vertices += builder.vertices
            for index in builder.indices { indices.append(start + index) }
        }
        return (vertices, indices)
    }
}
