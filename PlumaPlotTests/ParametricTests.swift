import CoreGraphics
import Foundation
import Testing
@testable import PlumaPlot

/// At 60 points per unit, with (0, 0) at (400, 300).
struct ParametricTests {
    let size = CGSize(width: 800, height: 600)

    func curve(_ text: String) throws -> ParametricFunction {
        guard case .parametric(let curve) = try MathStatement(parsing: text) else {
            throw MathExpression.ParseError(message: "Not a parametric curve")
        }
        return curve
    }

    func points(_ text: String) throws -> [CGPoint] {
        guard case .points(let list) = try MathStatement(parsing: text) else {
            throw MathExpression.ParseError(message: "Not a point")
        }
        return list.points
    }

    func function(_ text: String) -> PlottedFunction {
        var function = PlottedFunction(colorIndex: 0)
        function.text = text
        return function
    }

    // MARK: Parsing

    @Test(arguments: [
        ("(cos(t), sin(t))", "t"), ("c(t) = (cos(t), sin(t))", "t"), ("c = (cos(s), sin(s))", "s"),
        ("(x, y) = (cos(t), sin(t))", "t"), ("(cos(theta), sin(θ))", "θ"), ("(cos(t), t)", "t"),
        ("(1, t^2)", "t"), ("((t+1)^0, t)", "t"),
    ])
    func curvesAreRead(text: String, variable: String) throws {
        let curve = try curve(text)
        #expect(curve.point(at: 0).x == 1)
        #expect(curve.inputName == variable)
    }

    @Test(arguments: [
        ("(2, 3)", [CGPoint(x: 2, y: 3)]), ("A = (2, 3)", [CGPoint(x: 2, y: 3)]),
        ("(-1/2, sqrt(4))", [CGPoint(x: -0.5, y: 2)]),
        ("(1, 2), (3, 4)", [CGPoint(x: 1, y: 2), CGPoint(x: 3, y: 4)]),
        ("((1+1), (3))", [CGPoint(x: 2, y: 3)]),
    ])
    func pointsAreRead(text: String, expected: [CGPoint]) throws {
        #expect(try points(text) == expected)
    }

    @Test(arguments: ["(x+1)^2", "(x+1) for x < 1, (x-1)", "(x)(x+1)"])
    func otherParenthesesAreFunctions(text: String) throws {
        guard case .function = try MathStatement(parsing: text) else {
            Issue.record("\(text) isn’t a function")
            return
        }
    }

