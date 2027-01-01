import Foundation
import simd
import Testing
@testable import PlumaPlot

/// The triangles of functions, cylindrical, spherical and parametric surfaces, and the lines of curves.
/// Slow, so it stays off the main thread, which the tests with windows need.
@Suite(.serialized) nonisolated struct SurfaceMesherTests {
    /// The largest distance of the middles of all triangles from the surface.
    private func error(of mesh: SpaceMesh, _ distance: (SpacePoint) -> Double) -> Double {
        mesh.triangles.reduce(0) { largest, corners in
            max(largest, abs(distance(mesh.region.point((corners[0] + corners[1] + corners[2]) / 3))))
        }
    }

    // MARK: Shapes

    @Test func planesHaveTheirArea() throws {
        #expect(abs(try mesh("z = 1").area - 4) < 1e-4)
        #expect(abs(try mesh("y = x").area - 4 * 2.0.squareRoot()) < 1e-4)
        #expect(try mesh("z = 6").isEmpty)
        // Cut off by the cube.
        #expect(abs(try mesh("z = 2x").area - 2 * 5.0.squareRoot()) < 1e-4)
    }

    @Test func curvedSurfacesArePrecise() throws {
        let bowl = try mesh("x^2 + y^2")
        #expect(error(of: bowl) { ($0.z - $0.x * $0.x - $0.y * $0.y) / (1 + 2 * $0.radius) } < 0.02)
        let sphere = try mesh("(3cos(u)sin(v), 3sin(u)sin(v), 3cos(v)) for 0 <= v <= pi")
        #expect(error(of: sphere) { length($0) - 3 } < 0.02)
        #expect(abs(sphere.area - 4 * .pi * 0.36) < 0.01)
        #expect(abs(try mesh("r = 2").area - 2 * .pi * 0.4 * 2) < 0.01)
        #expect(error(of: try mesh("r = 2 + cos(3θ)")) { $0.radius - 2 - cos(3 * $0.angle) } < 0.03)
    }

    @Test func sphericalSurfacesArePrecise() throws {
        let sphere = try mesh("ρ = 3")
        #expect(abs(sphere.area - 4 * .pi * 0.36) < 0.01)
        #expect(error(of: sphere) { length($0) - 3 } < 0.02)
        for vertex in sphere.vertices where vertex.normal != .zero {
            #expect(abs(abs(dot(vertex.normal, normalize(vertex.position))) - 1) < 1e-3)
        }
        #expect(error(of: try mesh("ρ = 3 + cos(3θ)cos(φ)")) {
            length($0) - 3 - cos(3 * $0.angle) * cos($0.elevation)
        } < 0.03)
        // Half of it, and a quarter of that.
        #expect(abs(try mesh("ρ = 3 for φ > 0").area - 2 * .pi * 0.36) < 0.01)
        #expect(abs(try mesh("ρ = 3 for φ > 0 and 0 < θ < pi/2").area - .pi * 0.18) < 0.01)
    }

    /// From its tip at the bottom to the cleft at the top.
    @Test func heartIsUpright() throws {
        let heart = try mesh("ρ = 2 - 2sin(φ) + sin(φ) sqrt(abs(cos(φ)))/(sin(φ) + 1.4)")
        let places = heart.vertices.indices.map(heart.place(ofVertex:))
        let lowest = try #require(places.min { $0.z < $1.z }), highest = try #require(places.max { $0.z < $1.z })
        #expect(distance(lowest, SpacePoint(0, 0, -4)) < 1e-4)
        #expect(highest.z > 0.6 && highest.z < 0.7 && highest.radius > 0.5)
        #expect(places.contains { length($0) < 1e-4 })
    }

    /// Neither walls at a jump nor gaps next to it.
    @Test func jumpsAreCut() throws {
        #expect(abs(try mesh("floor(x)").area - 4) < 1e-3)
        #expect(abs(try mesh("floor(x)/4 + floor(y)/2").area - 4) < 0.01)
        #expect(abs(try mesh("1 for x^2 + y^2 < 9, 2 otherwise").area - 4) < 1e-3)
        // The angle goes back to zero.
        let turns = try mesh("z = theta/2")
        #expect(error(of: turns) { ($0.z - $0.angle / 2) * min(1, $0.radius) } < 0.02)
    }

    @Test func polesHaveNoWalls() throws {
        for text in ["1/x", "1/(x y)", "tan(x)", "1/(x - y)^2"] {
            let mesh = try mesh(text)
            #expect(!mesh.isEmpty)
            // Not a single triangle that goes from the bottom to the top.
            for corners in mesh.triangles {
                let heights = corners.map(\.z)
                #expect(heights.max()! - heights.min()! < 1, "\(text)")
            }
        }
    }

    /// On a jump itself, `sign` is zero, which is neither side. Nothing may hang in between.
    @Test(arguments: [
        "(sign(-.65-x)+sign(-.35-x)+sign(-.05-x)+sign(.25-x)+sign(.55-x))/7",
        ".1 - sign(sign((x*12)^2-9)-1 + sign((y*12)^2-9)-1)/2",
        "sign(x*y) * sign(1-(x*9)^2+(y*9)^2)/9",
        "(1-sign(-x-.51+abs(y*2)))/3 * (sign(.5-x)+1)/3",
        "(sign(0.2-(x^2+y^2)) + sign(0.2-(x^2/3+y^2/3)))/9",
        "sign(x-1+abs(y*2))/3 + sign(x-.5+abs(y*2))/3",
    ])
    func stepsAreFlat(text: String) throws {
        for radius in [1.0, 5] {
            let mesh = try mesh(text, in: SpaceRegion(center: .zero, radius: radius))
            let tallest = mesh.triangles.map { $0.map(\.z).max()! - $0.map(\.z).min()! }.max()!
            #expect(tallest < 1e-3, "\(tallest) at \(radius)")
            #expect(abs(mesh.area - 4) < 0.01, "\(mesh.area) at \(radius)")
        }
    }

    /// Rounding next to a pole can put a place on its other side.
    @Test func roundPolesHaveNoWalls() throws {
        let dome = try mesh(".7/log(x^2+y^2)+.6", in: SpaceRegion(center: .zero, radius: 1))
        for corners in dome.triangles {
            // It leaves the cube at the bottom long before the pole, and is above it beyond.
            #expect(corners.allSatisfy { $0.radius < 0.7 })
        }
        let pole = try mesh("1/(x^2 + y^2 - 9)")
        for corners in pole.triangles {
            let isInside = corners.map { $0.radius < 0.6 }
            #expect(Set(isInside).count == 1)
            #expect(corners.allSatisfy { $0.z < 0 } == isInside[0])
        }
    }

    /// Thinner than the triangles that the surface starts with.
    @Test(arguments: [0.0, 1]) func thinRidgesGoOn(middle: Double) throws {
        let mesh = try mesh(".75/exp((5(x - \(middle)))^2 (5y)^2)")
        for y in stride(from: 0.5, to: 5, by: 0.5) {
            let ray = SpaceRay(start: SpacePoint(-2, y / 5 + 0.003, 0.1), direction: SpacePoint(1, 0, 0))
            #expect(mesh.hit(by: ray) != nil, "\(y)")
        }
    }

    /// As high as the jump, and everywhere along it.
    @Test func wallsJoinTheSidesOfJumps() throws {
        // Nine steps, each a fifth of half a cube.
        #expect(abs(try mesh("floor(x)", hasWalls: true).area - (4 + 9 * 0.2 * 2)) < 0.01)
        let circles = 2 * Double.pi * (0.2.squareRoot() + 0.6.squareRoot()) / 2
        let hat = try mesh(
            "(sign(0.2-(x^2+y^2)) + sign(0.2-(x^2/3+y^2/3)))/3-1", in: SpaceRegion(radius: 2), hasWalls: true
        )
        #expect(abs(hat.area - (4 + circles * 2 / 3 / 2)) < 0.01, "\(hat.area)")
        // Their triangles can be told apart.
        #expect(hat.wallIndexCount > 0 && hat.wallIndexCount.isMultiple(of: 3))
        // Conditions leave out the place in between.
        #expect(abs(try mesh("1 for x < 0, 2 for x > 0", hasWalls: true).area - (4 + 0.4)) < 0.01)
    }

    @Test(arguments: [
        // Poles
        "1/x", "tan(x)", "1/(x y)", "1/(x^2 + y^2 - 9)", "ln(abs(x))",
        // Gaps and ends
        "1 for x < 0, 2 for x > 1", "sqrt(9 - x^2 - y^2)",
        // No jump, but steep.
        "atan(100x)",
        // The other side is out of view.
        "sign(x) * 20 + 21",
        // Only surfaces of x and y have steps.
        "r = 2 + floor(z)",
    ])
    func otherFunctionsHaveNoWalls(text: String) throws {
        let mesh = try mesh(text, hasWalls: true)
        #expect(!mesh.isEmpty && mesh.wallIndexCount == 0, "\(mesh.wallIndexCount)")
    }

    /// From far away, both sides of this pole are in view.
    @Test func polesInViewHaveNoWalls() throws {
        let mesh = try mesh("sign(x) ln(abs(x))", in: SpaceRegion(radius: 50), hasWalls: true)
        #expect(!mesh.isEmpty && mesh.wallIndexCount == 0)
    }

    @Test func surfacesEndWhereTheyAreUndefined() throws {
        // Half of a sphere, with a rim that is vertical.
        let dome = try mesh("sqrt(9 - x^2 - y^2)")
        #expect(abs(dome.area - 2 * .pi * 0.36) < 0.02)
        #expect(dome.vertices.contains { $0.position.z < 0.01 })
        #expect(abs(try mesh("0 for 0 < x < 1 and y > 0").area - 0.2) < 1e-4)
        #expect(abs(try mesh("0 for x^2 + y^2 < 4").area - .pi * 0.16) < 1e-3)
        // A gap in a single point is none.
        #expect(abs(try mesh("0 x/x").area - 4) < 1e-3)
    }

    /// Every edge that isn't at the side of the cube belongs to two triangles.
    @Test(arguments: ["sin(x)cos(y)", "3sin(x^2 + y^2)/(1 + x^2 + y^2)", "abs(x) + abs(y) - 3"])
    func surfacesHaveNoCracks(text: String) throws {
        let mesh = try mesh(text)
        // By the places of their two ends.
        var counts: [Set<SIMD3<Int>>: Int] = [:]
        func place(_ index: UInt32) -> SIMD3<Int> {
            SIMD3<Int>(mesh.vertices[Int(index)].position * 1e6, rounding: .toNearestOrEven)
        }
        for index in stride(from: 0, to: mesh.indices.count, by: 3) {
            let places = (0..<3).map { place(mesh.indices[index + $0]) }
            for side in 0..<3 {
                let edge: Set = [places[side], places[(side + 1) % 3]]
                if edge.count == 2 { counts[edge, default: 0] += 1 }
            }
        }
        let single = counts.filter { edge, count in
            count == 1 && !(0..<3).contains { axis in
                edge.allSatisfy { abs(abs($0[axis]) - 1_000_000) < 20 }
            }
        }
        #expect(single.isEmpty, "\(single.count) of \(counts.count)")
    }

    @Test func normalsAreThoseOfTheSurface() throws {
        let sphere = try mesh("(3cos(u)sin(v), 3sin(u)sin(v), 3cos(v)) for 0 <= v <= pi")
        for vertex in sphere.vertices where vertex.normal != .zero {
            #expect(abs(abs(dot(vertex.normal, normalize(vertex.position))) - 1) < 1e-3)
        }
        #expect(sphere.vertices.count { $0.normal == .zero } < sphere.vertices.count / 20)
        for vertex in try mesh("z = x").vertices {
            #expect(abs(abs(dot(vertex.normal, normalize(SIMD3(1, 0, -1)))) - 1) < 1e-4)
        }
    }

    @Test func farAwayAndCloseUp() throws {
        for (text, region) in [
            ("x^2", SpaceRegion(center: SpacePoint(1000, 0, 1e6), radius: 1e-3)),
            ("sin(x)", SpaceRegion(center: SpacePoint(.pi / 2, 0, 1), radius: 1e-4)),
            ("((3 + cos(v))cos(u), (3 + cos(v))sin(u), sin(v))",
             SpaceRegion(center: SpacePoint(4, 0, 0), radius: 1e-2)),
        ] {
            let mesh = try mesh(text, in: region)
            #expect(mesh.area > 1, "\(text)")
            #expect(mesh.area < 9, "\(text)")
        }
    }

    /// It stops refining at some point.
    @Test func rapidFunctionsHaveALimit() throws {
        guard case .function(let function) = try spaceStatement("sin(1000x)cos(1000y)") else {
            Issue.record("It isn't a function.")
            return
        }
        var mesher = SurfaceMesher(function, region: SpaceRegion())
        // The usual one takes long to reach.
        mesher.largestCount = 50_000
        let mesh = mesher.mesh()
        #expect(!mesh.isEmpty)
        #expect(mesh.indices.count / 3 <= 50_000)
    }

    /// Waves that are close to each other, but still wide enough to see.
    @Test func wavesAreNotCutShort() throws {
        let waves = try mesh("sin(10(x^2+y^2))/10", in: SpaceRegion(radius: 3.7))
        #expect(waves.indices.count / 3 > 400_000)
        let wrongCount = waves.triangles.count { corners in
            let middle = waves.region.point((corners[0] + corners[1] + corners[2]) / 3)
            return abs(middle.z - sin(10 * (middle.x * middle.x + middle.y * middle.y)) / 10) > 0.02
        }
        #expect(Double(wrongCount) < 0.001 * Double(waves.indices.count / 3), "\(wrongCount)")
    }

    // MARK: Curves

    @Test func curvesAreCutAtTheCube() throws {
        let line = try mesh("(t, t, t)")
        #expect(line.lines.count == 1)
        #expect(line.lines[0].first?.point == SpacePoint(repeating: -1))
        #expect(line.lines[0].last?.point == SpacePoint(repeating: 1))
        #expect(abs(line.lines[0][0].input + 5) < 1e-9)
        let helix = try mesh("(3cos(t), 3sin(t), t/5)")
        #expect(helix.lines.count == 1)
        #expect(helix.lines[0].allSatisfy { abs(length(SIMD2($0.point.x, $0.point.y)) - 0.6) < 1e-6 })
        #expect(try mesh("(t, 10, 0)").isEmpty)
        // One for each time it goes through.
        #expect(try mesh("(t, 10sin(t), 0) for -5 < t < 5").lines.count == 3)
    }

    @Test func curvesHaveGaps() throws {
        #expect(try mesh("(t, floor(t), 0) for -2.5 < t < 2.5").lines.count == 6)
        #expect(try mesh("(t, 1/t, 0) for -5 < t < 5").lines.count == 2)
        let root = try mesh("(t, sqrt(t), 0) for -5 < t < 5").lines
        #expect(root.count == 1)
        #expect(root[0][0].point.x < 1e-9)
    }

    // MARK: Hits

    @Test func raysMeetTheFrontOfASurface() throws {
        let sphere = try mesh("(3cos(u)sin(v), 3sin(u)sin(v), 3cos(v)) for 0 <= v <= pi")
        let hit = try #require(sphere.hit(by: SpaceRay(start: SpacePoint(0, -9, 0), direction: SpacePoint(0, 1, 0))))
        #expect(abs(hit.point.y + 0.6) < 0.002)
        #expect(abs(hit.inputs[0] - 1.5 * .pi) < 0.01)
        #expect(abs(hit.inputs[1] - .pi / 2) < 0.01)
        #expect(sphere.hit(by: SpaceRay(start: SpacePoint(0, -9, 0.7), direction: SpacePoint(0, 1, 0))) == nil)
    }
}
