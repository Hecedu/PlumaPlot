import CoreGraphics
import simd
import Testing
@testable import PlumaPlot

@MainActor @Suite(.serialized) struct SpaceTracerTests {
    private static let size = CGSize(width: 600, height: 500)

    private func functions(_ texts: String...) -> [PlottedFunction] {
        PlumaPlotTests.functions(texts, dimensions: .three)
    }

    private func tracer(
        _ functions: [PlottedFunction], from direction: SpaceDirection = .angled,
        isOrthographic: Bool = false, meshRegion: SpaceRegion = SpaceRegion()
    ) -> SpaceTracer {
        let viewport = SpaceViewport(direction: direction, isOrthographic: isOrthographic)
        return SpaceTracer(
            projection: SpaceProjection(viewport: viewport, size: Self.size),
            meshes: meshes(of: functions, in: meshRegion)
        )
    }

    @Test(arguments: [
        "sin(x) + cos(y)", "x^2 + y^2 + z^2 = 9", "r = 2 + cos(3θ)", "(u, v, uv/5)", "y = x/2 + z/3",
        "ρ = 3 + cos(3θ)cos(φ)",
    ], [false, true])
    func surfacesAreFollowed(text: String, isOrthographic: Bool) throws {
        let functions = functions(text), tracer = tracer(functions, isOrthographic: isOrthographic)
        let start = CGPoint(x: 305, y: 262)
        #expect(tracer.grab(at: start, in: functions, includesSurfaces: false) == nil)
        var trace = try #require(tracer.grab(at: start, in: functions, includesSurfaces: true))
        for x in stride(from: 290.0, through: 320, by: 5) {
            trace.pointer.x = x
            let traced = try #require(tracer.point(for: trace, in: functions)), point = traced.point
            // Rounded to about a point on screen, which can be more where the surface is steep.
            let place = tracer.projection.screenPoint(point)
            #expect(place.distance(to: trace.pointer) < 8, "\(place) \(x)")
            let error = switch text {
            case "sin(x) + cos(y)": point.z - sin(point.x) - cos(point.y)
            case "x^2 + y^2 + z^2 = 9": length(point) - 3
            case "r = 2 + cos(3θ)": point.radius - 2 - cos(3 * atan2(point.y, point.x))
            case "ρ = 3 + cos(3θ)cos(φ)": length(point) - 3 - cos(3 * point.angle) * cos(point.elevation)
            case "(u, v, uv/5)": point.z - point.x * point.y / 5
            default: point.y - point.x / 2 - point.z / 3
            }
            #expect(abs(error) < 1e-9)
        }
    }

    @Test func valuesAreRound() throws {
        let functions = functions("x^2/5 + y/3"), tracer = tracer(functions)
        let trace = try #require(tracer.grab(at: CGPoint(x: 310, y: 280), in: functions, includesSurfaces: true))
        let point = try #require(trace.last).point
        for value in [point.x, point.y] { #expect(abs(value * 100 - (value * 100).rounded()) < 1e-9) }
    }

    @Test func variablesAreShown() throws {
        for (text, names) in [("(u, v, uv/5)", ["u", "v"]), ("r = 3", ["r", "θ"]), ("x + y", []), ("ρ = 3", ["ρ", "θ", "φ"])] {
            let functions = functions(text), tracer = tracer(functions)
            let trace = tracer.grab(at: CGPoint(x: 300, y: 250), in: functions, includesSurfaces: true)
            #expect(trace?.last?.inputs.map(\.name) == names)
        }
    }

    @Test func curvesAreTracedWithoutAskingForSurfaces() throws {
        let functions = functions("(3cos(t), 3sin(t), t/5)"), tracer = tracer(functions)
        let place = tracer.projection.screenPoint(SpacePoint(3, 0, 0))
        let start = CGPoint(x: place.x + 3, y: place.y - 2)
        let trace = try #require(tracer.grab(at: start, in: functions, includesSurfaces: false))
        let traced = try #require(tracer.point(for: trace, in: functions))
        let input = try #require(traced.inputs.first)
        #expect(input.name == "t")
        #expect(distance(traced.point, SpacePoint(3 * cos(input.value), 3 * sin(input.value), input.value / 5)) < 1e-9)
        #expect(tracer.grab(at: CGPoint(x: 300, y: 30), in: functions, includesSurfaces: false) == nil)
    }

    @Test func pointsStayWhereTheyAre() throws {
        let functions = functions("(1, 2, 3), (0, 0, 0)"), tracer = tracer(functions)
        let place = tracer.projection.screenPoint(SpacePoint(1, 2, 3))
        var trace = try #require(tracer.grab(at: place, in: functions, includesSurfaces: false))
        trace.pointer.x += 40
        #expect(tracer.point(for: trace, in: functions)?.point == SpacePoint(1, 2, 3))
    }

    /// From above, the plane is in front of the lower point.
    @Test(arguments: [false, true]) func surfacesHideWhatIsBehindThem(isOrthographic: Bool) {
        for (text, isFound) in [("(1, 1, -2)", false), ("(1, 1, 2)", true)] {
            let functions = functions(text, "z = 0")
            let tracer = tracer(functions, from: .above, isOrthographic: isOrthographic)
            let point = SpacePoint(1, 1, text.contains("-") ? -2 : 2)
            let trace = tracer.grab(
                at: tracer.projection.screenPoint(point), in: functions, includesSurfaces: false
            )
            #expect((trace != nil) == isFound)
        }
    }

    @Test func closestSurfaceIsTraced() {
        let functions = functions("z = 1 + 0x", "z = 2 + 0x"), tracer = tracer(functions, from: .above)
        let trace = tracer.grab(at: CGPoint(x: 300, y: 250), in: functions, includesSurfaces: true)
        #expect(trace?.functionID == functions[1].id)
        #expect(trace?.last?.point.z == 2)
    }

    @Test func lastPointStaysWhenTheSurfaceIsLeft() throws {
        let functions = functions("x^2 + y^2 + z^2 = 4"), tracer = tracer(functions)
        var trace = try #require(tracer.grab(at: CGPoint(x: 300, y: 250), in: functions, includesSurfaces: true))
        trace.pointer = CGPoint(x: 20, y: 20)
        #expect(tracer.point(for: trace, in: functions)?.point == trace.last?.point)
        var hidden = functions
        hidden[0].isVisible = false
        #expect(tracer.point(for: trace, in: hidden) == nil)
        #expect(tracer.point(for: trace, in: []) == nil)
    }

    /// While a new mesh is calculated, the old one is at another place in the cube.
    @Test func olderMeshesAreFollowedAsWell() throws {
        let functions = functions("x/4 + y/4")
        let tracer = tracer(functions, meshRegion: SpaceRegion(center: SpacePoint(1, 1, 0), radius: 8))
        let trace = try #require(tracer.grab(at: CGPoint(x: 310, y: 255), in: functions, includesSurfaces: true))
        let point = try #require(trace.last).point, place = tracer.projection.screenPoint(point)
        #expect(place.distance(to: CGPoint(x: 310, y: 255)) < 3)
    }

    @Test func solidsAreNotTraced() {
        let functions = functions("z < 0"), tracer = tracer(functions)
        #expect(tracer.grab(at: CGPoint(x: 300, y: 260), in: functions, includesSurfaces: true) == nil)
    }
}
