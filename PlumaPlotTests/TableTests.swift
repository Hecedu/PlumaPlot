import CoreGraphics
import Foundation
import Testing
@testable import PlumaPlot

struct TableTests {
    let size = CGSize(width: 800, height: 600)

    func table(_ text: String) -> DataTable {
        var table = DataTable()
        table.setText(text, of: table.rows[0].x.id)
        return table
    }

    func function(_ text: String, showsLine: Bool = false) -> PlottedFunction {
        var function = PlottedFunction.nextTable(after: [])
        function.table = table(text)
        function.table?.showsLine = showsLine
        return function
    }

    func texts(_ table: DataTable) -> [[String]] {
        table.rows.map { [$0.x.text, $0.y.text] }
    }

    // MARK: Cells

    @Test func aBlankRowFollows() {
        var table = DataTable()
        #expect(table.isBlank && table.rows.count == 1)
        let first = table.rows[0]
        table.setText("1", of: first.x.id)
        #expect(texts(table) == [["1", ""], ["", ""]])
        #expect(table.values().points.isEmpty)
        table.setText("2", of: first.y.id)
        #expect(table.values().points == [CGPoint(x: 1, y: 2)])
        #expect(table.cell(below: first.y.id) == table.rows[1].y.id)
        #expect(table.cell(below: table.rows[1].x.id) == nil)

        table.setText("", of: first.x.id)
        table.setText("", of: first.y.id)
        // The one being edited stays.
        #expect(table.rows.map(\.id) == [first.id])
    }

    @Test(arguments: [
        ("1\t2\n3\t4\n", [["1", "2"], ["3", "4"]]), ("1\t2", [["1", "2"]]),
        ("1\n2\n\n4", [["1", ""], ["2", ""], ["", ""], ["4", ""]]),
        ("Year\tPrice\r\n2020\t5\r\n2021\t6", [["2020", "5"], ["2021", "6"]]),
        ("1, 2\n3, 4", [["1", "2"], ["3", "4"]]), ("1\t2\t3\n4", [["1", "2"], ["4", ""]]),
        ("\t5\n1\t6", [["", "5"], ["1", "6"]]),
    ])
    func pastedCellsFillTheTable(text: String, rows: [[String]]) {
        #expect(texts(table(text)) == rows + [["", ""]])
    }

    @Test func aPastedColumnGoesBelowTheCell() {
        var table = table("1\t2\n3\t4")
        for _ in 0..<2 {
            // A text field may report the same change twice.
            table.setText("7\n8\n9", of: table.rows[1].y.id)
            #expect(texts(table) == [["1", "2"], ["3", "7"], ["", "8"], ["", "9"], ["", ""]])
        }
    }

    @Test func longTablesAreCutOff() {
        let text = (1...1200).map { "\($0)\t\($0)" }.joined(separator: "\n")
        var function = function(text)
        #expect(function.points.count == 1000)
        #expect(function.errorMessage == "Tables have up to 1000 rows")
        if let id = function.table?.rows[0].x.id { function.table?.setText("5", of: id) }
        #expect(function.errorMessage == nil)
    }

    @Test(arguments: [
        ("1/2", 0.5), ("-3", -3), ("−3", -3), ("+3", 3), ("pi", .pi), (" 2.5 ", 2.5), (".5", 0.5),
        ("1.5e-3", 0.0015), ("2E4", 20000), ("sqrt(16)", 4),
    ])
    func numbersAreRead(text: String, value: Double) {
        var table = DataTable()
        table.setText(text, of: table.rows[0].x.id)
        table.setText("0", of: table.rows[0].y.id)
        #expect(table.values().points == [CGPoint(x: value, y: 0)])
    }

    @Test(arguments: ["abc", "1.2.3", "x", "1/0", "2 +", "a = 3", "1e999"])
    func otherTextIsMarked(text: String) {
        var function = function("1\t2\n3\t4")
        if let id = function.table?.rows[1].y.id {
            function.table?.setText(text, of: id)
            #expect(function.invalidCells == [id])
        }
        #expect(function.errorMessage == "Enter numbers, like 2 or 1/2")
        #expect(function.points == [CGPoint(x: 1, y: 2)])
    }

    @Test func cellsUseSliders() {
        var rows = [function("1\t2\n3\ta"), PlottedFunction(colorIndex: 1)]
        rows[1].text = "a = 7"
        rows.updateParameters()
        #expect(rows[0].points.last == CGPoint(x: 3, y: 7))
        rows[1].text = "a = 8"
        rows.updateParameters()
        #expect(rows[0].points.last == CGPoint(x: 3, y: 8))
    }

    // MARK: Best-fit line

