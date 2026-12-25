import CoreGraphics
import Foundation
import Testing
@testable import PlumaPlot

/// The default viewport shows x from about -6.7 to 6.7 and y from -5 to 5.
struct CurveAnalyzerTests {
    let size = CGSize(width: 800, height: 600)

    func analyzer(scale: Double = 60, center: CGPoint = .zero) -> CurveAnalyzer {
        var viewport = GraphViewport()
        viewport.zoom(by: scale / viewport.scale)
        viewport.center(on: center)
        return CurveAnalyzer(viewport: viewport, size: size)
    }

    func maxima(_ text: String, scale: Double = 60, center: CGPoint = .zero) throws -> SearchOutcome {
        try analyzer(scale: scale, center: center).extrema(.maximum, of: MathExpression(parsing: text))
    }

    func minima(_ text: String, scale: Double = 60, center: CGPoint = .zero) throws -> SearchOutcome {
        try analyzer(scale: scale, center: center).extrema(.minimum, of: MathExpression(parsing: text))
    }

    func intersections(_ first: String, _ second: String, scale: Double = 60) throws -> SearchOutcome {
        try analyzer(scale: scale)
            .intersections(of: MathExpression(parsing: first), and: MathExpression(parsing: second))
    }

    func expect(
        _ outcome: SearchOutcome, _ expected: [(Double, Double)], within tolerance: Double = 1e-6,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let isMatch = outcome.points.count == expected.count
            && zip(outcome.points, expected).allSatisfy {
                abs($0.x - $1.0) <= tolerance && abs($0.y - $1.1) <= tolerance
            }
        #expect(isMatch, "\(outcome) isn't \(expected)", sourceLocation: sourceLocation)
    }

    // MARK: Value at

    @Test func valueAtAPoint() throws {
        try expect(analyzer().value(of: MathExpression(parsing: "x^2 + 1"), at: 30), [(30, 901)])
        try expect(analyzer().value(of: MathExpression(parsing: "x = y^2"), at: 3), [(9, 3)])
        let undefined = try analyzer().value(of: MathExpression(parsing: "1/x"), at: 0)
        #expect(undefined == SearchOutcome(message: "Undefined here"))
    }

