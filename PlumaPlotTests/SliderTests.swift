import CoreGraphics
import Foundation
import Testing
@testable import PlumaPlot

struct SliderTests {
    func functions(_ texts: String...) -> [PlottedFunction] {
        var functions: [PlottedFunction] = []
        for text in texts {
            var function = PlottedFunction.next(after: functions)
            function.text = text
            functions.append(function)
        }
        functions.updateParameters()
        return functions
    }

    func slider(_ text: String) throws -> SliderDefinition {
        guard case .slider(let slider) = try MathStatement(parsing: text) else {
            throw MathExpression.ParseError(message: "Not a slider")
        }
        return slider
    }

    // MARK: Parsing

    @Test(arguments: [
        ("a = 2", "a", 2.0, -10.0, 10.0), ("k=-pi/2", "k", -Double.pi / 2, -10, 10),
        ("b = 15", "b", 15, -20, 20), ("b = -350", "b", -350, -500, 500),
        ("c = 100", "c", 100, -100, 100), ("a = 2 for 0 <= a <= 5", "a", 2, 0, 5),
        ("a = 2 {0 < a < 1}", "a", 2, 0, 2), ("t = 0", "t", 0, -10, 10),
    ])
    func slidersAreRead(
        text: String, name: String, value: Double, start: Double, end: Double
    ) throws {
        let slider = try slider(text)
        #expect(slider.name == name && slider.value == value)
        #expect(slider.range == start...end)
    }

    @Test(arguments: ["y = 3", "x = 3", "r = 2", "a = 2x", "a(x) = 2", "speed = 3", "A = (2, 3)"])
    func otherRowsStayOnTheGraph(text: String) throws {
        #expect(throws: MathExpression.ParseError.self) { try slider(text) }
        #expect(functions(text)[0].statement != nil)
    }

