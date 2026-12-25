import CoreGraphics
import Foundation
import Testing
@testable import PlumaPlot

/// At 60 points per unit, with (0, 0) at (400, 300), unless zoomed.
struct InequalityTests {
    let size = CGSize(width: 800, height: 600)

    func inequality(_ text: String) throws -> MathInequality {
        guard case .inequality(let inequality) = try MathStatement(parsing: text) else {
            throw MathExpression.ParseError(message: "Not an inequality")
        }
        return inequality
    }

    func contour(_ text: String, zoom: Double = 1) throws -> Contour {
        var viewport = GraphViewport()
        viewport.zoom(by: zoom)
        let inequality = try inequality(text)
        return ContourFinder(
            relation: inequality.boundary, side: inequality.isStrict ? .negative : .zeroOrPositive,
            viewport: viewport, size: size
        ).contour()
    }

    func path(_ contour: Contour) -> CGPath {
        let path = CGMutablePath()
        path.addRects(contour.areas)
        for shape in contour.shapes {
            path.addLines(between: shape)
            path.closeSubpath()
        }
        return path
    }

    /// Without what sticks out of the view.
    func area(_ contour: Contour) -> Double {
        let view = CGRect(origin: .zero, size: size)
        var total = 0.0
        for rect in contour.areas {
            let visible = rect.intersection(view)
            total += visible.width * visible.height
        }
        for shape in contour.shapes {
            for (start, end) in zip(shape, shape.dropFirst() + shape.prefix(1)) {
                total += (start.x * end.y - end.x * start.y) / 2
            }
        }
        return total
    }

    // MARK: Parsing

    @Test(arguments: [
        ("y > x^2", "y", MathInequality.Sign.greater, true), ("y < x", "y", .less, true),
        ("y >= x", "y", .greaterOrEqual, false), ("y ≥ x", "y", .greaterOrEqual, false),
        ("y <= x", "y", .lessOrEqual, false), ("y≤x", "y", .lessOrEqual, false),
        ("x > 3", "x", .greater, true), ("t < 3", "t", .less, true),
    ])
    func signsAreRead(
        text: String, variable: String, sign: MathInequality.Sign, isStrict: Bool
    ) throws {
        let inequality = try inequality(text)
        #expect(inequality.sign == sign && inequality.isStrict == isStrict)
        #expect(inequality.left == .variable(variable))
    }

