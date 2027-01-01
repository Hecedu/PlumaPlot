import Foundation
import simd
import Testing
@testable import PlumaPlot

@MainActor @Suite(.serialized) struct SpaceSearchTests {
    private static let scale = 50.0

    private func functions(_ texts: String...) -> [PlottedFunction] {
        PlumaPlotTests.functions(texts, dimensions: .three)
    }

    private func outcome(
        _ kind: GraphSearch.Kind, _ functions: [PlottedFunction], at inputs: [String] = [],
        in region: SpaceRegion = SpaceRegion()
    ) -> SearchOutcome {
        var search = GraphSearch(kind: kind)
        if let first = inputs.first { search.inputText = first }
        if inputs.count > 1 { search.secondInputText = inputs[1] }
        return search.outcome(
            in: functions, region: region, scale: Self.scale,
            meshes: kind == .intersection ? meshes(of: functions, in: region) : [:]
        )
    }

    /// A function jumps over the values between its steps, so nothing crosses it there.
    @Test func wallsAreNotCrossed() {
        let functions = functions("floor(x)", "z = 0.5"), search = GraphSearch(kind: .intersection)
        for hasWalls in [false, true] {
            let outcome = search.outcome(
                in: functions, region: SpaceRegion(), scale: Self.scale,
                meshes: meshes(of: functions, in: SpaceRegion(), hasWalls: hasWalls)
            )
            #expect(outcome.lines.isEmpty, "\(outcome)")
        }
    }

