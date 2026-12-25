import CoreGraphics
import Foundation
import Testing
@testable import PlumaPlot

/// Equations in x and y. At 60 points per unit, with (0, 0) at (400, 300), unless zoomed.
struct RelationTests {
    let size = CGSize(width: 800, height: 600)

    func relation(_ text: String) throws -> MathRelation {
        guard case .relation(let relation) = try MathStatement(parsing: text) else {
            throw MathExpression.ParseError(message: "Not in x and y")
        }
        return relation
    }

    func contour(_ text: String, zoom: Double = 1) throws -> Contour {
        var viewport = GraphViewport()
        viewport.zoom(by: zoom)
        return ContourFinder(relation: try relation(text), viewport: viewport, size: size).contour()
    }

    func functions(_ texts: String...) -> [PlottedFunction] {
        texts.map { text in
            var function = PlottedFunction(colorIndex: 0)
            function.text = text
            return function
        }
    }

    func length(_ contour: Contour) -> Double {
        contour.segments.map { hypot($0.end.x - $0.start.x, $0.end.y - $0.start.y) }.reduce(0, +)
    }

    // MARK: Parsing

    @Test(arguments: [
        "x^2 + y^2 = 9", "9 = x^2 + y^2", "xy = 4", "x*y = 4", "2x + 3y = 6", "X^2 + Y^2 = 9",
        "sin(x) = cos(y)", "y^2 = x^3 - x", "y = x + y", "x = y^2 + x", "y = xy + 1", "x + y = 0",
    ])
    func equationsInXAndYAreRecognized(text: String) {
        #expect(throws: Never.self) { try relation(text) }
    }

    // MARK: Drawing

