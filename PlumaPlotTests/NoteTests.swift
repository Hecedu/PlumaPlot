import CoreGraphics
import Foundation
import Testing
@testable import PlumaPlot

struct NoteTests {
    /// A note, `x^2`, another note and `a = 2`.
    func rows() -> [PlottedFunction] {
        var rows: [PlottedFunction] = []
        for text in ["y = x + 1\nx^2", "x^2", "a = 5", "a = 2"] {
            let isNote = rows.count.isMultiple(of: 2)
            var row: PlottedFunction = isNote ? .nextNote(after: rows) : .next(after: rows)
            if isNote { row.noteText = text } else { row.text = text }
            rows.append(row)
        }
        rows.updateParameters()
        return rows
    }

    @Test func notesAreNotRead() {
        let rows = rows()
        for note in [rows[0], rows[2], .nextNote(after: rows)] {
            #expect(note.isNote && !note.isBlank && !note.isSearchable)
            #expect(note.statement == nil && note.errorMessage == nil && note.points.isEmpty)
        }
        // `a = 5` in a note is no slider.
        #expect(rows[3].slider?.value == 2 && rows[3].errorMessage == nil)
    }

    @Test func notesHaveNoNumber() {
        let rows = rows()
        #expect(rows.number(of: rows[1].id) == 1)
        #expect(rows.number(of: rows[3].id) == 2)
    }

    @Test func notesLeaveColorsAndSearchAlone() {
        let rows = rows()
        #expect(rows[1].colorIndex == 0)
        var search = GraphSearch(kind: .value)
        search.inputText = "3"
        #expect(search.candidates(in: rows).map(\.id) == [rows[1].id])
        #expect(search.outcome(
            in: rows, viewport: GraphViewport(), size: CGSize(width: 800, height: 600)
        ).points == [SearchPoint(x: 3, y: 9)])
    }

    @Test func writingANoteKeepsTheResults() {
        var rows = rows()
        let content = rows.map(\.content)
        rows[0].noteText = "Something else"
        #expect(rows.map(\.content) == content)
        #expect(rows[0].fieldID == rows[0].id && rows[0].hasField(rows[0].id))
    }
}
