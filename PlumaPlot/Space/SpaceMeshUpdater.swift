//
//  SpaceMeshUpdater.swift
//  PlumaPlot
//

/// What a mesh is calculated for.
nonisolated struct SpaceMeshRequest: Equatable, Sendable {
    let statement: SpaceStatement
    let region: SpaceRegion
    /// Whether the two sides of a jump are joined.
    var hasWalls = false

    func mesh() -> SpaceMesh {
        switch statement {
        case .function(let function): SurfaceMesher(function, region: region, hasWalls: hasWalls).mesh()
        case .cylindrical(let function): SurfaceMesher(function, region: region).mesh()
        case .spherical(let function): SurfaceMesher(function, region: region).mesh()
        case .surface(let surface): SurfaceMesher(surface, region: region).mesh()
        case .curve(let curve):
            SpaceMesh(region: region, lines: SpaceCurveSampler(curve: curve, region: region).lines())
        case .equation(let equation): SolidMesher(equation, region: region).mesh()
        case .inequality(let inequality): SolidMesher(inequality, region: region).mesh()
        // They are drawn as they are.
        case .points: SpaceMesh(region: region)
        }
    }

    @concurrent func meshInBackground() async -> SpaceMesh { mesh() }
}

extension PlottedFunction {
    /// Missing if it isn't something in space.
    func meshRequest(in region: SpaceRegion, hasWalls: Bool = false) -> SpaceMeshRequest? {
        spaceStatement.map { SpaceMeshRequest(statement: $0, region: region, hasWalls: hasWalls) }
    }
}

/// Calculates meshes in the background, like `ContourUpdater` for the 2D graph.
final class SpaceMeshUpdater: BackgroundUpdater<SpaceMeshRequest, SpaceMesh> {
    init() { super.init { await $0.meshInBackground() } }
}
