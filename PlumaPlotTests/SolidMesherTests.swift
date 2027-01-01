import Foundation
import simd
import Testing
@testable import PlumaPlot

/// The triangles of equations and inequalities.
/// Slow, so it stays off the main thread, which the tests with windows need.
@Suite(.serialized) nonisolated struct SolidMesherTests {
    @Test func spheresAreRound() throws {
        let sphere = try mesh("x^2 + y^2 + z^2 = 9")
        #expect(abs(sphere.area - 4 * .pi * 0.36) < 0.003)
        #expect(!sphere.isSolid)
        for vertex in sphere.vertices {
            #expect(abs(length(vertex.position) - 0.6) < 1e-5)
            #expect(abs(abs(dot(vertex.normal, normalize(vertex.position))) - 1) < 1e-3)
        }
    }

    @Test(arguments: [
        ("x^2 = 4", 8.0), ("z = x + z", 4), ("x^2 + y^2 = 4", 5.0265), ("(x - y)^2 = 0", 5.6569),
        ("θ = pi/2", 2), ("x^2 + y^2 + z^2 = -1", 0), ("x^2 = 100", 0),
    ])
    func surfacesHaveTheirArea(text: String, expected: Double) throws {
        let area = try mesh(text).area
        #expect(abs(area - expected) < 0.04)
    }

    /// Not where the sides only jump past each other.
    @Test func polesAndJumpsAreNoSolutions() throws {
        #expect(try mesh("floor(x) = 1.5").isEmpty)
        let hyperbola = try mesh("1/x = y")
        #expect(hyperbola.vertices.allSatisfy { abs($0.position.x * $0.position.y - 0.04) < 1e-4 })
        #expect(hyperbola.dots.isEmpty)
    }

    /// The edge of a dome isn't a staircase.
    @Test func surfacesEndWhereTheyAreUndefined() throws {
        let mesh = try mesh("z + 0z = 0 sqrt(4 - x^2 - y^2)")
        #expect(abs(mesh.area - .pi * 0.16) < 0.01)
    }

    @Test func singlePointsAreFound() throws {
        let point = try mesh("(x - 1)^2 + (y + 2)^2 + z^2 = 0")
        #expect(point.dots.count == 1)
        #expect(distance(point.dots.first ?? .zero, SpacePoint(0.2, -0.4, 0)) < 1e-4)
        #expect(point.indices.isEmpty)
        // So many that they look like a line.
        let line = try mesh("x^2 + y^2 = 0")
        #expect(line.dots.count > 100)
        #expect(line.dots.allSatisfy { $0.radius < 1e-4 })
        #expect(try mesh("x^2 + y^2 + z^2 = 9").dots.isEmpty)
        #expect(try mesh("x y z = 0").dots.isEmpty)
    }

    @Test(arguments: [
        ("x^2 + y^2 + z^2 < 9", 4.5239), ("x < 0", 16), ("floor(x) = 2", 9.6),
        ("floor(x) >= 2", 12.8), ("0 x = 0", 24), ("x^2 < -1", 0), ("x^2 > -1", 24), ("z < 0 x/x", 16),
    ])
    func solidsAreClosed(text: String, expected: Double) throws {
        let mesh = try mesh(text)
        let area = mesh.area
        #expect(abs(area - expected) < 0.02)
        #expect(mesh.isSolid || mesh.isEmpty)
    }

    @Test func farAwayAndCloseUp() throws {
        let region = SpaceRegion(center: SpacePoint(3, 0, 0), radius: 1e-3)
        // Almost flat from there.
        #expect(abs(try mesh("x^2 + y^2 + z^2 = 9", in: region).area - 4) < 0.01)
    }

    @MainActor @Test func updaterEndsWithTheLastView() async throws {
        let updater = SpaceMeshUpdater()
        let id = UUID(), other = UUID()
        let statement = try spaceStatement("x^2 + y^2 + z^2 = 9")
        for radius in [5.0, 6, 7] {
            let request = SpaceMeshRequest(statement: statement, region: SpaceRegion(radius: radius))
            updater.update(to: [id: request, other: request])
        }
        #expect(updater.isUpdating)
        while updater.isUpdating { try await Task.sleep(for: .milliseconds(5)) }
        #expect(updater.found[id]?.result.region.radius == 7)
        updater.update(to: [:])
        #expect(updater.found.isEmpty)
    }
}
