import CoreGraphics
import Foundation
import Testing
@testable import PlumaPlot

/// At 60 points per unit, with (0, 0) at (400, 300).
struct PiecewiseTests {
    let size = CGSize(width: 800, height: 600)

    func end(_ input: Double, _ value: Double, _ isIncluded: Bool) -> PieceEnd {
        PieceEnd(input: input, value: value, isIncluded: isIncluded)
    }

    // MARK: Parsing

    /// All of these are -x below 0 and x^2 from there.
    @Test(arguments: [
        "-x for x < 0, x^2 for x >= 0",
        "f(x) = -x for x < 0, x^2 for x ≥ 0",
        "y = -x if x < 0; x^2 if x >= 0",
        "y = -x {x < 0}, x^2 {x >= 0}",
        "{x < 0: -x, x >= 0: x^2}",
        "y = {x<0: -x, x^2}",
        "-x for 0 > x, x^2 otherwise",
        "-x For x<0, x^2 else",
        "-x for x < 0, x^2",
    ])
    func partsAreRead(text: String) throws {
        let function = try MathExpression(parsing: text)
        #expect(function.value(at: -3) == 3)
        #expect(function.value(at: 0) == 0)
        #expect(function.value(at: 3) == 9)
        #expect(function.ends.isEmpty)
    }

    @Test(arguments: [
        ("x^2 for 0 < x < 3", [0.0, 3, -1], 2.0, 4.0),
        ("x^2 {0 < x < 3}", [0, 3, 4], 1, 1),
        ("y = x^2 for x > 1", [1, 0], 2, 4),
        ("f(t) = 2t for t <= 1", [1.01], 1, 2),
        ("5 for x = 2", [1.99, 2.01], 2, 5),
        ("x for x^2 < 4", [2, -2], 1, 1),
        ("sin(x) for 0 <= x <= pi/2", [-0.1, 1.6], 0, 0),
    ])
    func undefinedOutside(
        text: String, outside: [Double], inside: Double, value: Double
    ) throws {
        let function = try MathExpression(parsing: text)
        #expect(outside.allSatisfy { function.value(at: $0).isNaN })
        #expect(function.value(at: inside) == value)
    }

    @Test func firstTruePartCounts() throws {
        let function = try MathExpression(parsing: "1 for x < 0, 2 for x < 5, 3")
        #expect([-1, 0, 4, 5].map(function.value(at:)) == [1, 2, 2, 3])
    }

    @Test func sidewaysAndPolarFunctionsCanHaveParts() throws {
        #expect(try MathExpression(parsing: "x = y^2 for 0 < y < 2").inputAxis == .vertical)
        guard case .polar(let polar) = try MathStatement(parsing: "r = θ for -pi <= θ <= pi") else {
            Issue.record("Not polar")
            return
        }
        #expect(polar.inputs.lowerBound == -Double.pi)
        #expect(polar.radius(at: 1) == 1 && polar.radius(at: 4).isNaN)
        #expect(polar.ends.count == 2)
    }