    private func expect(
        _ outcome: SearchOutcome, _ places: [SpacePoint], within tolerance: Double = 1e-7,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        #expect(outcome.points.count == places.count, "\(outcome)", sourceLocation: sourceLocation)
        for (point, place) in zip(outcome.points, places) {
            let found = SpacePoint(point.x, point.y, point.z ?? .nan)
            #expect(
                distance(found, place) < tolerance, "\(found) \(place)", sourceLocation: sourceLocation
            )
        }
    }

    // MARK: Value

    @Test func valuesOfEachKind() {
        expect(outcome(.value, functions("x^2 + y"), at: ["2", "3"]), [SpacePoint(2, 3, 7)])
        expect(outcome(.value, functions("y = x + 2z"), at: ["1", "2"]), [SpacePoint(1, 5, 2)])
        expect(outcome(.value, functions("(cos(t), sin(t), t)"), at: ["pi/2"]), [SpacePoint(0, 1, .pi / 2)])
        expect(outcome(.value, functions("(u, v, uv)"), at: ["2", "3"]), [SpacePoint(2, 3, 6)])
        let cylinder = outcome(.value, functions("r = 2 + z"), at: ["pi/2", "1"])
        expect(cylinder, [SpacePoint(0, 3, 1)])
        #expect(cylinder.points.first?.note == "r = 3")
        let sphere = outcome(.value, functions("ρ = 2 + φ"), at: ["pi/2", "0"])
        expect(sphere, [SpacePoint(0, 2, 0)])
        #expect(sphere.points.first?.note == "ρ = 2")
        expect(outcome(.value, functions("x^2 + y^2 + z^2 = 9"), at: ["0", "0"]), [
            SpacePoint(0, 0, -3), SpacePoint(0, 0, 3),
        ])
    }

    @Test func missingValues() {
        #expect(outcome(.value, functions("1/x"), at: ["0", "1"]).message == "Undefined here")
        #expect(outcome(.value, functions("x + y"), at: ["1"]) == SearchOutcome())
        #expect(outcome(.value, functions("x^2 + y^2 + z^2 = 9"), at: ["4", "0"]).message
            == "No point in view at x = 4, y = 0")
        #expect(outcome(.value, functions("x + y"), at: ["1", "2+"]).message != nil)
        #expect(outcome(.value, []).message == "Enter a function first")
    }

    // MARK: Max and min

    @Test func peaksAndValleys() {
        expect(outcome(.maximum, functions("3 - x^2 - y^2")), [SpacePoint(0, 0, 3)])
        expect(outcome(.minimum, functions("(x - 1.25)^2 + (y + 2)^2 - 1")), [SpacePoint(1.25, -2, -1)])
        expect(outcome(.maximum, functions("x = 2 - (y - 1)^2 - z^2")), [SpacePoint(2, 1, 0)])
        #expect(outcome(.minimum, functions("(x - 1.25)^2 + (y + 2)^2 - 1")).message == nil)
        let half = Double.pi / 2
        expect(outcome(.maximum, functions("sin(x) + sin(y)")), [
            SpacePoint(-3 * half, -3 * half, 2), SpacePoint(-3 * half, half, 2),
            SpacePoint(half, -3 * half, 2), SpacePoint(half, half, 2),
        ])
        // Narrow and at an angle.
        expect(outcome(.maximum, functions("1 - 40(x + y - 1)^2 - (x - y)^2")), [SpacePoint(0.5, 0.5, 1)])
    }

    @Test func onlyTheHighestPeaksCount() {
        // Two peaks, one higher than the other.
        let text = "2exp(-(x - 2)^2 - y^2) + exp(-(x + 2)^2 - y^2)"
        let outcome = outcome(.maximum, functions(text))
        #expect(outcome.points.count == 1)
        #expect(abs((outcome.points.first?.x ?? 0) - 2) < 1e-5)
    }

    @Test func ridgesGiveOnePoint() {
        for text in ["-x^2", "-(x - 2y)^2", "cos(sqrt(x^2 + y^2)) for x^2 + y^2 < 9", "3 - abs(x - 1) - abs(x + 1)"] {
            let outcome = outcome(.maximum, functions(text))
            #expect(outcome.points.count == 1, "\(text) \(outcome)")
        }
        #expect(outcome(.maximum, functions("-x^2")).points.first?.note == "One point of a flat stretch")
        #expect(outcome(.maximum, functions("4 - x^2 - y^2")).points.first?.note == nil)
    }

    @Test func gapsAndBreaks() {
        let hole = outcome(.maximum, functions("sin(x^2 + y^2)/(x^2 + y^2)"))
        expect(hole, [SpacePoint(0, 0, 1)])
        #expect(hole.points.first?.note == "Not defined exactly here")
        #expect(outcome(.maximum, functions("x - floor(x) + 0y")).points.isEmpty)
        #expect(outcome(.maximum, functions("1/(x^2 + y^2)")).message?.contains("higher") == true)
        expect(outcome(.maximum, functions("sqrt(4 - x^2 - y^2)")), [SpacePoint(0, 0, 2)])
    }

    @Test func edgesOfTheView() {
        #expect(outcome(.maximum, functions("x + y")).message == "No maximum in view. Goes higher at the edge")
        #expect(outcome(.minimum, functions("x = y + z")).message
            == "No minimum in view. Goes to a lower x at the edge")
        #expect(outcome(.maximum, functions("2 + 0x")).message == "Flat at z = 2")
        #expect(outcome(.maximum, functions("x^2 + 50")).message == "This surface isn’t in view")
        let saddle = outcome(.maximum, functions("(x^3 - 3x)/3 - y^2"))
        expect(saddle, [SpacePoint(-1, 0, 2.0 / 3)])
        #expect(saddle.message == "Goes higher at the edge of the view")
        #expect(outcome(.maximum, functions("sin(90x) sin(80y)")).message?.contains("rapidly") == true)
    }

    @Test func otherRowsHaveNoExtrema() {
        #expect(outcome(.maximum, functions("x^2 + y^2 + z^2 = 9")).message
            == "Only functions have a max or min, not equations")
        for text in ["(cos(t), sin(t), t)", "(u, v, uv)", "r = 2", "ρ = 2"] {
            #expect(outcome(.maximum, functions(text)) == .onlyValueInSpace)
            #expect(outcome(.yIntercept, functions(text)) == .onlyValueInSpace)
        }
    }

    private func rangeOutcome(
        _ kind: GraphSearch.Kind, _ text: String, _ ranges: (String, String, String, String)
    ) -> SearchOutcome {
        let functions = functions(text)
        var search = GraphSearch(kind: kind)
        search.usesRange = true
        search.range = TypedRange(start: ranges.0, end: ranges.1)
        search.secondRange = TypedRange(start: ranges.2, end: ranges.3)
        #expect(search.rangeOutcome(in: functions) == nil)
        search.searchRange(in: functions, region: SpaceRegion(), scale: Self.scale)
        #expect(search.rangeOutcome(in: functions) != nil)
        return search.outcome(in: functions, region: SpaceRegion(), scale: Self.scale, meshes: [:])
    }

    @Test func rangesIncludeTheirEnds() {
        expect(rangeOutcome(.maximum, "x + y", ("0", "1", "0", "2")), [SpacePoint(1, 2, 3)])
        expect(rangeOutcome(.minimum, "x^2 + y^2", ("1", "3", "-1", "2")), [SpacePoint(1, 0, 1)])
        // Out of view.
        expect(rangeOutcome(.maximum, "x y", ("0", "100", "0", "10")), [SpacePoint(100, 10, 1000)])
        #expect(rangeOutcome(.maximum, "x + 0y", ("0", "1", "0", "1")).points.count == 1)
        #expect(rangeOutcome(.maximum, "1/(x^2 + y^2)", ("-1", "1", "-1", "1")).message
            == "No maximum found. Goes higher at a break")
        #expect(rangeOutcome(.maximum, "x + y", ("1", "0", "0", "2")).message
            == "The range has to end after it starts")
        #expect(rangeOutcome(.maximum, "x + y", ("0", "1", "", "2")).message
            == "Enter where the range starts and ends")
    }

    @Test func rangeIsOutlined() {
        var search = GraphSearch(kind: .maximum)
        let functions = functions("x + y")
        search.range = TypedRange(start: "0", end: "1")
        #expect(search.shownSpaceRange(in: functions) == nil)
        search.usesRange = true
        #expect(search.shownSpaceRange(in: functions) == [.x: 0...1])
        search.secondRange = TypedRange(start: "-1", end: "pi")
        #expect(search.shownSpaceRange(in: functions) == [.x: 0...1, .y: -1 ... .pi])
    }

    // MARK: Z intercepts

    @Test func zIntercepts() {
        #expect(GraphSearch.Kind.yIntercept.title(for: .three) == "Z Intercept")
        #expect(GraphSearch.Kind.yIntercept.title(for: .two) == "Y Intercept")
        expect(outcome(.yIntercept, functions("x^2 + y^2 - 50")), [SpacePoint(0, 0, -50)])
        expect(outcome(.yIntercept, functions("x = z^2 - 4")), [SpacePoint(0, 0, -2), SpacePoint(0, 0, 2)])
        expect(outcome(.yIntercept, functions("x^2 + y^2 + z^2 = 9")), [
            SpacePoint(0, 0, -3), SpacePoint(0, 0, 3),
        ])
        #expect(outcome(.yIntercept, functions("1/x")).message == "No Z intercept. Undefined at x = 0, y = 0")
        #expect(outcome(.yIntercept, functions("x^2 + y^2 = 4")).message == "No Z intercept in view")
        #expect(outcome(.yIntercept, functions("x^2 = y^2")).message == "This surface runs along the Z axis")
    }

    // MARK: Intersections

    @Test(arguments: [
        ("x^2 + y^2", "z = 4"), ("x^2 + y^2 + z^2 = 9", "z = x"), ("(2cos(u), 2sin(u), v)", "z = x"),
        ("z = x", "(2cos(u), 2sin(u), v)"), ("r = 2", "z = x"), ("r = 2", "x^2 + y^2 + z^2 = 9"),
        ("ρ = 3", "z = x"), ("z = x", "ρ = 3"), ("ρ = 3", "r = 2"), ("ρ = -3", "(2cos(u), 2sin(u), v)"),
    ])
    func surfacesMeetAlongLines(first: String, second: String) throws {
        let functions = functions(first, second), outcome = outcome(.intersection, functions)
        #expect(outcome.message == SpaceAnalyzer.meeting)
        #expect(outcome.points.isEmpty)
        #expect(outcome.lines.count > 50)
        for place in outcome.lines.joined() {
            let onSphere = abs(length(place) - 3), onCylinder = abs(place.radius - 2)
            let onPlane = abs(place.z - place.x), onBowl = abs(place.z - 4) + abs(place.radius - 2)
            let expected = [first, second].reduce(0) { sum, text in
                sum + (text.contains("= 9") || text.contains("ρ") ? onSphere : text.contains("cos") || text == "r = 2" ? onCylinder
                    : text == "z = x" ? onPlane : 0)
            }
            #expect((first == "x^2 + y^2" ? onBowl : expected) < 0.03)
        }
    }

    @Test func surfacesThatDoNotCross() {
        #expect(outcome(.intersection, functions("z = 1 + 0x", "z = 2")).message == SpaceAnalyzer.noCrossing)
        // The jump of one isn’t a crossing.
        #expect(outcome(.intersection, functions("z = 1/x", "z = 0")).message == SpaceAnalyzer.noCrossing)
        #expect(outcome(.intersection, functions("x + y", "y + x")).message == SpaceAnalyzer.sameSurfaces)
        #expect(outcome(.intersection, functions("ρ = 3", "x^2 + y^2 + z^2 = 9")).message
            == SpaceAnalyzer.sameSurfaces)
        #expect(outcome(.intersection, functions("ρ = 3", "ρ = 2")).message == SpaceAnalyzer.noCrossing)
        #expect(outcome(.intersection, functions("abs(x)", "x + 0y")).message == SpaceAnalyzer.partialOverlap)
        #expect(outcome(.intersection, functions("(u, v, uv)", "(u, v, u + v)")).message
            == SpaceAnalyzer.twoParametric)
        #expect(outcome(.intersection, functions("x + y")).message == "Enter a second function first")
    }

    @Test func curvesMeetSurfacesAndCurves() {
        expect(outcome(.intersection, functions("(t, 2t, 0)", "x^2 + y^2 + z^2 = 5")), [
            SpacePoint(-1, -2, 0), SpacePoint(1, 2, 0),
        ])
        expect(outcome(.intersection, functions("z = 1 + 0x", "(cos(t), sin(t), t)")), [
            SpacePoint(cos(1), sin(1), 1),
        ])
        expect(outcome(.intersection, functions("r = 2", "(t, 0, 1)")), [
            SpacePoint(-2, 0, 1), SpacePoint(2, 0, 1),
        ])
        expect(outcome(.intersection, functions("ρ = 2", "(t, 0, 0)")), [
            SpacePoint(-2, 0, 0), SpacePoint(2, 0, 0),
        ])
        // Negative distances are on the opposite side, and only the upper half is there.
        expect(outcome(.intersection, functions("ρ = -2 for φ < 0", "(0, 1, t)")), [
            SpacePoint(0, 1, 3.0.squareRoot()),
        ])
        expect(outcome(.intersection, functions("(t, 1, t)", "(2, t, 2)")), [SpacePoint(2, 1, 2)])
        #expect(outcome(.intersection, functions("(t, 1, t)", "(2, t, 3)")).message
            == CurveAnalyzer.noIntersection)
        #expect(outcome(.intersection, functions("(t, 0, 0)", "z = 0")).message
            == "The curve runs along the surface for a part")
        #expect(outcome(.intersection, functions("(t, 0, 0)", "(2t, 0, 0)")).message
            == CurveAnalyzer.partialOverlap)
    }

    // MARK: View

    @Test func centeringKeepsResults() {
        let functions = functions("x = z^2 - 16")
        var search = GraphSearch(kind: .yIntercept), viewport = SpaceViewport()
        search.centerOnResult(in: functions, viewport: &viewport, scale: Self.scale, meshes: [:])
        #expect(viewport.region.center == SpacePoint(0, 0, -4))
        let kept = search.outcome(in: functions, region: viewport.region, scale: Self.scale, meshes: [:])
        #expect(kept.points.count == 2)
        // Turning isn’t a change of what is searched, but moving is.
        search.releaseResults(unlessShowing: viewport.region)
        #expect(search.heldRegion != nil)
        viewport.center(on: SpacePoint(0, 0, -5))
        search.releaseResults(unlessShowing: viewport.region)
        #expect(search.heldRegion == nil)
    }

    @Test func pointsHaveThreeCoordinates() {
        let point = SearchPoint(x: 1, y: -2, z: 2)
        #expect(point.copyText { CurveAnalyzer.formatted($0, scale: 50) } == "(1, -2, 2)")
        #expect(point.distanceToOrigin == 3)
        let others = SearchOutcome(points: [SearchPoint(x: 1, y: -2, z: 5), point])
        #expect(others.point(near: SearchPoint(x: 1, y: -2, z: 2.001), within: 0.01) == point)
    }
}
