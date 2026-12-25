import CoreGraphics
import Foundation
import Testing
@testable import PlumaPlot

/// At 60 points per unit, with (0, 0) at (400, 300), unless zoomed.
struct PolarTests {
    let size = CGSize(width: 800, height: 600)

    func polar(_ text: String) throws -> PolarFunction {
        guard case .polar(let polar) = try MathStatement(parsing: text) else {
            throw MathExpression.ParseError(message: "Not a polar curve")
        }
        return polar
    }

    func lines(
        _ text: String, zoom: Double = 1, center: CGPoint = .zero
    ) throws -> [[ParametricSampler.Sample]] {
        var viewport = GraphViewport()
        viewport.zoom(by: zoom)
        viewport.center(on: center)
        return ParametricSampler(viewport: viewport, size: size).lines(for: try polar(text))
    }

    func length(_ lines: [[ParametricSampler.Sample]]) -> Double {
        var total = 0.0
        for line in lines {
            for (start, end) in zip(line, line.dropFirst()) {
                total += hypot(end.point.x - start.point.x, end.point.y - start.point.y)
            }
        }
        return total
    }

    // MARK: Parsing

    @Test(arguments: [
        ("r = 2cos(θ)", 2.0), ("r = 2cos(theta)", 2), ("r=2cosθ", 2), ("r(θ) = 3", 3),
        ("r = 3", 3), ("R = 1 + sin(Theta)", 1), ("r = θ", 0),
    ])
    func polarCurvesAreRead(text: String, radius: Double) throws {
        #expect(try polar(text).radius(at: 0) == radius)
    }

    /// Only θ is an angle.
    @Test(arguments: ["r = 2t", "r(t) = cos(t)", "f(θ) = cos(θ)", "w = 2θ", "cos(θ)", "speed = 3θ"])
    func otherFunctionsStayFunctions(text: String) throws {
        guard case .function = try MathStatement(parsing: text) else {
            Issue.record("\(text) isn’t a function")
            return
        }
    }

