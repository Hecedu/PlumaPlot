import AppKit
import SwiftUI
import Testing
@testable import PlumaPlot

/// Clicks and undoes in the sidebar with mouse events, in the whole window.
@MainActor @Suite(.serialized, .takesTurnsWithWindows) final class SidebarTests {
    private static let size = NSSize(width: 1100, height: 700)

    private let window = NSWindow(size: size)

    isolated deinit { window.close() }

    /// With a function in the first row, and the cursor still there.
    private func open(_ text: String) async throws {
        try await open(ContentView())
        window.makeFirstResponder(window.textFields.first)
        try await type(text)
    }

    private func open(_ view: some View) async throws {
        window.show(view)
        try await wait()
    }

    private func wait() async throws { try await updateWindows(for: .milliseconds(400)) }

    private func type(_ text: String) async throws {
        let editor = try #require(window.firstResponder as? NSTextView)
        editor.insertText(text, replacementRange: editor.selectedRange())
        try await wait()
    }

    private func pressReturn() async throws {
        try #require(window.firstResponder as? NSTextView).insertNewline(nil)
        try await wait()
    }

    /// Those of the rows, from top to bottom.
    private var texts: [String] { window.textFields.map(\.stringValue) }

    /// Measured from the top left of the window.
    private func click(x: Double, y: Double) async throws {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            window.sendEvent(try .mouse(type, at: NSPoint(x: x, y: Self.size.height - y), in: window))
            try await updateWindows(for: .milliseconds(30))
        }
        try await wait()
    }

    /// The y coordinate of a row's text, from the top of the window.
    private func y(ofRow index: Int) -> Double {
        let field = window.textFields[index]
        return Self.size.height - field.convert(field.bounds, to: nil).midY
    }

    /// Where a row's x takes clicks, from the left of the window. It starts right after the text,
    /// whose field is 2 points wider than it looks.
    private func removeArea(ofRow index: Int) -> ClosedRange<Double> {
        let field = window.textFields[index]
        let start = field.convert(field.bounds, to: nil).maxX - 2
        return start...start + 28
    }

    /// The scroll bar goes over the rows, unless it always shows.
    @Test func scrollBarStaysClearOfTheX() async throws {
        try await open("x^2")
        let area = removeArea(ofRow: 0)
        let bar = NSScroller.scrollerWidth(for: .regular, scrollerStyle: .overlay)
        if NSScroller.preferredScrollerStyle == .overlay {
            #expect(area.upperBound <= Self.size.width - bar)
        }
        try await click(x: area.upperBound - 1, y: y(ofRow: 0))
        #expect(texts == [])
    }

    private enum Command: String { case undo, redo }

    /// Returns the title that the command had in the Edit menu, or nil if there was nothing to do.
    @discardableResult
    private func choose(_ command: Command) async throws -> String? {
        let title = try window.chooseInEditMenu(command.rawValue)
        if title != nil { try await wait() }
        return title
    }

    @Test func removedRowComesBackAndLeavesTheOthersAlone() async throws {
        try await open("x^2")
        try await pressReturn()
        try await type("sin(x)")

        // Next to the x, but within 28 by 28 points.
        let area = removeArea(ofRow: 0)
        try await click(x: area.lowerBound + 3, y: y(ofRow: 0) + 9)
        #expect(texts == ["sin(x)"])
        #expect(window.firstResponder is NSTextView)
        #expect(try await choose(.undo) == "Undo Remove Function")
        #expect(texts == ["x^2", "sin(x)"])
        #expect(try await choose(.redo) == "Redo Remove Function")
        #expect(texts == ["sin(x)"])
    }

    @Test func typingCanBeUndoneAfterLeavingTheRow() async throws {
        try await open("x^2")
        try await pressReturn()
        #expect(texts == ["x^2", ""])
        #expect(window.firstResponder is NSTextView)
        while try await choose(.undo) != nil {}
        #expect(texts == [""])
        while try await choose(.redo) != nil {}
        #expect(texts == ["x^2", ""])
    }

    /// What was typed last comes first, and stays in the field.
    @Test func activeFieldIsUndoneFirst() async throws {
        try await open("x^2")
        try await pressReturn()
        try await type("sin(x)")
        #expect(try await choose(.undo) == "Undo Typing")
        #expect(texts == ["x^2", ""])
        #expect(window.firstResponder is NSTextView)
    }

    @Test func contextMenuChangesTheRow() async throws {
        try await open("x^2")
        try await pressReturn()
        try await chooseInContextMenu("Move Down", ofRow: 0)
        #expect(texts == ["", "x^2"])
        try await chooseInContextMenu("Color and Line…", ofRow: 1)
        #expect(window.childWindows?.isEmpty == false)
    }

    private func chooseInContextMenu(_ title: String, ofRow index: Int) async throws {
        let content = try #require(window.contentView)
        // Below the text, which has a menu of its own.
        let point = NSPoint(x: 900, y: Self.size.height - y(ofRow: index) - 18)
        let event = try NSEvent.mouse(.rightMouseDown, at: point, in: window)
        var view = content.hitTest(point)
        while let current = view, current.menu(for: event) == nil { view = current.superview }
        let menu = try #require(view?.menu(for: event))
        menu.update()
        let titles = menu.items.map(\.title)
        menu.performActionForItem(at: try #require(titles.firstIndex(of: title), "\(titles)"))
        try await wait()
    }

    /// SwiftUI would put its typing among the changes of the window, and lose it with the row.
    @Test func textRowIsUndoneLikeTheOthers() async throws {
        _ = try await openRows(["'Two ", ""])
        let text = try #require(textView)
        window.makeFirstResponder(text)
        text.setSelectedRange(NSRange(location: 4, length: 0))
        try await wait()
        try await type("waves")

        let area = removeArea(ofRow: 0)
        try await click(x: area.lowerBound + 14, y: y(ofRow: 0))
        #expect(texts == [])
        #expect(try await choose(.undo) == "Undo Remove Function")
        #expect(texts == [""] && textView?.string == "Two waves")
        #expect(try await choose(.undo) == "Undo Typing")
        #expect(textView?.string == "Two ")
        #expect(try await choose(.redo) == "Redo Typing")
        #expect(textView?.string == "Two waves")
    }

    /// The text of the first text row.
    private var textView: NSTextView? {
        window.contentView?.views(of: NSTextView.self).first { !$0.isFieldEditor }
    }

    @Test func undoOpensTheClosedSidebar() async throws {
        try await open("x^2")
        try await pressReturn()
        let area = removeArea(ofRow: 0)
        try await click(x: area.lowerBound + 14, y: y(ofRow: 0))
        #expect(texts == [""])
        try await click(x: 868, y: 672)
        try await wait()
        #expect(try !#require(window.textFields.first).isInView)
        #expect(try await choose(.undo) != nil)
        try await wait()
        #expect(texts == ["x^2", ""])
        #expect(try #require(window.textFields.first).isInView)
    }

    // MARK: Dragging rows

    @Observable final class Rows {
        var functions: [PlottedFunction] = []

        /// Text in quotes is a note, and `table` a table.
        init(_ texts: [String]) {
            for text in texts {
                if text == "table" {
                    functions.append(.nextTable(after: functions))
                } else if text.hasPrefix("'") {
                    functions.append(.nextNote(after: functions))
                    functions[functions.count - 1].noteText = String(text.dropFirst())
                } else {
                    functions.append(.next(after: functions))
                    functions[functions.count - 1].text = text
                }
            }
        }

        var texts: [String] {
            functions.map { $0.table != nil ? "table" : $0.noteText.map { "'" + $0 } ?? $0.text }
        }
    }

    private struct RowsHost: View {
        @Bindable var rows: Rows
        let height: Double

        var body: some View {
            FunctionSidebar(functions: $rows.functions, editRequest: .constant(nil)) { EmptyView() }
                .frame(width: 300, height: height)
        }
    }

    /// In a window that is only as large as the sidebar, without a cursor in any row.
    private func openRows(_ texts: [String], height: Double = 700) async throws -> Rows {
        let rows = Rows(texts)
        try await open(RowsHost(rows: rows, height: height))
        window.setContentSize(NSSize(width: 300, height: height))
        window.makeFirstResponder(nil)
        try await wait()
        return rows
    }

    /// Measured from the top left. Stops before letting go if there is nothing to do then.
    private func drag(
        x: Double, from start: Double, to end: Double, pressing: Duration = .zero, holding: Duration = .zero,
        beforeDrop: () throws -> Void = {}
    ) async throws {
        let height = try #require(window.contentView).bounds.height
        func send(_ type: NSEvent.EventType, _ y: Double) async throws {
            window.sendEvent(try .mouse(type, at: NSPoint(x: x, y: height - y), in: window))
            try await updateWindows(for: .milliseconds(30))
        }
        try await send(.leftMouseDown, start)
        try await updateWindows(for: pressing)
        for part in [0.1, 0.4, 0.8, 1] { try await send(.leftMouseDragged, start + part * (end - start)) }
        try await updateWindows(for: holding)
        try beforeDrop()
        try await send(.leftMouseUp, end)
        try await wait()
    }

    /// By the square, also at its edge, and by the equation.
    @Test(arguments: [22.0, 70, 4]) func rowsCanBeDraggedByAnyPart(x: Double) async throws {
        let rows = try await openRows(["x", "x^2", "'Note", "table"])
        try await drag(x: x, from: 22, to: 75) {
            // Nothing moves before the drop.
            #expect(rows.texts == ["x", "x^2", "'Note", "table"])
        }
        #expect(rows.texts == ["x^2", "x", "'Note", "table"])
        // It doesn't count as a click.
        #expect(!rows.functions.contains { !$0.isVisible } && !(window.firstResponder is NSTextView))
        // To the end, and back to the start.
        try await drag(x: x, from: 22, to: 600)
        #expect(rows.texts == ["x", "'Note", "table", "x^2"])
        #expect(try await choose(.undo) == "Undo Move Row")
        #expect(rows.texts == ["x^2", "x", "'Note", "table"])
        #expect(try await choose(.undo) == "Undo Move Row")
        #expect(rows.texts == ["x", "x^2", "'Note", "table"])
        #expect(try await choose(.redo) == "Redo Move Row")
        #expect(rows.texts == ["x^2", "x", "'Note", "table"])
    }

    @Test(arguments: [22.0, 4]) func textAndTablesCanBeDragged(x: Double) async throws {
        let rows = try await openRows(["'Note", "table", "x"])
        try await drag(x: x, from: 22, to: 600)
        #expect(rows.texts == ["table", "x", "'Note"])
        try await drag(x: x, from: 22, to: 600)
        #expect(rows.texts == ["x", "'Note", "table"])
    }

    @Test func shortDragsAndClicksLeaveTheOrder() async throws {
        let rows = try await openRows(["x", "x^2", "x^3"])
        try await drag(x: 22, from: 22, to: 34)
        #expect(rows.texts == ["x", "x^2", "x^3"] && rows.functions[0].isVisible)
        // A quick click on the square hides the function.
        try await drag(x: 22, from: 22, to: 22)
        #expect(rows.texts == ["x", "x^2", "x^3"] && !rows.functions[0].isVisible)
        #expect(try await choose(.undo) == "Undo Hide Function")
    }

    /// Holding the square picks the row up, so it doesn't count as a click.
    @Test func heldRowMovesAndStaysVisible() async throws {
        let rows = try await openRows(["x", "x^2", "x^3"])
        try await drag(x: 22, from: 22, to: 22, pressing: .milliseconds(600))
        #expect(rows.texts == ["x", "x^2", "x^3"] && rows.functions[0].isVisible)
        try await drag(x: 22, from: 22, to: 75, pressing: .milliseconds(600))
        #expect(rows.texts == ["x^2", "x", "x^3"])
        #expect(!rows.functions.contains { !$0.isVisible })
        // The next click counts again.
        try await drag(x: 22, from: 22, to: 22)
        #expect(rows.functions.map(\.isVisible) == [false, true, true])
    }

    /// There is nowhere to go for a single row, so that holding it is only a slow click.
    @Test func onlyRowIsHiddenBySlowClicks() async throws {
        let rows = try await openRows(["x"])
        try await drag(x: 22, from: 22, to: 22, pressing: .milliseconds(600))
        #expect(!rows.functions[0].isVisible)
    }

    /// The square is as high as its row, also beside a table.
    @Test func squareTakesClicksAnywhere() async throws {
        let rows = try await openRows(["table", "x"])
        for point in [(1.0, 1.0), (40, 90)] {
            try await drag(x: point.0, from: point.1, to: point.1)
        }
        #expect(rows.functions.map(\.isVisible) == [true, true])
        try await drag(x: 40, from: 90, to: 90)
        #expect(rows.functions.map(\.isVisible) == [false, true])
    }

    /// Rests at the bottom edge until the end is in view.
    @Test func listScrollsWhileDragging() async throws {
        let texts = (1...20).map { "x + \($0)" }
        let rows = try await openRows(texts, height: 400)
        try await drag(x: 22, from: 22, to: 335, holding: .seconds(4))
        #expect(rows.texts == Array(texts.dropFirst()) + [texts[0]])
    }

    /// As in the app, where the rows start below a strip that is as high as a title bar. Returns its height.
    private func showStrip() async throws -> Double {
        window.styleMask.insert(.fullSizeContentView)
        window.titlebarAppearsTransparent = true
        try await wait()
        let height = try #require(window.contentView).safeAreaInsets.top
        #expect(height > 20)
        return height
    }

    @Test func rowsGoWhereThePointerIsBelowTheStrip() async throws {
        let rows = try await openRows(["x", "x^2", "x^3"])
        let top = try await showStrip()
        // Not yet past the middle of the next row.
        try await drag(x: 22, from: top + 22, to: top + 60)
        #expect(rows.texts == ["x", "x^2", "x^3"])
        try await drag(x: 22, from: top + 22, to: top + 75)
        #expect(rows.texts == ["x^2", "x", "x^3"])
    }

    /// To the end, and back to the start.
    @Test func listBelowTheStripScrollsWhileDragging() async throws {
        let texts = (1...20).map { "x + \($0)" }
        let rows = try await openRows(texts, height: 400)
        let top = try await showStrip()
        try await drag(x: 22, from: top + 22, to: top + 335, holding: .seconds(4))
        #expect(rows.texts == Array(texts.dropFirst()) + [texts[0]])
        let field = try #require(window.textFields.last)
        let last = try #require(window.contentView).bounds.height - field.convert(field.bounds, to: nil).midY
        // It scrolls faster further out, so the pointer rests on the strip.
        try await drag(x: 22, from: last, to: 2, holding: .seconds(4))
        #expect(rows.texts == texts)
        let first = try #require(window.textFields.first)
        let y = try #require(window.contentView).bounds.height - first.convert(first.bounds, to: nil).maxY
        #expect(y > top)
    }

    /// Dragging over a slider changes its value.
    @Test(arguments: [[], ["x"]]) func slidersKeepTheirDrags(others: [String]) async throws {
        let rows = try await openRows(["a = 2"] + others)
        let height = try #require(window.contentView).bounds.height
        for (type, x) in [(NSEvent.EventType.leftMouseDown, 150.0), (.leftMouseDragged, 170), (.leftMouseDragged, 200), (.leftMouseUp, 200)] {
            window.postEvent(try .mouse(type, at: NSPoint(x: x, y: height - 51), in: window), atStart: false)
        }
        while let event = NSApp.nextEvent(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp], until: nil, inMode: .default, dequeue: true) {
            window.sendEvent(event)
        }
        try await wait()
        #expect(Array(rows.texts.dropFirst()) == others && rows.texts[0] != "a = 2", "\(rows.texts)")
    }
}