    @Test(arguments: [
        ("x^2 for", "This function is incomplete"),
        ("x^2 for 3", "Write conditions like x < 3"),
        ("x^2 for x <", "This function is incomplete"),
        ("x^2 {x < 3", "Missing “}”"),
        ("{x < 3: x^2", "Missing “}”"),
        ("{x < 3 x^2}", "Unexpected “}”"),
        ("{x < 3", "Missing “:” after the condition"),
        ("x, x^2 for x < 3", "Only the last part can go without a condition"),
        ("x^2 for x < 3,", "This function is incomplete"),
        ("x^2 for t < 3", "Use one variable, not x and t"),
        ("y = x^2 for y < 3", "“y” can’t be defined using itself"),
        ("y > x^2 for x < 3", "Only functions can have conditions"),
        ("x^2 + y^2 = 9 for x < 3", "Only functions can have conditions"),
        ("x^2 = 9 {x > 0}", "Only functions can have conditions"),
    ])
    func mistakesAreExplained(text: String, message: String) {
        #expect(throws: MathExpression.ParseError(message: message)) {
            try MathStatement(parsing: text)
        }
    }

    // MARK: Ends

    @Test func endsShowWhatIsIncluded() throws {
        func ends(_ text: String) throws -> [PieceEnd] { try MathExpression(parsing: text).ends }
        #expect(try ends("x^2 for 0 <= x < 3") == [end(0, 0, true), end(3, 9, false)])
        // A jump has both, and one where the parts meet none
        #expect(try ends("1 for x < 0, 2 for x >= 0") == [end(0, 1, false), end(0, 2, true)])
        #expect(try ends("x for x < 1, x^2 for x >= 1").isEmpty)
        // A hole, and a hole with a point elsewhere
        #expect(try ends("x for x < 1, x for x > 1") == [end(1, 1, false)])
        #expect(try ends("5 for x = 2, x^2 otherwise") == [end(2, 4, false), end(2, 5, true)])
        // None where a part has no value
        #expect(try ends("1/x for x > 0").isEmpty)
        #expect(try ends("x^2").isEmpty)
        #expect(try ends("sqrt(x) for x <= 4") == [end(4, 2, true)])
    }

    // MARK: Drawing and tracing

    @Test func jumpsAreNotJoined() throws {
        let segments = CurveSampler(viewport: GraphViewport(), size: size)
            .segments(for: try MathExpression(parsing: "1 for x < 0.123, 2 for x < 3.21"))
        #expect(segments.count == 2)
        let ends = try segments.map { try #require($0.last) }
        #expect(abs(ends[0].x - (400 + 60 * 0.123)) < 0.001 && ends[0].y == 240)
        #expect(abs(ends[1].x - (400 + 60 * 3.21)) < 0.001 && ends[1].y == 180)
    }

    @Test func polarPartsAreDrawn() throws {
        guard case .polar(let polar) = try MathStatement(parsing: "r = 2 for 0 <= θ <= pi") else {
            Issue.record("Not polar")
            return
        }
        let points = ParametricSampler(viewport: GraphViewport(), size: size).lines(for: polar)
            .joined().map(\.point)
        // The upper half
        #expect(points.allSatisfy { $0.y < 300.001 })
        #expect(abs(points.map(\.x).min()! - 280) < 0.01 && abs(points.map(\.x).max()! - 520) < 0.01)
    }

    // MARK: Search

    func outcome(_ kind: GraphSearch.Kind, _ texts: String..., at input: String = "") -> SearchOutcome {
        let functions = texts.map { text in
            var function = PlottedFunction(colorIndex: 0)
            function.text = text
            return function
        }
        var search = GraphSearch(kind: kind)
        search.inputText = input
        return search.outcome(in: functions, viewport: GraphViewport(), size: size)
    }

    @Test func searchesWork() throws {
        let text = "x^2 for -1 <= x <= 2"
        #expect(outcome(.value, text, at: "2").points == [SearchPoint(x: 2, y: 4)])
        #expect(outcome(.value, text, at: "2.1").message == "Undefined here")
        let maximum = try #require(outcome(.maximum, text).points.first)
        #expect(abs(maximum.x - 2) < 1e-6 && abs(maximum.y - 4) < 1e-6)
        let minimum = try #require(outcome(.minimum, text).points.first)
        #expect(abs(minimum.x) < 1e-6 && abs(minimum.y) < 1e-6)
        // Only the crossing inside of the range
        let crossings = outcome(.intersection, "x^2 for x > 0", "1").points
        #expect(crossings.count == 1 && abs(crossings[0].x - 1) < 1e-9)
        #expect(outcome(.yIntercept, "1 for x < 0, 2 for x >= 0").points == [SearchPoint(x: 0, y: 2)])
    }

    // MARK: Typesetting

    @Test func partsAreStacked() throws {
        func box(_ text: String) throws -> MathBox {
            MathTypesetter.box(for: try MathExpression(parsing: text).formula, fontSize: 100)
        }
        let one = try box("x for x < 1"), two = try box("x for x < 1, 2 for x > 1")
        let three = try box("x for x < 1, 2 for x > 1, 3")
        #expect(two.ascent + two.descent > 1.8 * (one.ascent + one.descent))
        #expect(three.ascent + three.descent > two.ascent + two.descent + 80)
        for box in [one, two, three] {
            let ink = box.path.boundingBoxOfPath
            #expect(ink.minX > -15 && ink.maxX < box.width + 1)
            #expect(ink.maxY < box.ascent + 1 && ink.minY > -box.descent - 1)
        }
    }
}