    @Test(arguments: [
        ("(1, 2, 3)", "Points have two coordinates, like (2, 3)"),
        ("(1, 2", "Missing “)”"), ("(1,", "This function is incomplete"),
        ("(1, 2) + 1", "Unexpected “+”"), ("(1/0, 2)", "A coordinate is undefined"),
        ("(x, y)", "Use one variable, not x and y"), ("c(t) = (s, 1)", "Unknown variable “s”"),
        ("(t, 1), (t, 2)", "Write each curve on its own line"),
        ("(1, 2) for 1 < 2", "Only functions can have conditions"),
        ("(t, 1) for t", "Write conditions like x < 3"),
    ])
    func mistakesAreExplained(text: String, message: String) {
        #expect(throws: MathExpression.ParseError(message: message)) {
            try MathStatement(parsing: text)
        }
    }

    // MARK: Inputs

    @Test(arguments: [
        ("(cos(t), sin(t))", 0.0, 2 * Double.pi), ("(cos(2t), sin(4t))", 0, Double.pi),
        ("(cos(2pi*t), sin(2pi*t))", 0, 1), ("(cos(t/3), sin(t/2))", 0, 12 * Double.pi),
        ("(t, t^2)", -100, 100), ("(t - sin(t), 1 - cos(t))", -100, 100),
        ("(t, t^2) for 0 <= t <= 1", 0, 1), ("(t, 1) for t > 2", 2, 100),
        ("(t, 1) for t < 2", -100, 2), ("(t, 1) for 0 < t < 500", 0, 500),
        ("(t, 1) for t > 300", 300, 300), ("(t, 1) for t^2 < 4", -100, 100),
    ])
    func inputsCoverTheCurve(text: String, start: Double, end: Double) throws {
        let inputs = try curve(text).inputs
        #expect(abs(inputs.lowerBound - start) < 1e-9 && abs(inputs.upperBound - end) < 1e-9)
    }

    // MARK: Drawing

    @Test(arguments: [
        ("(2cos(t), 2sin(t))", 12.5664, 1), ("(3cos(t), 2sin(t))", 15.8654, 1),
        ("(t, 2t) for 0 <= t <= 1", 2.2361, 1), ("(2cos(t)^3, 2sin(t)^3)", 12, 1),
        ("(floor(t), t) for 0 <= t < 3", 3, 3),
    ])
    func curvesAreComplete(text: String, length: Double, count: Int) throws {
        let lines = ParametricSampler(viewport: GraphViewport(), size: size)
            .lines(for: try curve(text))
        #expect(lines.count == count)
        var total = 0.0
        for line in lines {
            for (start, end) in zip(line, line.dropFirst()) {
                total += hypot(end.point.x - start.point.x, end.point.y - start.point.y)
            }
        }
        #expect(abs(total / 60 - length) < 0.01)
    }

    @Test func onlyOpenCurvesHaveEnds() throws {
        #expect(try curve("(t, t^2) for 0 <= t < 2").endPoints == [
            CurveEnd(point: .zero, isIncluded: true),
            CurveEnd(point: CGPoint(x: 2, y: 4), isIncluded: false),
        ])
        for range in ["0 <= t <= 2pi", "0 <= t < 2pi"] {
            #expect(try curve("(cos(t), sin(t)) for \(range)").endPoints.isEmpty)
        }
        let open = try curve("(cos(t), sin(t)) for 0 < t < 2pi").endPoints
        #expect(!open.isEmpty && open.allSatisfy { !$0.isIncluded })
        #expect(try curve("(cos(t), sin(t))").endPoints.isEmpty)
        guard case .polar(let circle) = try MathStatement(parsing: "r = 2 for 0 <= θ < 2pi") else {
            Issue.record("Not polar")
            return
        }
        #expect(circle.endPoints.isEmpty)
    }

    // MARK: Tracing

    func trace(_ text: String, from start: CGPoint, to end: CGPoint) -> CurveTracer.TracedPoint? {
        let function = function(text)
        let tracer = CurveTracer(viewport: GraphViewport(), size: size)
        guard var trace = tracer.grab(at: start, in: [function]) else { return nil }
        trace.pointer = end
        return tracer.point(for: trace, in: [function])
    }

    @Test func pointFollowsThePointer() throws {
        let traced = try #require(trace(
            "(3cos(t), 2sin(t))", from: CGPoint(x: 580, y: 300), to: CGPoint(x: 400, y: 150)
        ))
        let point = try #require(traced.point)
        #expect(traced.inputName == "t" && traced.radius == nil)
        #expect(abs(traced.input - .pi / 2) < 0.01)
        #expect(abs(point.x) < 0.02 && abs(point.y - 2) < 0.001)
    }

    @Test func pointsCanBeHeld() throws {
        let list = "(1, 1), (-2, 0)"
        let traced = try #require(
            trace(list, from: CGPoint(x: 283, y: 306), to: CGPoint(x: 460, y: 240))
        )
        #expect(traced.point == SearchPoint(x: -2, y: 0) && traced.inputName == nil)
        #expect(trace(list, from: CGPoint(x: 340, y: 300), to: .zero) == nil)
    }

    // MARK: Search

    @Test func valueIsAtAnInput() throws {
        let functions = ["(2, 3)", "(t, t^2)", "x"].map(function)
        var search = GraphSearch(kind: .value)
        search.inputText = "3"
        // Points can't be searched, so the curve is the first one.
        #expect(search.selection(in: functions).first?.inputName == "t")
        #expect(search.outcome(in: functions, viewport: GraphViewport(), size: size).points
            == [SearchPoint(x: 3, y: 9)])
        for kind in [GraphSearch.Kind.maximum, .yIntercept, .intersection] {
            search.kind = kind
            #expect(search.outcome(in: functions, viewport: GraphViewport(), size: size)
                == .onlyValue)
        }
    }

    // MARK: Typesetting

    @Test(arguments: ["(2, 3)", "A = (1/2, 3), (4, 5)", "c(t) = (cos(t), t^2/2) for 0 < t < 1"])
    func inkStaysInBox(text: String) throws {
        let box = MathTypesetter.box(for: try MathStatement(parsing: text), fontSize: 100)
        let ink = box.path.boundingBoxOfPath
        #expect(ink.minX > -15 && ink.maxX < box.width + 1)
        #expect(ink.maxY < box.ascent + 1 && ink.minY > -box.descent - 1)
    }
}
