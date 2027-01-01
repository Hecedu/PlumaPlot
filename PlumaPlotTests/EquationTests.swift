import CoreGraphics
import Testing
@testable import PlumaPlot

/// The view shows x from -6.67 to 6.67 and y from -5 to 5, unless zoomed.
struct EquationTests {
    func equation(_ text: String) throws -> MathEquation { try content(of: MathStatement(parsing: text)) }

    func solutions(
        _ text: String, zoom: Double = 1, center: CGPoint = .zero
    ) throws -> EquationSolver.Solutions {
        let viewport = GraphViewport(center: center, scale: 60 * zoom)
        return EquationSolver(viewport: viewport, size: viewSize).solutions(of: try equation(text))
    }

    // MARK: Parsing

    @Test(arguments: [
        "x^2 = 9", "9 = x^2", "2x = 4", "3 = x", "x + 1 = 2", "x² = 9", "√x = 2", "t^2 = 9",
        "sin(x) = 0", "Sin(x) = 0", "sin x = 0", "sinx = 0", "sin t = 0", "xsin(x) = 1",
        "t sin(t) = 1", "x sin x = 1", "abs(x) = 3", "log2(x) = 3", "pix = 3", "xx = 9",
        "x = x^2", "x = cos(x)", "y = y^2", "z = z + 1", "x^2 = x",
    ])
    func equationsAreRecognized(text: String) {
        #expect(throws: Never.self) { try equation(text) }
    }

    // MARK: Solving

    @Test(arguments: [
        ("x^2 = 9", [-3, 3]),
        ("y^2 = 9", [-3, 3]),
        ("9 = x^2", [-3, 3]),
        ("2x + 1 = 4", [1.5]),
        ("x^2 = x", [0, 1]),
        ("x = x^2", [0, 1]),
        ("x^3 = 4x", [-2, 0, 2]),
        ("abs(x) = 3", [-3, 3]),
        ("x^2 = 2", [-2.0.squareRoot(), 2.0.squareRoot()]),
        ("x = cos(x)", [0.7390851332151607]),
        ("sin(x) = 0", [-2 * Double.pi, -.pi, 0, .pi, 2 * .pi]),
        // Only touches
        ("x^2 = 0", [0]),
        ("(x - 1)^2 = 0", [1]),
        ("x^2 - 2x + 1 = 0", [1]),
        ("sin(x) = 1", [-1.5 * Double.pi, 0.5 * .pi]),
        // At the end of where it is defined
        ("sqrt(x) = 0", [0]),
        ("ln(x) = 0", [1]),
        // Never true
        ("x^2 = -9", []),
        ("z = z + 1", []),
        ("1/x = 0", []),
        ("e^x = 0", []),
        // Jumps past it
        ("floor(x) = 0.5", []),
        ("1/x = 2", [0.5]),
        // Undefined exactly there
        ("x^2/x = 0", []),
        // Outside of the view
        ("x = x/2 + 50", []),
    ] as [(String, [Double])])
    func findsSolutions(text: String, expected: [Double]) throws {
        let solutions = try solutions(text)
        #expect(solutions.ranges.isEmpty)
        #expect(solutions.values.count == expected.count, "\(solutions.values)")
        for (value, expected) in zip(solutions.values, expected) {
            #expect(abs(value - expected) < 1e-7)
        }
    }

    @Test func wholeSolutionsAreExact() throws {
        #expect(try solutions("x^2 = 9").values == [-3, 3])
        #expect(try solutions("x^2 = 0.25").values == [-0.5, 0.5])
    }

    /// At its widest, a point on screen is ten thousand units.
    @Test func zoomingAllTheWayOutKeepsTheSolutions() throws {
        #expect(try solutions("x^2 = 9", zoom: 1.0 / 600_000).values == [-3, 3])
        #expect(try solutions("x^2 = -9", zoom: 1.0 / 600_000).isEmpty)
    }