    @Test(arguments: [
        ("a = 1/0", "A slider needs a number, like a = 2"),
        ("a = 2 for a > 0", "Write the range like 0 <= a <= 5"),
        ("e = 2", "“e” already has a meaning"),
    ])
    func mistakesAreExplained(text: String, message: String) {
        #expect(throws: MathExpression.ParseError(message: message)) {
            try MathStatement(parsing: text)
        }
    }

    // MARK: Values

    @Test func functionsUseTheValues() throws {
        var rows = functions("y = ax^2 + b", "a = 2", "b = -1")
        #expect(rows[0].expression?.value(at: 3) == 17)
        rows[1].text = "a = 3"
        rows.updateParameters()
        #expect(rows[0].expression?.value(at: 3) == 26)
        rows.remove(at: 2)
        rows.updateParameters()
        #expect(rows[0].statement == nil && rows[0].missingParameters == ["b"])
    }

    @Test func allKindsOfGraphsUseTheValues() throws {
        let rows = functions(
            "a = 2", "x^2 + y^2 = a^2", "y > a x", "r = a cos(θ)", "(a cos(t), sin(t))", "(a, 1)",
            "x for x < a", "f(a) = a^2"
        )
        guard case .relation = rows[1].statement, case .inequality = rows[2].statement,
              case .polar(let polar) = rows[3].statement,
              case .parametric(let curve) = rows[4].statement,
              case .points(let list) = rows[5].statement else {
            Issue.record("Read as something else")
            return
        }
        #expect(polar.radius(at: 0) == 2 && curve.point(at: 0).x == 2)
        #expect(list.points == [CGPoint(x: 2, y: 1)])
        #expect(rows[6].expression?.value(at: 1) == 1)
        #expect(rows[6].expression?.value(at: 3).isFinite == false)
        // A parameter of its own.
        #expect(rows[7].expression?.value(at: 5) == 25)
    }

    @Test func firstOfTwoCounts() {
        var rows = functions("a = 1", "a = 5", "a x")
        #expect(rows[1].errorMessage == "“a” already has a slider")
        #expect(rows[2].expression?.value(at: 1) == 1)
        rows.remove(at: 0)
        rows.updateParameters()
        #expect(rows[0].errorMessage == nil)
        #expect(rows[1].expression?.value(at: 1) == 5)
    }

    @Test func changedValuesAreNotEqual() {
        let first = functions("x^2 + y^2 = a", "a = 1")[0].statement
        let second = functions("x^2 + y^2 = a", "a = 2")[0].statement
        guard case .relation(let one) = first, case .relation(let two) = second else {
            Issue.record("Not relations")
            return
        }
        // Or else the graph would keep the old curve.
        #expect(one != two)
    }

    // MARK: Adding

    @Test(arguments: [
        ("y = ax^2 + bx + c", ["a", "b", "c"]), ("m*x + b", ["m", "b"]), ("a sin(kx)", ["a", "k"]),
        ("(x - h)^2 + y^2 = 4", ["h"]), ("y < a x", ["a"]), ("r = a cos(θ)", ["a"]),
        ("(a cos(t), b sin(t))", ["a", "b"]), ("(a, b)", ["a", "b"]), ("f(x) = a x", ["a"]),
        ("x for x < a", ["a"]),
    ])
    func missingSlidersAreOffered(text: String, names: [String]) throws {
        var rows = functions(text, "x")
        #expect(rows[0].missingParameters == names)
        #expect(rows[0].errorMessage?.hasPrefix("No value for ") == true)
        let change = try #require(rows.addingMissingSliders(for: rows[0].id))
        _ = rows.apply(change)
        #expect(rows.map(\.text) == [text] + names.map { "\($0) = 1" } + ["x"])
        #expect(rows.allSatisfy { $0.errorMessage == nil && $0.statement != nil })
    }

    @Test(arguments: ["sn(x)", "f(x)", "x +", "x + r", "abx", "a x +", "y = (a x"])
    func otherMistakesGetNoOffer(text: String) {
        let row = functions(text)[0]
        #expect(row.missingParameters.isEmpty && row.errorMessage != nil)
    }

    // MARK: Dragging

    @Test(arguments: [
        ("a = 2", 3.14159, "a = 3.1"), ("a=2", -0.04, "a= 0"), ("a = 2", 99, "a = 10"),
        ("a = pi", 4, "a = 4"), ("a = 2 for 0 <= a <= 5", 1.234, "a = 1.23 for 0 <= a <= 5"),
        ("a = 2 {0 <= a <= e}", 9, "a = 2.71 {0 <= a <= e}"),
        ("a = 5 for 1 <= a <= 5000", 1234.5, "a = 1230 for 1 <= a <= 5000"),
    ])
    func draggingChangesTheText(text: String, value: Double, expected: String) throws {
        let range = try slider(text).range
        let changed = SliderDefinition.text(text, withValue: value, in: range)
        #expect(changed == expected)
        #expect(try slider(changed).name == "a")
    }

    // MARK: Search

    @Test func slidersAreNotSearched() {
        var rows = functions("a = 2", "a x")
        var search = GraphSearch(kind: .value)
        search.inputText = "3"
        let size = CGSize(width: 800, height: 600)
        #expect(search.outcome(in: rows, viewport: GraphViewport(), size: size).points
            == [SearchPoint(x: 3, y: 6)])
        search.kind = .maximum
        search.usesRange = true
        (search.rangeStart, search.rangeEnd) = ("-1", "1")
        rows[1].text = "a - x^2"
        rows.updateParameters()
        search.searchRange(in: rows, viewport: GraphViewport(), size: size)
        #expect(search.hasRangeResults(in: rows))
        rows[0].text = "a = 3"
        rows.updateParameters()
        #expect(!search.hasRangeResults(in: rows))
    }

    @Test func newFunctionsSkipSliderColors() {
        var rows = functions("x", "a = 2")
        rows.append(.next(after: rows))
        #expect(rows[2].colorIndex == 1)
    }

    @Test(arguments: ["a = 2", "a = 1/2 for 0 <= a <= 5"])
    func inkStaysInBox(text: String) throws {
        let box = MathTypesetter.box(for: try MathStatement(parsing: text), fontSize: 100)
        let ink = box.path.boundingBoxOfPath
        #expect(ink.minX > -15 && ink.maxX < box.width + 1)
        #expect(ink.maxY < box.ascent + 1 && ink.minY > -box.descent - 1)
    }
}