    @Test func constantsParse() throws {
        #expect(try MathExpression.constant(parsing: "pi/2") == .pi / 2)
        #expect(try MathExpression.constant(parsing: "-1.5") == -1.5)
        for text in ["x", "2x", "sin(t)", "a = 3", "", "1 +"] {
            #expect(throws: MathExpression.ParseError.self) {
                try MathExpression.constant(parsing: text)
            }
        }
    }

    // MARK: Max and min

    @Test func findsPeaksAndValleys() throws {
        let cubic = "x^3 - 3x"
        try expect(maxima(cubic), [(-1, 2)], within: 0)
        #expect(try maxima(cubic).message == "Goes higher at the edge of the view")
        try expect(minima(cubic), [(1, -2)], within: 0)
        #expect(try minima(cubic).message == "Goes lower at the edge of the view")
        try expect(minima("(x - 0.3)^2 + 1"), [(0.3, 1)], within: 0)
        #expect(try minima("x^2").message == nil)
        try expect(minima("x^8 + 1"), [(0, 1)])
        try expect(minima("abs(x - 2)"), [(2, 0)])
    }

    @Test func reportsEveryTiedPeak() throws {
        try expect(maxima("sin(x)"), [(-1.5 * .pi, 1), (0.5 * .pi, 1)])
        #expect(try maxima("sin(x)").message == nil)
        // Only the highest one counts.
        try expect(maxima("sin(x) + x/100", center: CGPoint(x: 3 * Double.pi, y: 0)).ys, [1.141422])
    }

    func expect(_ values: [Double], _ expected: [Double], sourceLocation: SourceLocation = #_sourceLocation) {
        let isMatch = values.count == expected.count
            && zip(values, expected).allSatisfy { abs($0 - $1) < 1e-4 }
        #expect(isMatch, "\(values) isn't \(expected)", sourceLocation: sourceLocation)
    }

    @Test(arguments: ["x", "x^2", "exp(x)"])
    func risingCurvesHaveNoPeak(text: String) throws {
        let outcome = try maxima(text)
        #expect(outcome.points.isEmpty)
        #expect(outcome.message == "No maximum in view. Goes higher at the edge")
    }

    /// The scales put the finite values computed next to a pole on screen.
    @Test(arguments: [60, 5, 0.5, 0.01, 1e-4])
    func polesAndJumpsAreNotExtrema(scale: Double) throws {
        for text in ["1/x^2", "-ln(abs(x))", "-ln(x)", "1/x", "x - floor(x)"] {
            #expect(try maxima(text, scale: scale).points.isEmpty, "\(text)")
        }
        for text in ["-1/x^2", "ln(abs(x))", "ln(x)", "1/x", "x - floor(x)"] {
            #expect(try minima(text, scale: scale).points.isEmpty, "\(text)")
        }
    }

    @Test func theEndOfACurveCanBeItsExtremum() throws {
        try expect(minima("sqrt(x)"), [(0, 0)], within: 0)
        try expect(minima("sqrt(4 - x^2)"), [(-2, 0), (2, 0)])
        try expect(minima("sqrt(2 - x^2)"), [(-sqrt(2), 0), (sqrt(2), 0)])
        #expect(try minima("sqrt(2 - x^2)").points.allSatisfy { $0.y == 0 && $0.note == nil })
        try expect(maxima("sqrt(4 - x^2)"), [(0, 2)])
    }

    @Test func aPeakOnAnUndefinedPointIsLabeled() throws {
        let outcome = try maxima("sin(x)/x")
        try expect(maxima("sin(x)/x"), [(0, 1)])
        #expect(outcome.points.first?.note == "Not defined exactly here")
    }

    @Test func flatCurves() throws {
        #expect(try maxima("y = 3") == SearchOutcome(message: "Flat at y = 3"))
        #expect(try minima("x = 2") == SearchOutcome(message: "Flat at x = 2"))
        let stretch = try minima("abs(x + 1) + abs(x - 1)")
        #expect(stretch.points.map(\.y) == [2])
        #expect(stretch.points.first?.note == "One point of a flat stretch")
        #expect(try maxima("sin(x)^2 + cos(x)^2").points.isEmpty)
    }

    /// The curve drops on both sides of the step, although it does so by jumping.
    @Test func flatStepsCount() throws {
        let stairs = "1/(floor(x)^3 sin(floor(x))^2)"
        let step = try maxima(stairs, center: CGPoint(x: 355, y: 23))
        try expect(maxima(stairs, center: CGPoint(x: 355, y: 23)), [(355, 24.598181)])
        #expect(step.points.first?.note == "One point of a flat stretch")

        #expect(try maxima("round(2sin(x))").points.map(\.y) == [2, 2])
        #expect(try minima("round(2sin(x))").points.map(\.y) == [-2, -2])
        // Steps only a few samples wide.
        #expect(try maxima("round(2sin(x))", scale: 2).points.allSatisfy { $0.y == 2 })
        #expect(try !maxima("round(2sin(x))", scale: 2).points.isEmpty)
        // Stairs that keep rising have no highest step.
        #expect(try maxima("floor(x)").points.isEmpty)
    }

    // MARK: Max and min in a range

    func extrema(_ extremum: Extremum, _ text: String, in range: ClosedRange<Double>) throws -> SearchOutcome {
        try analyzer().extrema(extremum, of: MathExpression(parsing: text), in: range)
    }

    @Test func aRangeIncludesItsEnds() throws {
        try expect(extrema(.maximum, "x^2", in: 0...3), [(3, 9)], within: 0)
        try expect(extrema(.minimum, "x^2", in: 1...3), [(1, 1)], within: 0)
        try expect(extrema(.maximum, "x^2", in: -3...3), [(-3, 9), (3, 9)], within: 0)
        try expect(extrema(.maximum, "x", in: 0...(Double.pi / 3)), [(.pi / 3, .pi / 3)])
        #expect(try extrema(.maximum, "x", in: 0...(Double.pi / 3)).points.first?.note == nil)
        // The value at the very end differs from those next to it.
        try expect(extrema(.maximum, "floor(x)", in: 0...3), [(3, 3)], within: 0)
        try expect(extrema(.minimum, "ceil(x)", in: 0...3), [(0, 0)], within: 0)
        try expect(extrema(.maximum, "ceil(x)", in: 0...3).ys, [3])
    }

    @Test func aRangeCanBeOutsideTheView() throws {
        try expect(extrema(.maximum, "100 - (x - 50)^2", in: 0...100), [(50, 100)], within: 0)
        try expect(extrema(.maximum, "x*sin(x)", in: 0...20), [(20, 18.258905)])
        try expect(extrema(.maximum, "1/(floor(x)^3 sin(floor(x))^2)", in: 1...1000), [(355, 24.598181)])
        try expect(extrema(.minimum, "sqrt(2 - x^2)", in: -5...5), [(-sqrt(2), 0), (sqrt(2), 0)])
        try expect(extrema(.minimum, "x = y^2", in: 2...5), [(4, 2)], within: 0)
    }

    /// A lower peak isn't the maximum of the range.
    @Test func polesInARangeLeaveNoExtremum() throws {
        let none = SearchOutcome(message: "No maximum found. Goes higher at a break")
        for text in ["1/x", "1/x^2", "tan(x)", "-ln(abs(x))", "x - floor(x)"] {
            #expect(try extrema(.maximum, text, in: -3.5...3.5) == none, "\(text)")
        }
        #expect(try extrema(.minimum, "ln(x)", in: 0...3)
            == SearchOutcome(message: "No minimum found. Goes lower at a break"))
    }

    @Test func aGentleValleyIsNotAFlatStretch() throws {
        let outcome = try extrema(.minimum, "x^8 + 1", in: -1...1)
        #expect(outcome.points == [SearchPoint(x: 0, y: 1)])
    }

    static let oscillationMessage = "The function oscillates too rapidly to search this range "
        + "reliably. Some extrema may be missing. Try a narrower range."

    /// Some of these repeat in step with the samples at one of the widths.
    @Test(arguments: [
        "sin(x)", "x*sin(x)", "x + 100sin(x)", "x - floor(x)", "(-1)^floor(x)",
        "abs(x/2 - round(x/2))", "sin(x)^1000",
    ], [1_000_000, 1_234_567.8])
    func rangesTooWideToCheckSaySo(text: String, end: Double) throws {
        for extremum in [Extremum.maximum, .minimum] {
            #expect(try extrema(extremum, text, in: 0...end).message == Self.oscillationMessage)
        }
    }

    @Test func oscillationInPartOfARangeCounts() throws {
        #expect(try extrema(.maximum, "sin(1/x)", in: 0...1).message == Self.oscillationMessage)
        // Unless it is nowhere near the maximum.
        #expect(try extrema(.maximum, "x*sin(1/x)", in: 0...1).message == nil)
    }

    @Test func wideRangesAreFineWithoutOscillation() throws {
        for text in [
            "x^2", "x^5 - 3x^3", "exp(-x^2)", "1/x", "ln(x)", "floor(x)", "sqrt(x)", "abs(x - 7)",
            "x + sin(x)", "1/(x - 5)^2", "3",
        ] {
            for end in [1_000_000, 1_234_567.8] {
                for extremum in [Extremum.maximum, .minimum] {
                    let message = try extrema(extremum, text, in: 0...end).message
                    #expect(message != Self.oscillationMessage, "\(text)")
                }
            }
        }
        for text in ["sin(x)", "floor(x)", "x^3", "tan(x)", "1/(floor(x)^3 sin(floor(x))^2)"] {
            let message = try extrema(.maximum, text, in: 1...1000).message
            #expect(message != Self.oscillationMessage, "\(text)")
        }
    }

    @Test func wideRangesStillFindTheHighestPeaks() throws {
        // The last peak before the end, where cos(x) = -0.01 and tan(x) = -x.
        let sum = try extrema(.maximum, "x + 100sin(x)", in: 0...1_000_000)
        #expect(abs((sum.points.first?.x ?? 0) - 999_995.6552) < 0.001, "\(sum)")
        let product = try extrema(.maximum, "x*sin(x)", in: 0...1_000_000)
        #expect(abs((product.points.first?.x ?? 0) - 999_995.6452) < 0.001, "\(product)")
        let small = try extrema(.maximum, "x + 5sin(x)", in: 0...1_000_000)
        #expect((small.points.first?.y ?? 0) > 1_000_000.7, "\(small)")
        let wave = try extrema(.maximum, "abs(x/2 - round(x/2))", in: 0...1_000_000)
        #expect(wave.points.first?.y == 0.5)
    }

    @Test func breaksNextToTheEndOfARangeAreNoExtrema() throws {
        let message = "No maximum found. Goes higher at a break"
        #expect(try extrema(.maximum, "x - floor(x)", in: 0...3.00001) == SearchOutcome(message: message))
        #expect(try extrema(.maximum, "x - floor(x)", in: 0.99999...3.5) == SearchOutcome(message: message))
    }

    @Test func everyResultInARangeIsListed() throws {
        let outcome = try extrema(.maximum, "sin(x)", in: 0...100_000)
        #expect(outcome.points.count == 15916)
        #expect(outcome.message == nil)
    }

    @Test func rangesWithoutAnythingToFind() throws {
        #expect(try extrema(.maximum, "sqrt(x)", in: -3...(-1))
            == SearchOutcome(message: "Undefined in this range"))
        #expect(try extrema(.maximum, "3", in: 0...1) == SearchOutcome(message: "Flat at y = 3"))
    }

    static let viewOscillationMessage = "The function oscillates too rapidly to search this view "
        + "reliably. Some extrema may be missing. Try zooming in."
    static let crossingOscillationMessage = "These curves oscillate too rapidly to search this view "
        + "reliably. Some intersections may be missing. Try zooming in."

    /// The samples are 5 apart, so `cos(2pi x)` has the same value at each of them.
    @Test(arguments: ["sin(x)", "100sin(x)", "x + 100sin(x)", "cos(2pi x)", "x = sin(y)"])
    func viewsTooWideToCheckSaySo(text: String) throws {
        #expect(try maxima(text, scale: 0.1).message == Self.viewOscillationMessage)
        #expect(try minima(text, scale: 0.1).message == Self.viewOscillationMessage)
    }

    @Test func viewsWithoutRapidOscillationDoNotWarn() throws {
        for text in [
            "sin(x)", "tan(x)", "x^2", "1/x", "floor(x)", "x - floor(x)", "(-1)^floor(x)", "exp(-x^2)",
            "x*sin(x)", "sqrt(x)", "3", "x = y^3 - 3y",
        ] {
            for scale in [1000.0, 60, 2] {
                #expect(try maxima(text, scale: scale).message != Self.viewOscillationMessage, "\(text)")
                #expect(try minima(text, scale: scale).message != Self.viewOscillationMessage, "\(text)")
            }
        }
        // Only the tiny waves around zero are too rapid.
        #expect(try maxima("x*sin(1/x)").message == "Goes higher at the edge of the view")
        for text in ["x^2", "1/x", "floor(x)", "exp(-x^2)", "sqrt(x)", "abs(x)", "ln(x)", "x^3 - x"] {
            for scale in [0.1, 0.001] {
                #expect(try maxima(text, scale: scale).message != Self.viewOscillationMessage, "\(text)")
                #expect(try minima(text, scale: scale).message != Self.viewOscillationMessage, "\(text)")
            }
        }
    }

    @Test func intersectionsInViewsTooWideToCheckSaySo() throws {
        for (first, second) in [
            ("sin(x)", "0"), ("sin(x)", "cos(x)"), ("x = sin(y)", "x = 0.5"), ("tan(x)", "x"),
            ("sin(x)", "x = 1000y"),
        ] {
            let outcome = try intersections(first, second, scale: 0.1)
            #expect(outcome.message == Self.crossingOscillationMessage, "\(first), \(second)")
            #expect(!outcome.points.isEmpty)
            #expect(try intersections(first, second).message == nil)
        }
        // They oscillate far away from each other.
        #expect(try intersections("sin(x)", "100", scale: 0.1).message == "No intersection in view")
        // Following the line, the wave seems rapid. Following the wave, everything is found.
        #expect(try intersections("sin(x)", "x = 1000y").message == nil)
        #expect(try intersections("x^2", "x + 2", scale: 0.1).message == nil)
    }

    @Test func peaksOutsideTheViewAreNotReported() throws {
        #expect(try maxima("100 - x^2") == SearchOutcome(message: "This curve isn’t in view"))
        #expect(try maxima("10 - x^2") ==
            SearchOutcome(message: "No maximum in view. Goes higher at the edge"))
        #expect(try maxima("sqrt(-1 - x^2)") == SearchOutcome(message: "This curve isn’t in view"))
    }

    @Test func sidewaysExtremaRunAlongX() throws {
        try expect(minima("x = y^2 - 3"), [(-3, 0)])
        #expect(try maxima("x = y^3 - 3y").message == "Goes further right at the edge of the view")
    }

    @Test func everyResultIsListed() throws {
        // 1600 wide, with a peak every 2π.
        let peaks = try maxima("sin(x)", scale: 0.5)
        #expect(peaks.points.count == 255)
        #expect(peaks.message == nil)
        let crossings = try intersections("sin(x)", "0", scale: 0.5)
        #expect(crossings.points.count == 509)
        #expect(crossings.message == nil)
    }

    // MARK: Y intercept

    @Test func yIntercepts() throws {
        let analyzer = analyzer()
        try expect(analyzer.yIntercepts(of: MathExpression(parsing: "x^2 - 50")), [(0, -50)])
        #expect(try analyzer.yIntercepts(of: MathExpression(parsing: "1/x")) ==
            SearchOutcome(message: "No Y intercept. Undefined at x = 0"))
        try expect(analyzer.yIntercepts(of: MathExpression(parsing: "x = y^2 - 4")), [(0, -2), (0, 2)])
        // Out of view, and touching the axis without crossing it.
        try expect(analyzer.yIntercepts(of: MathExpression(parsing: "x = y^2 - 400")), [(0, -20), (0, 20)])
        try expect(analyzer.yIntercepts(of: MathExpression(parsing: "x = y^2")), [(0, 0)])
        #expect(try analyzer.yIntercepts(of: MathExpression(parsing: "x = y^2 + 1")) ==
            SearchOutcome(message: "No Y intercept found"))
    }

    // MARK: Intersection

    @Test func findsCrossingsFromLeftToRight() throws {
        try expect(intersections("x^2", "x + 2"), [(-1, 1), (2, 4)])
        try expect(intersections("x^2", "2"), [(-sqrt(2), 2), (sqrt(2), 2)], within: 1e-12)
        try expect(intersections("sin(x)", "0"), [(-2 * .pi, 0), (-.pi, 0), (0, 0), (.pi, 0), (2 * .pi, 0)])
    }

    @Test func touchingCounts() throws {
        try expect(intersections("x^2", "0"), [(0, 0)])
        try expect(intersections("sin(x)", "1"), [(-1.5 * .pi, 1), (0.5 * .pi, 1)])
        try expect(intersections("sqrt(x)", "0"), [(0, 0)])
        try expect(intersections("sqrt(x)", "-x"), [(0, 0)])
        #expect(try intersections("x^2 + 0.00001", "0").points.isEmpty)
    }

    @Test func crossingsCloserThanASampleAreAllFound() throws {
        try expect(intersections("x^2", "0.000001"), [(-0.001, 1e-6), (0.001, 1e-6)], within: 1e-9)
    }

    @Test func polesAndJumpsAreNotCrossings() throws {
        #expect(try intersections("1/x", "0") == SearchOutcome(message: "No intersection in view"))
        #expect(try intersections("floor(x)", "0.5").points.isEmpty)
        try expect(intersections("tan(x)", "x/2").xs, [-4.27478, 0, 4.27478])
    }

    @Test func sidewaysCurvesIntersect() throws {
        try expect(intersections("y = x", "x = y^2"), [(0, 0), (1, 1)])
        try expect(intersections("x = y^2", "x = 4"), [(4, -2), (4, 2)])
        try expect(intersections("x = 2", "x^2"), [(2, 4)])
        // Steep one way, wiggly the other.
        #expect(try intersections("y = 100x", "x = sin(50y)/100").points.count == 31)
    }

    @Test func aCrossingOnAnUndefinedPointIsLabeled() throws {
        for (first, second) in [("(x^2 - 1)/(x - 1)", "2"), ("2", "(x^2 - 1)/(x - 1)")] {
            let outcome = try intersections(first, second)
            expect(outcome, [(1, 2)])
            #expect(outcome.points.first?.note == "Not defined exactly here")
        }
    }

    @Test func formatsCoordinates() {
        let analyzer = analyzer()
        #expect(analyzer.formatted(2) == "2")
        #expect(analyzer.formatted(-sqrt(2)) == "−1.414214")
        #expect(analyzer.formatted(sin(.pi)) == "0")
        #expect(analyzer.formatted(100) == "100")
        #expect(analyzer.formatted(exp(-20)) == "2.06115e−09")
        #expect(self.analyzer(scale: 1e7).formatted(1.00000001) == "1.00000001")
    }

    @Test func overlappingCurves() throws {
        let same = SearchOutcome(message: "These curves are the same in view")
        #expect(try intersections("(x + 1)^2", "x^2 + 2x + 1") == same)
        #expect(try intersections("y = x", "x = y") == same)
        #expect(try intersections("y = 2", "2") == same)
        let partial = SearchOutcome(message: "These curves overlap for part of the view")
        #expect(try intersections("x", "abs(x)") == partial)
        #expect(try intersections("x", "sqrt(x)^2") == partial)
        #expect(try intersections("y = sqrt(x)", "x = y^2") == partial)
    }

    @Test func intersectionsOutsideTheViewAreNotReported() throws {
        #expect(try intersections("x", "20 - x").message == "No intersection in view")
        try expect(intersections("x", "20 - x", scale: 20), [(10, 10)])
    }
}

private extension SearchOutcome {
    var xs: [Double] { points.map(\.x) }
    var ys: [Double] { points.map(\.y) }
}