    @Test(arguments: [0.05, 0.3, 1, 1.5])
    func circlesAreRoundAndClosed(zoom: Double) throws {
        let contour = try contour("x^2 + y^2 = 9", zoom: zoom)
        let radius = 180 * zoom
        for point in contour.segments.flatMap({ [$0.start, $0.end] }) {
            #expect(abs(hypot(point.x - 400, point.y - 300) - radius) < 0.02)
        }
        #expect(abs(length(contour) / (2 * .pi * radius) - 1) < 0.01)
        #expect(contour.dots.isEmpty && contour.areas.isEmpty)
        // Every piece goes on where another ends.
        let ends = contour.segments.flatMap { [$0.start, $0.end] }
        for (index, end) in ends.enumerated() {
            #expect(ends.enumerated().contains { other, point in
                other / 2 != index / 2 && hypot(point.x - end.x, point.y - end.y) < 0.05
            })
        }
    }

    @Test func linesAndCornersAreExact() throws {
        #expect(abs(length(try contour("x + y = 0")) - 600 * 2.0.squareRoot()) < 12)
        // A square with corners 180 points from the middle
        let square = try contour("abs(x) + abs(y) = 3")
        #expect(abs(length(square) - 4 * 180 * 2.0.squareRoot()) < 4)
        // Two lines that cross
        #expect(abs(length(try contour("x^2 = y^2")) - 2 * 600 * 2.0.squareRoot()) < 24)
    }

    @Test func curvesThatOnlyTouchZeroAreFound() throws {
        for text in ["(x + y)^2 = 0", "0 = (x + y)^2", "abs(x + y) = 0", "sqrt(x + y) = 0"] {
            #expect(abs(length(try contour(text)) - 600 * 2.0.squareRoot()) < 12)
        }
    }

    @Test func singlePointsAndTinyCirclesAreFound() throws {
        let point = try contour("x^2 + y^2 = 0")
        #expect(point.segments.isEmpty || length(point) < 1)
        let spot = try contour("(x-1)^2 + (y-1)^2 + 1 = 1")
        #expect(spot.dots.count == 1)
        let dot = try #require(spot.dots.first)
        #expect(hypot(dot.x - 460, dot.y - 240) < 0.001)
        for zoom in [0.01, 0.001, 0.0001] {
            #expect(!(try contour("x^2 + y^2 = 9", zoom: zoom).isEmpty))
        }
    }

    @Test(arguments: ["x^2 + y^2 = -1", "1/(xy) = 0", "x^2 + y^2 = 1000", "x + y = x + y + 1"])
    func nothingIsDrawnWithoutSolutions(text: String) throws {
        #expect(try contour(text).isEmpty)
    }

    @Test func polesAndJumpsAreNotCurves() throws {
        // Only the hyperbola, and not the axes
        for segment in try contour("1/(xy) = 1").segments {
            let x = (segment.start.x - 400) / 60, y = (300 - segment.start.y) / 60
            #expect(abs(x * y - 1) < 0.02)
        }
        #expect(try contour("floor(x) + floor(y) = 0.5").isEmpty)
    }

    @Test func areasAreFilled() throws {
        let area = try contour("floor(x) = floor(y)").areas.map { $0.width * $0.height }.reduce(0, +)
        // Ten squares of 60 by 60 points
        #expect(abs(area - 36_000) < 2500)
    }

    // MARK: Tracing

    @Test func circlesAreTracedAllTheWayAround() throws {
        let tracer = CurveTracer(viewport: GraphViewport(), size: size)
        let functions = functions("x^2 + y^2 = 9")
        #expect(tracer.grab(at: CGPoint(x: 400, y: 300), in: functions) == nil)
        var trace = try #require(tracer.grab(at: CGPoint(x: 586, y: 300), in: functions))
        for degrees in stride(from: 0.0, to: 360, by: 5) {
            let angle = degrees * .pi / 180
            trace.pointer = CGPoint(x: 400 + 250 * cos(angle), y: 300 - 250 * sin(angle))
            let point = try #require(tracer.point(for: trace, in: functions)?.point)
            #expect(abs(point.x * point.x + point.y * point.y - 9) < 1e-12)
            #expect(hypot(point.x - 3 * cos(angle), point.y - 3 * sin(angle)) < 0.05)
        }
        trace.pointer = CGPoint(x: 700, y: 300)
        #expect(tracer.point(for: trace, in: functions)?.point == SearchPoint(x: 3, y: 0))
    }

    // MARK: Searching

    func outcome(
        _ kind: GraphSearch.Kind, _ functions: [PlottedFunction], input: String = ""
    ) -> SearchOutcome {
        var search = GraphSearch(kind: kind)
        search.inputText = input
        return search.outcome(in: functions, viewport: GraphViewport(), size: size)
    }

    func expect(
        _ outcome: SearchOutcome, _ expected: [(Double, Double)],
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        #expect(outcome.points.count == expected.count, "\(outcome)", sourceLocation: sourceLocation)
        for (point, expected) in zip(outcome.points, expected) {
            #expect(
                abs(point.x - expected.0) < 1e-7 && abs(point.y - expected.1) < 1e-7,
                "\(point)", sourceLocation: sourceLocation
            )
        }
    }

    @Test func valuesAndInterceptsAreFound() {
        let circle = functions("x^2 + y^2 = 25/4")
        expect(outcome(.value, circle, input: "1.5"), [(1.5, -2), (1.5, 2)])
        expect(outcome(.value, circle, input: "2.5"), [(2.5, 0)])
        #expect(outcome(.value, circle, input: "4").message == "No point in view at x = 4")
        expect(outcome(.yIntercept, circle), [(0, -2.5), (0, 2.5)])
        #expect(outcome(.maximum, circle).message == "Only functions have a max or min, not equations")
    }

    @Test func intersectionsWithOtherCurvesAreFound() {
        let circle = "x^2 + y^2 = 9"
        let half = 4.5.squareRoot()
        expect(outcome(.intersection, functions(circle, "x")), [(-half, -half), (half, half)])
        expect(outcome(.intersection, functions("x = 0", circle)), [(0, -3), (0, 3)])
        expect(outcome(.intersection, functions(circle, "x^2 = 9")), [(-3, 0), (3, 0)])
        // Touches at the top
        expect(outcome(.intersection, functions(circle, "3")), [(0, 3)])
        #expect(outcome(.intersection, functions(circle, "4")).message == "No intersection in view")
        #expect(outcome(.intersection, functions(circle, "sqrt(9 - x^2)")).message
            == "These curves overlap for part of the view")
    }

    @Test func intersectionsOfTwoEquationsAreFound() {
        let circle = "x^2 + y^2 = 4", half = 2.0.squareRoot()
        expect(outcome(.intersection, functions(circle, "x + y = 0")), [(-half, half), (half, -half)])
        let other = outcome(.intersection, functions(circle, "(x - 2)^2 + y^2 = 4"))
        expect(other, [(1, -3.0.squareRoot()), (1, 3.0.squareRoot())])
        #expect(outcome(.intersection, functions(circle, "x^2 + y^2 = 1")).message
            == "No intersection in view")
        #expect(outcome(.intersection, functions(circle, circle)).message
            == "These curves are the same in view")
        #expect(outcome(.intersection, functions(circle, "4 = x^2 + y^2")).message
            == "These curves overlap for part of the view")
        // Two circles that touch
        let touching = outcome(.intersection, functions("x^2 + y^2 = 1", "(x - 3)^2 + y^2 = 4"))
        #expect(touching.points.count == 1, "\(touching)")
        if let point = touching.points.first { #expect(hypot(point.x - 1, point.y) < 1e-3) }
    }

    // MARK: Speed

    /// In a large window, and without the optimizations of a release build.
    @Test(arguments: [
        "x^2 + y^2 = 9", "sin(x) = cos(y)", "sin(x*y) = 0", "sqrt(x) + sqrt(y) = 2",
        "sin(100x) = cos(100y)",
    ])
    func contoursAreFast(text: String) throws {
        let finder = ContourFinder(
            relation: try relation(text), viewport: GraphViewport(),
            size: CGSize(width: 1600, height: 1000)
        )
        let clock = ContinuousClock()
        let time = clock.measure { _ = finder.contour() }
        #expect(time < .seconds(1))
    }
}