    @Test(arguments: [
        ("0 < x < 3", "Use only one inequality sign"),
        ("y > x = 3", "Use only one inequality sign"),
        ("x^2 + t^2 < 9", "Use only x and y, not x and t"),
        ("3 < 5", "An inequality needs a variable, like x"),
        ("y >", "This function is incomplete"),
        ("> 3", "This function is incomplete"),
    ])
    func mistakesAreExplained(text: String, message: String) {
        #expect(throws: MathExpression.ParseError(message: message)) {
            try MathStatement(parsing: text)
        }
    }

    // MARK: Shading

    typealias Condition = @Sendable (Double, Double) -> Bool

    nonisolated static let conditions: [(String, Condition)] = [
        ("y > x^2", { x, y in y > x * x }),
        ("x^2 < y", { x, y in y > x * x }),
        ("y <= x^2", { x, y in y <= x * x }),
        ("x^2 + y^2 < 9", { x, y in x * x + y * y < 9 }),
        ("x^2 + y^2 >= 9", { x, y in x * x + y * y >= 9 }),
        ("x > 3", { x, _ in x > 3 }),
        ("x^2 < 9", { x, _ in x * x < 9 }),
        ("y < 2", { _, y in y < 2 }),
        ("xy > 1", { x, y in x * y > 1 }),
        ("abs(x) + abs(y) < 3", { x, y in abs(x) + abs(y) < 3 }),
        // Poles, jumps and undefined places
        ("y > 1/x", { x, y in y > 1 / x }),
        ("1/x > 0", { x, _ in x > 0 }),
        ("y > floor(x)", { x, y in y > x.rounded(.down) }),
        ("y > sqrt(x)", { x, y in x >= 0 && y > x.squareRoot() }),
        ("y < ln(x)", { x, y in x > 0 && y < log(x) }),
        ("sin(x) > cos(y)", { x, y in sin(x) > cos(y) }),
        // Always, or almost
        ("x^2 + y^2 >= 0", { _, _ in true }),
        ("(x - y)^2 > 0", { _, _ in true }),
        ("floor(x) >= floor(y)", { x, y in x.rounded(.down) >= y.rounded(.down) }),
        ("floor(x) > floor(y)", { x, y in x.rounded(.down) > y.rounded(.down) }),
    ]

    /// Compares every place on a grid with the inequality itself.
    @Test(arguments: conditions)
    func exactlyTheTruePartIsShaded(text: String, isTrue: Condition) throws {
        let contour = try contour(text)
        let path = path(contour)
        let scale = 60.0
        for column in 0..<53 {
            for row in 0..<41 {
                let point = CGPoint(x: Double(column) * 15 + 4.7, y: Double(row) * 14.6 + 3.1)
                let x = (point.x - 400) / scale, y = (300 - point.y) / scale
                // Right at the edge, either is fine.
                let nearby = [(-0.015, 0.0), (0.015, 0), (0, -0.015), (0, 0.015)]
                    .map { isTrue(x + $0, y + $1) }
                guard Set(nearby).count == 1 else { continue }
                #expect(path.contains(point) == isTrue(x, y), "(\(x), \(y))")
            }
        }
    }

    /// Overlaps would show up as well as holes.
    @Test func circlesHaveTheRightArea() throws {
        let circle = Double.pi * 180 * 180
        #expect(abs(area(try contour("x^2 + y^2 < 9")) - circle) < 30)
    }

    @Test func tinyAreasAreFound() throws {
        for zoom in [0.01, 0.001, 0.0001] {
            #expect(!(try contour("x^2 + y^2 < 9", zoom: zoom).isEmpty))
        }
        // Only true in one point, or nowhere
        let point = try contour("x^2 + y^2 <= 0")
        #expect(point.dots.count == 1 && point.shapes.isEmpty && point.areas.isEmpty)
        #expect(try contour("x^2 + y^2 < 0").isEmpty)
        #expect(try contour("x^2 < -1").isEmpty)
        // Everywhere but in one point
        #expect(try contour("x^2 + y^2 > 0").dots.isEmpty)
    }

    /// The values are too large for the computer there, but still larger.
    @Test func infiniteValuesCount() throws {
        #expect(path(try contour("y < e^(x^2)", zoom: 0.1)).contains(CGPoint(x: 790, y: 100)))
    }

    // MARK: Boundary

    /// Dashes would start over at each gap.
    @Test func boundariesAreJoined() throws {
        #expect(try contour("x^2 + y^2 < 9").outlines.count == 1)
        #expect(try contour("y > x^2").outlines.count == 1)
        #expect(try contour("x^2 < 9").outlines.count == 2)
        #expect(try contour("abs(x) + abs(y) < 3").outlines.count == 1)
        let circle = try #require(try contour("x^2 + y^2 < 9").outlines.first)
        let length = zip(circle, circle.dropFirst())
            .map { hypot($1.x - $0.x, $1.y - $0.y) }.reduce(0, +)
        #expect(abs(length - 2 * .pi * 180) < 5)
    }

    /// The curve is vertical where it ends, at (0, -3).
    @Test func boundariesReachTheirEnd() throws {
        let contour = try contour("y <= sqrt(x) - 3")
        #expect(contour.outlines.count == 1)
        let ends = contour.outlines.flatMap { [$0.first!, $0.last!] }
        #expect(ends.contains { hypot($0.x - 400, $0.y - 480) < 1.5 })
    }

    /// The half without values shouldn't make the rest be drawn roughly.
    @Test func undefinedPartsDoNotCountAsDense() throws {
        #expect(try contour("y > sqrt(x)").outlines.count == 1)
        #expect(try contour("y < ln(x)").outlines.count == 1)
    }

    // MARK: Everything else

    @Test func inequalitiesAreNotTracedOrSearched() {
        var functions = ["y > x^2", "x"].map { text in
            var function = PlottedFunction(colorIndex: 0)
            function.text = text
            return function
        }
        let search = GraphSearch()
        #expect(search.selection(in: functions).first?.id == functions[1].id)
        functions.removeLast()
        #expect(search.needsFunction(in: functions))
        let tracer = CurveTracer(viewport: GraphViewport(), size: size)
        #expect(tracer.grab(at: CGPoint(x: 400, y: 300), in: functions) == nil)
    }
}
