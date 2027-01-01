import CoreGraphics
import Foundation
import Testing
@testable import PlumaPlot

/// At 60 points per unit, with (0, 0) at (400, 300).
struct ParametricTests {
    func curve(_ text: String) throws -> ParametricFunction { try content(of: MathStatement(parsing: text)) }

    func points(_ text: String) throws -> [CGPoint] {
        let list: PointList = try content(of: MathStatement(parsing: text))
        return list.points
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
        let lines = ParametricSampler(viewport: GraphViewport(), size: viewSize).lines(for: try curve(text))
        #expect(lines.count == count)
        let total = lines.map { $0.map(\.point).pathLength }.reduce(0, +)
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
        #expect(try polar("r = 2 for 0 <= θ < 2pi").endPoints.isEmpty)
    }

    // MARK: Tracing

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
        let functions = functions("(2, 3)", "(t, t^2)", "x")
        // Points can't be searched, so the curve is the first one.
        #expect(GraphSearch(kind: .value).selection(in: functions).first?.inputNames == ["t"])
        #expect(outcome(.value, functions, input: "3").points == [SearchPoint(x: 3, y: 9)])
        for kind in [GraphSearch.Kind.maximum, .yIntercept, .intersection] {
            #expect(outcome(kind, functions, input: "3") == .onlyValue)
        }
    }
}
