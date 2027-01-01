//
//  STLWriter.swift
//  PlumaPlot
//

import Foundation
import simd

/// Triangles for 3D printers, with z up. The file has no units, but is read as millimeters.
nonisolated enum STLWriter {
    /// The width of the cube.
    static let width: Float = 100

    typealias Triangle = SIMD3<Int32>

    struct TriangleMesh {
        /// Each only once.
        let points: [SIMD3<Float>]
        /// Counterclockwise as seen from outside.
        var triangles: [Triangle]
    }

    @concurrent static func data(for requests: [SpaceMeshRequest]) async throws -> Data {
        var meshes: [TriangleMesh] = []
        for request in requests {
            try Task.checkCancellation()
            meshes.append(orientedMesh(of: request.mesh()))
        }
        guard meshes.contains(where: { !$0.triangles.isEmpty }) else { throw ExportError.noModel }
        try Task.checkCancellation()
        return data(for: meshes)
    }

    /// The binary format: a header, the number of triangles, and 50 bytes for each.
    static func data(for meshes: [TriangleMesh]) -> Data {
        let count = meshes.reduce(0) { $0 + $1.triangles.count }
        var data = Data(capacity: 84 + 50 * count)
        // It must not start with “solid”, as the text format does.
        let header = Array("PlumaPlot, millimeters, z up".utf8)
        data.append(contentsOf: header + Array(repeating: 0, count: 80 - header.count))
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        func append(_ vector: SIMD3<Float>) {
            for axis in 0..<3 { append(vector[axis].bitPattern) }
        }
        append(UInt32(count))
        for mesh in meshes {
            for triangle in mesh.triangles {
                let corners = (0..<3).map { (mesh.points[Int(triangle[$0])] + 1) / 2 * width }
                let normal = cross(corners[1] - corners[0], corners[2] - corners[0]), size = length(normal)
                append(size > 0 ? normal / size : .zero)
                corners.forEach(append)
                append(UInt16(0))
            }
        }
        return data
    }

    // MARK: Directions

    /// The triangles of a mesh go around either way, as both of their sides are drawn. Here, neighbors go the
    /// same way around, and each connected part faces to the outside.
    static func orientedMesh(of mesh: SpaceMesh) -> TriangleMesh {
        var builder = MeshBuilder<SIMD3<Float>>(), normals: [SIMD3<Float>] = [], triangles: [Triangle] = []
        let pointIndices = mesh.vertices.map { vertex in
            Int32(builder.index(for: vertex.position) { vertex })
        }
        for start in stride(from: 0, to: mesh.indices.count, by: 3) {
            let corners = (0..<3).map { Int(mesh.indices[start + $0]) }
            let triangle = Triangle(corners.map { pointIndices[$0] })
            // Its corners are at the same place, so there is nothing between them.
            guard triangle.x != triangle.y, triangle.y != triangle.z, triangle.z != triangle.x else { continue }
            triangles.append(triangle)
            normals.append(corners.reduce(.zero) { $0 + mesh.vertices[$1].normal })
        }
        var result = TriangleMesh(points: builder.vertices.map(\.position), triangles: triangles)
        orient(&result, normals: normals, isSolid: mesh.isSolid)
        return result
    }

    private struct Edge: Hashable {
        let low: Int32, high: Int32

        init(_ one: Int32, _ other: Int32) {
            low = min(one, other)
            high = max(one, other)
        }
    }

    private static func orient(_ mesh: inout TriangleMesh, normals: [SIMD3<Float>], isSolid: Bool) {
        var neighbors: [Edge: [Int32]] = [:]
        neighbors.reserveCapacity(mesh.triangles.count * 3 / 2)
        for (index, triangle) in mesh.triangles.enumerated() {
            for side in 0..<3 {
                neighbors[Edge(triangle[side], triangle[(side + 1) % 3]), default: []].append(Int32(index))
            }
        }

        var isOriented = Array(repeating: false, count: mesh.triangles.count)
        for first in mesh.triangles.indices where !isOriented[first] {
            isOriented[first] = true
            var part = [first], next = 0
            while next < part.count {
                let triangle = mesh.triangles[part[next]]
                next += 1
                for side in 0..<3 {
                    let start = triangle[side], end = triangle[(side + 1) % 3]
                    // Where more than two meet, there is no telling which ones belong together.
                    guard let sharing = neighbors[Edge(start, end)], sharing.count == 2 else { continue }
                    for other in sharing.map(Int.init) where !isOriented[other] {
                        isOriented[other] = true
                        // Neighbors go along the edge in opposite directions.
                        if (0..<3).contains(where: {
                            mesh.triangles[other][$0] == start && mesh.triangles[other][($0 + 1) % 3] == end
                        }) { mesh.triangles[other].flip() }
                        part.append(other)
                    }
                }
            }
            if !facesOutside(part, of: mesh, normals: normals, isSolid: isSolid) {
                for index in part { mesh.triangles[index].flip() }
            }
        }
    }

    /// Whether most of a part does, by area.
    private static func facesOutside(
        _ part: [Int], of mesh: TriangleMesh, normals: [SIMD3<Float>], isSolid: Bool
    ) -> Bool {
        var agreement = 0.0, volume = 0.0
        for index in part {
            let triangle = mesh.triangles[index]
            let corners = (0..<3).map { SIMD3<Double>(mesh.points[Int(triangle[$0])]) }
            let direction = cross(corners[1] - corners[0], corners[2] - corners[0])
            volume += dot(corners[0], cross(corners[1], corners[2]))
            // The sides of the cube, which close a solid.
            let side = isSolid ? (0..<3).first { axis in
                abs(corners[0][axis]) == 1 && corners.allSatisfy { $0[axis] == corners[0][axis] }
            } : nil
            if let side {
                agreement += direction[side] * corners[0][side]
            } else if normals[index] != .zero {
                // The function grows to the outside.
                agreement += dot(direction, SIMD3<Double>(normalize(normals[index])))
            }
        }
        return agreement == 0 ? volume >= 0 : agreement > 0
    }
}

private nonisolated extension SIMD3<Int32> {
    mutating func flip() { (y, z) = (z, y) }
}