    @Test func knownDataGivesKnownLine() throws {
        // The first of Anscombe's four data sets.
        let x = [10.0, 8, 13, 9, 11, 14, 6, 4, 12, 7, 5]
        let y = [8.04, 6.95, 7.58, 8.81, 8.33, 9.96, 7.24, 4.26, 10.84, 4.82, 5.68]
        let line = try #require(LineFit(points: zip(x, y).map { CGPoint(x: $0, y: $1) }))
        #expect(abs(line.slope - 0.500_090_909) < 1e-8)
        #expect(abs(line.intercept - 3.000_090_909) < 1e-8)
        #expect(abs((line.determination ?? 0) - 0.666_542_460) < 1e-8)
        #expect(line.text == "y = 0.500091x + 3.00009")
        #expect(line.determinationText == "R² = 0.6665")
    }

    @Test(arguments: [
        ("0\t1\n1\t3\n2\t5", "y = 2x + 1", "R² = 1"), ("1\t1\n2\t2\n7\t7", "y = x", "R² = 1"),
        ("0\t0\n1\t-1", "y = -x", "R² = 1"), ("0\t-2\n2\t-3", "y = -0.5x - 2", "R² = 1"),
        ("1\t0.1\n2\t0.1\n3\t0.1", "y = 0.1", nil), ("-1\t1\n0\t0\n1\t1", "y = 0.666667", "R² = 0"),
        ("0\t0\n1\t0.00000025", "y = 2.5*10^(-7)*x", "R² = 1"),
        ("0\t4000000\n1\t0", "y = -4*10^6*x + 4*10^6", "R² = 1"),
        ("2000\t0\n2001\t0.1\n2002\t0.2", "y = 0.1x - 200", "R² = 1"),
        ("0\t0\n1\t1.01\n1000\t1000", "y = 0.999995x + 0.00499999", "R² > 0.9999"),
    ])
    func lineIsWritten(points: String, text: String, determination: String?) throws {
        let function = function(points, showsLine: true)
        #expect(function.title == text)
        #expect(function.fit?.determinationText == determination)
        let expression = try #require(function.expression)
        let fit = try #require(function.fit)
        #expect(expression.value(at: 3) == fit.slope * 3 + fit.intercept)
        // The formula is only rounded.
        let rounded = try MathExpression(parsing: text)
        #expect(abs(rounded.value(at: 3) - expression.value(at: 3)) < 1e-5)
    }

    @Test(arguments: ["", "1\t2", "3\t1\n3\t5", "0.1\t1\n0.1\t2\n0.1\t3"])
    func someTablesHaveNoLine(points: String) {
        let function = function(points, showsLine: true)
        #expect(function.fit == nil && function.statement == nil)
        #expect(function.errorMessage == "A line needs two points with different x values")
    }

    // MARK: On the graph

    @Test func onlyTheLineIsSearched() {
        var functions = [function("0\t1\n1\t3")]
        var search = GraphSearch(kind: .value)
        search.inputText = "10"
        #expect(search.candidates(in: functions).isEmpty)
        functions[0].table?.showsLine = true
        #expect(search.outcome(in: functions, viewport: GraphViewport(), size: size).points
            == [SearchPoint(x: 10, y: 21)])
    }

    @Test func pointsAndLineCanBeHeld() {
        let functions = [function("0\t0\n2\t2", showsLine: true)]
        let tracer = CurveTracer(viewport: GraphViewport(), size: size)
        // On a point, and on the line between them.
        if case .point(let point) = tracer.grab(at: CGPoint(x: 519, y: 181), in: functions)?.curve {
            #expect(point == CGPoint(x: 2, y: 2))
        } else {
            Issue.record("Not on the point")
        }
        guard case .expression = tracer.grab(at: CGPoint(x: 460, y: 240), in: functions)?.curve
        else {
            Issue.record("Not on the line")
            return
        }
    }

    @Test(arguments: [
        [CGPoint(x: 2000, y: 50), CGPoint(x: 2020, y: 90)],
        [CGPoint(x: -1, y: 5), CGPoint(x: 1, y: 5)],
        [CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 3e5)], [CGPoint(x: 7, y: 8)],
    ])
    func allPointsAreShown(points: [CGPoint]) {
        var viewport = GraphViewport()
        viewport.show(points, in: size)
        let frame = CGRect(origin: .zero, size: size).insetBy(dx: 39, dy: 39)
        for point in points {
            #expect(frame.contains(viewport.screenPoint(x: point.x, y: point.y, in: size)))
        }
        if points.count == 1 { #expect(viewport.scale == 60) }
        let before = viewport
        viewport.show([], in: size)
        #expect(viewport == before)
    }

    @Test func fieldsAreFound() {
        let function = function("1\t2")
        #expect(function.fieldID == function.table?.rows[1].x.id)
        #expect(function.hasField(function.table?.rows[0].y.id) && function.hasField(function.id))
        #expect(!function.hasField(nil) && !function.hasField(UUID()))
        #expect(!function.isBlank)
    }
}