    @Test(arguments: [
        ("r^2 = cos(2θ)", "Write polar curves like r = 2cos(θ)"),
        ("2cos(θ) = r", "Write polar curves like r = 2cos(θ)"),
        ("r = 2cos(", "This function is incomplete"),
        ("r = rθ", "Unknown name “rθ”"),
        ("r(θ) = 2x", "Unknown variable “x”"),
    ])
    func mistakesAreExplained(text: String, message: String) {
        #expect(throws: MathExpression.ParseError(message: message)) {
            try MathStatement(parsing: text)
        }
    }

    /// In half turns, so that nothing is drawn twice.
    @Test(arguments: [
        ("r = 3", 2), ("r = 2cos(θ)", 1), ("r = 1 + cos(θ)", 2), ("r = cos(3θ)", 1),
        ("r = cos(2θ)", 2), ("r = cos(θ/2)", 4), ("r = 1 + cos(2θ/3)", 6), ("r = 1/cos(θ)", 1),
        ("r = sqrt(cos(2θ))", 2), ("r = θ", 40), ("r = e^(-θ)", 40), ("r = floor(θ)", 40),
    ])
    func curvesAreDrawnOnce(text: String, halfTurns: Int) throws {
        #expect(try polar(text).inputs.upperBound == Double(halfTurns) * Double.pi)
    }

    // MARK: Drawing

    @Test(arguments: [
        ("r = 3", 18.8496), ("r = 2cos(θ)", 6.2832), ("r = 1 + cos(θ)", 8),
        ("r = cos(3θ)", 6.6824), ("r = 2", 12.5664),
    ])
    func curvesAreComplete(text: String, expected: Double) throws {
        let lines = try lines(text)
        #expect(lines.count == 1)
        #expect(abs(length(lines) / 60 - expected) < 0.01)
        let start = try #require(lines.first?.first?.point), end = try #require(lines.last?.last?.point)
        #expect(hypot(start.x - end.x, start.y - end.y) < 0.01)
    }

    /// Straight lines, which go through infinity.
    @Test func polesAreNotJoined() throws {
        for (text, zoom) in [("r = 1/cos(θ)", 1.0), ("r = 2/cos(θ)", 0.1), ("r = 1/cos(θ)", 10)] {
            let lines = try lines(text, zoom: zoom)
            let x = 400 + (text.hasPrefix("r = 2") ? 2 : 1) * 60 * zoom
            let isInView = x <= 820
            #expect(lines.isEmpty == !isInView)
            #expect(lines.joined().allSatisfy { abs($0.point.x - x) < 0.1 })
            if isInView { #expect(abs(length(lines) - 640) < 1) }
        }
        // Two branches with nothing in between
        for line in try lines("r = 1/(1 - 2cos(θ))") {
            for (start, end) in zip(line, line.dropFirst()) {
                let middle = CGPoint(
                    x: (start.point.x + end.point.x) / 2, y: (start.point.y + end.point.y) / 2
                )
                let x = (middle.x - 400) / 60, y = (300 - middle.y) / 60
                // The same curve in x and y: x^2 + y^2 = (1 + 2x)^2
                #expect(abs(hypot(x, y) - abs(1 + 2 * x)) < 0.01)
            }
        }
    }

    @Test func jumpsAreNotJoined() throws {
        for line in try lines("r = floor(θ)") {
            for (start, end) in zip(line, line.dropFirst()) {
                #expect(hypot(end.point.x - start.point.x, end.point.y - start.point.y) < 25)
                let radii = [start, end].map { hypot($0.point.x - 400, $0.point.y - 300) }
                #expect(abs(radii[0] - radii[1]) < 0.3)
            }
        }
    }

    /// Both loops reach the origin, where the curve is steepest.
    @Test func undefinedPartsAreLeftOut() throws {
        let lines = try lines("r = 2sqrt(cos(2θ))")
        #expect(abs(length(lines) / 60 - 2 * 5.2441) < 0.02)
        #expect(lines.joined().contains { hypot($0.point.x - 400, $0.point.y - 300) < 0.1 })
    }

    /// Each point is where it should be, and the curve is smooth, however close.
    @Test(arguments: [1.0, 100, 10_000, 150_000])
    func curvesAreSmoothUpClose(zoom: Double) throws {
        let lines = try lines("r = 3", zoom: zoom, center: CGPoint(x: 0, y: 3))
        let scale = 60 * zoom
        #expect(!lines.isEmpty)
        for line in lines {
            for (start, end) in zip(line, line.dropFirst()) {
                let x = ((start.point.x + end.point.x) / 2 - 400) / scale
                let y = 3 + (300 - (start.point.y + end.point.y) / 2) / scale
                #expect(abs(hypot(x, y) - 3) * scale < 0.3)
            }
        }
    }

    @Test func curvesOutOfViewAreEmpty() throws {
        #expect(try lines("r = 3", center: CGPoint(x: 50, y: 0)).isEmpty)
        #expect(try lines("r = sqrt(-1)").isEmpty)
        #expect(try lines("r = 1/0").isEmpty)
    }

    // MARK: Tracing

    func trace(
        _ text: String, from start: CGPoint, to end: CGPoint
    ) throws -> CurveTracer.TracedPoint? {
        var function = PlottedFunction(colorIndex: 0)
        function.text = text
        let tracer = CurveTracer(viewport: GraphViewport(), size: size)
        guard var trace = tracer.grab(at: start, in: [function]) else { return nil }
        trace.pointer = end
        return tracer.point(for: trace, in: [function])
    }

    @Test func pointFollowsThePointer() throws {
        // All the way around, a little outside of the circle
        for step in 0..<72 {
            let angle = Double(step) * .pi / 36
            let pointer = CGPoint(x: 400 + 200 * cos(angle), y: 300 - 200 * sin(angle))
            let traced = try #require(
                try trace("r = 3", from: CGPoint(x: 585, y: 300), to: pointer)
            )
            let point = try #require(traced.point)
            #expect(traced.radius == 3)
            #expect(abs(hypot(point.x, point.y) - 3) < 1e-9)
            #expect(hypot(point.x - 3 * cos(angle), point.y - 3 * sin(angle)) < 0.02)
            // To the decimals that make a difference
            #expect(abs(traced.input * 1000 - (traced.input * 1000).rounded()) < 1e-6)
        }
    }

    @Test func onlyTheCurveCanBeGrabbed() throws {
        let center = CGPoint(x: 400, y: 300)
        #expect(try trace("r = 3", from: center, to: center) == nil)
        #expect(try trace("r = 3", from: CGPoint(x: 571, y: 300), to: center) != nil)
        #expect(try trace("r = 3", from: CGPoint(x: 568, y: 300), to: center) == nil)
    }

    /// Where the curve is negative, the point is on the opposite side.
    @Test func negativeDistancesAreTraced() throws {
        // The inner loop of the curve, up to x = 1 at an angle of pi
        let pointer = CGPoint(x: 460, y: 300)
        let traced = try #require(try trace("r = 1 + 2cos(θ)", from: pointer, to: pointer))
        #expect(abs(try #require(traced.radius) + 1) < 0.001)
        #expect(abs(traced.input - .pi) < 0.01)
        #expect(abs(try #require(traced.point).x - 1) < 0.001)
    }

    // MARK: Search

    func outcome(_ kind: GraphSearch.Kind, _ texts: [String], at input: String = "") -> SearchOutcome {
        let functions = texts.map { text in
            var function = PlottedFunction(colorIndex: 0)
            function.text = text
            return function
        }
        var search = GraphSearch(kind: kind)
        search.inputText = input
        return search.outcome(in: functions, viewport: GraphViewport(), size: size)
    }

    @Test func valueIsAtAnAngle() throws {
        let point = try #require(outcome(.value, ["r = 2 + sin(θ)"], at: "pi/2").points.first)
        #expect(point == SearchPoint(x: 0, y: 3, note: "r = 3"))
        #expect(outcome(.value, ["r = 1/θ"], at: "0").message == "Undefined here")
    }

    @Test func otherSearchesSaySo() {
        for kind in [GraphSearch.Kind.maximum, .minimum, .yIntercept] {
            #expect(outcome(kind, ["r = 3"]) == .onlyValue)
        }
        for other in ["x", "r = 2", "x^2 = 9", "x^2 + y^2 = 9"] {
            #expect(outcome(.intersection, ["r = 3", other]) == .onlyValue)
            #expect(outcome(.intersection, [other, "r = 3"]) == .onlyValue)
        }
    }
}
