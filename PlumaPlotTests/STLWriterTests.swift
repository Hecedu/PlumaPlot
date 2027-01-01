import Foundation
import Testing
import simd
@testable import PlumaPlot

/// Slow, so it stays off the main thread, which the tests with windows need.
nonisolated struct STLWriterTests {
    private struct Edge: Hashable {
        let start: Int32, end: Int32
    }

    /// How often each edge is passed in each direction.
    private func edges(of mesh: STLWriter.TriangleMesh) -> [Edge: Int] {
        mesh.triangles.reduce(into: [:]) { edges, triangle in
            for side in 0..<3 {
                edges[Edge(start: triangle[side], end: triangle[(side + 1) % 3]), default: 0] += 1
            }
        }
    }

    /// Of the cube from -1 to 1, which has 8. Negative if it is inside out.
    private func volume(of mesh: STLWriter.TriangleMesh) -> Double {
        mesh.triangles.reduce(0) { sum, triangle in
            let corners = (0..<3).map { SIMD3<Double>(mesh.points[Int(triangle[$0])]) }
            return sum + dot(corners[0], cross(corners[1], corners[2])) / 6
        }
    }

    /// The share of the cube that each solid should have.
    private static let solids: [(text: String, expected: Double)] = {
        let ball: Double = 4 * Double.pi / 3 * 27 / 125
        let cylinder: Double = Double.pi * 0.16 * 2
        return [
            ("x^2 + y^2 + z^2 < 9", ball), ("x^2 + y^2 + z^2 > 9", 8 - ball),
            // Cut off by the cube.
            ("z < 0", 4), ("z > 1", 3.2), ("x^2 + y^2 < 4", cylinder),
            ("z < sin(x) + cos(y)", 4 + 20 * sin(5) / 125),
        ]
    }()

    /// Slicers need to know what is inside: every edge has a triangle on both sides, which go along it in
    /// opposite directions. The cube goes from -5 to 5.
    @Test(arguments: solids)
    func solidsAreClosed(text: String, expected: Double) throws {
        let mesh = STLWriter.orientedMesh(of: try mesh(text)), edges = edges(of: mesh)
        #expect(!mesh.triangles.isEmpty)
        let open = edges.filter { edges[Edge(start: $0.key.end, end: $0.key.start)] != $0.value }
        #expect(open.isEmpty, "\(open.count) of \(edges.count)")
        #expect(abs(volume(of: mesh) - expected) < 0.03 * expected, "\(volume(of: mesh))")
    }

    /// Neighbors never go along an edge in the same direction.
    @Test(arguments: ["z = sin(x) y", "x^2 + y^2 - z^2 = 1", "z = sqrt(9 - x^2 - y^2)"])
    func surfacesFaceOneWay(text: String) throws {
        let mesh = STLWriter.orientedMesh(of: try mesh(text))
        #expect(!mesh.triangles.isEmpty)
        let edges = edges(of: mesh)
        #expect(edges.values.count { $0 > 1 } == 0)
    }

    @Test func fileIsComplete() async throws {
        let data = try await STLWriter.data(for: [
            SpaceMeshRequest(statement: spaceStatement("z < 0"), region: SpaceRegion()),
        ])
        func number<T>(at offset: Int, as type: T.Type) -> T {
            data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: type) }
        }
        let count = Int(number(at: 80, as: UInt32.self))
        #expect(count > 0 && data.count == 84 + 50 * count)
        #expect(!data.starts(with: Array("solid".utf8)))
        var low = SIMD3<Float>(repeating: .infinity), high = -low
        for triangle in 0..<count {
            let start = 84 + 50 * triangle
            for corner in 1...3 {
                let point = SIMD3<Float> { number(at: start + 12 * corner + 4 * $0, as: Float.self) }
                low = min(low, point)
                high = max(high, point)
            }
        }
        // The lower half of the cube, 100 mm wide.
        #expect(low == .zero && high == SIMD3(100, 100, 50))
    }
}

private nonisolated extension SIMD3<Float> {
    init(_ value: (Int) -> Float) { self.init(value(0), value(1), value(2)) }
}
