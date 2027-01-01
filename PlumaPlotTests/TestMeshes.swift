import simd
import Testing
@testable import PlumaPlot

nonisolated func spaceStatement(_ text: String) throws -> SpaceStatement {
    try content(of: MathStatement(parsing: text, for: .three))
}

nonisolated func mesh(
    _ text: String, in region: SpaceRegion = SpaceRegion(), hasWalls: Bool = false
) throws -> SpaceMesh {
    SpaceMeshRequest(statement: try spaceStatement(text), region: region, hasWalls: hasWalls).mesh()
}

/// Those of rows that have one, as the 3D graph keeps them.
func meshes(
    of functions: [PlottedFunction], in region: SpaceRegion = SpaceRegion(), hasWalls: Bool = false
) -> [PlottedFunction.ID: SpaceMesh] {
    functions.reduce(into: [:]) { meshes, function in
        meshes[function.id] = function.meshRequest(in: region, hasWalls: hasWalls)?.mesh()
    }
}

nonisolated extension SpaceMesh {
    /// The three corners of each, in units of the cube.
    var triangles: some Sequence<[SpacePoint]> {
        stride(from: 0, to: indices.count, by: 3).lazy.map { index in
            (0..<3).map { SpacePoint(self.vertices[Int(self.indices[index + $0])].position) }
        }
    }

    /// In units of the cube.
    var area: Double {
        triangles.reduce(0) { $0 + length(cross($1[1] - $1[0], $1[2] - $1[0])) / 2 }
    }
}

nonisolated extension SpaceViewport {
    init(direction: SpaceDirection, isOrthographic: Bool = false) {
        self.init()
        self.direction = direction
        self.isOrthographic = isOrthographic
    }
}
