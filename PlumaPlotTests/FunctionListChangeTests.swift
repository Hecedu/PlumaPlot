import SwiftUI
import Testing
@testable import PlumaPlot

struct FunctionListChangeTests {
    private func rows(_ texts: String...) -> [PlottedFunction] {
        texts.reduce(into: []) { rows, text in
            var row = PlottedFunction.next(after: rows)
            row.text = text
            rows.append(row)
        }
    }

    @Test func removedRowComesBackInItsPlace() throws {
        var rows = rows("x", "x^2", "x^3")
        rows[1].thickness = 5
        let undo = try rows.applied(.remove([rows[1].id]))
        #expect(rows.map(\.text) == ["x", "x^3"])
        // Typed in the meantime
        rows[0].text = "2x"
        let redo = try rows.applied(undo)
        #expect(rows.map(\.text) == ["2x", "x^2", "x^3"])
        #expect(rows[1].thickness == 5)
        #expect(rows.apply(redo) != nil)
        #expect(rows.map(\.text) == ["2x", "x^3"])
    }

    @Test func rowComesBackAtTheEndOfAShorterList() throws {
        var rows = rows("x", "x^2", "x^3")
        let undo = try rows.applied(.remove([rows[2].id]))
        rows.removeAll()
        _ = rows.apply(undo)
        #expect(rows.map(\.text) == ["x^3"])
    }

    @Test(arguments: [
        (0, 2, "bac"), (0, nil, "bca"), (2, 0, "cab"), (1, 0, "bac"),
    ] as [(Int, Int?, String)])
    func movedRowGoesBack(from: Int, before: Int?, order: String) throws {
        var rows = rows("a", "b", "c")
        let undo = try rows.applied(
            .move(rows[from].id, before: before.map { rows[$0].id })
        )
        #expect(rows.map(\.text).joined() == order)
        _ = rows.apply(undo)
        #expect(rows.map(\.text).joined() == "abc")
    }

    @Test func changesNothingInPlaceOrWithoutTheRow() {
        var rows = rows("a", "b")
        let other = PlottedFunction(colorIndex: 0)
        #expect(rows.apply(.move(rows[0].id, before: rows[1].id)) == nil)
        #expect(rows.apply(.move(rows[0].id, before: rows[0].id)) == nil)
        #expect(rows.apply(.move(rows[1].id, before: nil)) == nil)
        #expect(rows.apply(.move(other.id, before: nil)) == nil)
        #expect(rows.apply(.remove([other.id])) == nil)
        #expect(rows.apply(.setVisible(other.id, false)) == nil)
        #expect(rows.map(\.text) == ["a", "b"])
    }

    @Test func contentVisibilityAndStyleGoBack() throws {
        var rows = rows("x")
        rows[0].customColor = .mint
        let id = rows[0].id
        var style = rows[0].style
        style.colorIndex = 3
        style.customColor = nil
        style.thickness = 7
        style.lineStyle = .dotted
        let undos = try [
            rows.applied(.setStyle(id, style)),
            rows.applied(.setVisible(id, false)),
            rows.applied(.setTyping(id, .init(text: "x^2"))),
        ]
        #expect(rows[0].style == style && !rows[0].isVisible && rows[0].text == "x^2")
        for undo in undos.reversed() { _ = rows.apply(undo) }
        #expect(rows[0].customColor == .mint && rows[0].colorIndex == 0)
        #expect(rows[0].thickness == 2 && rows[0].lineStyle == .solid)
        #expect(rows[0].isVisible && rows[0].text == "x")
    }

    @Test func missingSlidersGoBelowTheFunction() throws {
        var rows = rows("a sin(b x)", "x")
        rows.updateParameters()
        let change = try #require(rows.addingMissingSliders(for: rows[0].id))
        let undo = try rows.applied(change)
        #expect(rows.map(\.text) == ["a sin(b x)", "a = 1", "b = 1", "x"])
        #expect(Set(rows.map(\.id)).count == 4)
        _ = rows.apply(undo)
        #expect(rows.map(\.text) == ["a sin(b x)", "x"])
    }
}

private extension [PlottedFunction] {
    /// Returns the change to undo it. `#require` can't have calls that change something.
    mutating func applied(_ change: FunctionListChange) throws -> FunctionListChange {
        let undo = apply(change)
        return try #require(undo)
    }
}