    @Test(arguments: [0.001, 0.1, 1, 10, 100])
    func zoomingKeepsTheSolutions(zoom: Double) throws {
        #expect(try solutions("x^2 = 0.0001", zoom: zoom).values == [-0.01, 0.01])
        #expect(try solutions("x^2 + 5 = 0", zoom: zoom).isEmpty)
        #expect(try solutions("x^2 = -0.01", zoom: zoom).isEmpty)
        #expect(try solutions("(x - 0.01)^2 = 0", zoom: zoom).values.count == 1)
    }

    @Test func solutionsFarAwayAreFound() throws {
        let far = try solutions("x = x/2 + 50", center: CGPoint(x: 101, y: 0))
        #expect(far.values == [100])
    }

    @Test func rangesOfSolutionsAreKept() throws {
        let step = try #require(try solutions("floor(x) = 2").ranges.first)
        #expect(abs(step.lowerBound - 2) < 0.02 && abs(step.upperBound - 3) < 0.02)
        let half = try solutions("abs(x) = x")
        #expect(half.values.isEmpty && half.ranges.count == 1)
        #expect(try solutions("x = x").ranges.count == 1)
        #expect(try solutions("sin(x)^2 + cos(x)^2 = 1").ranges.count == 1)
    }

    // MARK: On the graph

    @Test func eachLineCanBeTraced() {
        let tracer = CurveTracer(viewport: GraphViewport(), size: viewSize)
        // The lines are at 220 and 580.
        for (position, x) in [(220.0, -3.0), (580, 3)] {
            let start = CGPoint(x: position + 6, y: 300), end = CGPoint(x: 400, y: 180)
            #expect(trace("x^2 = 9", from: start, to: end)?.point == SearchPoint(x: x, y: 2))
        }
        #expect(tracer.grab(at: CGPoint(x: 400, y: 300), in: functions("x^2 = 9")) == nil)

        let level = trace("y^2 = 4", from: CGPoint(x: 400, y: 180), to: CGPoint(x: 460, y: 500))
        #expect(level?.point == SearchPoint(x: 1, y: 2))
    }

    @Test func linesCanBeSearched() {
        let points = [SearchPoint(x: -3, y: 1), SearchPoint(x: 3, y: 1)]
        #expect(outcome(.value, functions("x^2 = 9"), input: "1").points == points)
        #expect(outcome(.value, functions("x^2 = -9"), input: "1").message == "No solution in view")
        #expect(outcome(.maximum, functions("x^2 = 9")).message != nil)
        #expect(outcome(.yIntercept, functions("x^2 = 9")).message == "No Y intercept in view")
        #expect(outcome(.yIntercept, functions("y^2 = 9")).points == [
            SearchPoint(x: 0, y: -3), SearchPoint(x: 0, y: 3),
        ])
    }

    @Test func linesIntersectOtherCurves() {
        let points = [SearchPoint(x: -2, y: 4), SearchPoint(x: 2, y: 4)]
        #expect(outcome(.intersection, functions("x^2 = 4", "x^2")).points == points)
        #expect(outcome(.intersection, functions("x^2", "x^2 = 4")).points == points)
        // Out of view
        #expect(outcome(.intersection, functions("x^2 = 9", "x^2")).message == "No intersection in view")
        // Sideways
        #expect(outcome(.intersection, functions("x^2 = 4", "x = y^2")).points.map(\.x) == [2, 2])
        #expect(outcome(.intersection, functions("x^2 = 9", "x = 3")).message != nil)
        // Two equations
        #expect(outcome(.intersection, functions("x^2 = 4", "y^2 = 1")).points.count == 4)
        #expect(outcome(.intersection, functions("x^2 = 9", "2x = 6")).message == "These equations share a line")
        #expect(outcome(.intersection, functions("x^2 = 9", "2x = 4")).message == "No intersection in view")
        #expect(outcome(.intersection, functions("x^2 = 9", "x^2 =")).message == "This function has an error")
    }
}
