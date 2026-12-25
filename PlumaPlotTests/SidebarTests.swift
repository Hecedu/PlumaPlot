import AppKit
import SwiftUI
import Testing
@testable import PlumaPlot

/// Clicks and undoes in the sidebar with mouse events, in the whole window.
@MainActor @Suite(.serialized, .takesTurnsWithWindows) struct SidebarTests {
    private static let size = NSSize(width: 1100, height: 700)

    /// A window with a function in its first row, and the cursor still there.
    private func open(_ text: String) async throws -> NSWindow {
        let window = try await open(ContentView())
        window.makeFirstResponder(fields(in: window).first)
        try await type(text, in: window)
        return window
    }

    private func open(_ view: some View) async throws -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.titled], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: view)
        window.setContentSize(Self.size)
        window.makeKeyAndOrderFront(nil)
        try await wait()
        return window
    }

    private func wait() async throws { try await Task.sleep(for: .milliseconds(400)) }

    private func type(_ text: String, in window: NSWindow) async throws {
        let editor = try #require(window.firstResponder as? NSTextView)
        editor.insertText(text, replacementRange: editor.selectedRange())
        try await wait()
    }

    private func pressReturn(in window: NSWindow) async throws {
        try #require(window.firstResponder as? NSTextView).insertNewline(nil)
        try await wait()
    }

    /// The text fields of the rows from top to bottom, also while they show a formula.
    private func fields(in window: NSWindow) -> [NSTextField] {
        func fields(_ view: NSView) -> [NSTextField] {
            view.subviews.flatMap { ($0 as? NSTextField).map { [$0] } ?? fields($0) }
        }
        return window.contentView.map(fields)?.filter(\.isEditable)
            .sorted { $0.convert($0.bounds, to: nil).minY > $1.convert($1.bounds, to: nil).minY }
            ?? []
    }

    private func texts(in window: NSWindow) -> [String] { fields(in: window).map(\.stringValue) }

    /// Measured from the top left of the window.
    private func click(x: Double, y: Double, in window: NSWindow) async throws {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            window.sendEvent(try #require(NSEvent.mouseEvent(
                with: type, location: NSPoint(x: x, y: Self.size.height - y), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            )))
            try await Task.sleep(for: .milliseconds(30))
        }
        try await wait()
    }

    /// The y coordinate of a row's text, from the top of the window.
    private func y(ofRow index: Int, in window: NSWindow) -> Double {
        let field = fields(in: window)[index]
        return Self.size.height - field.convert(field.bounds, to: nil).midY
    }

    /// Where a row's x takes clicks, from the left of the window. It starts right after the text,
    /// whose field is 2 points wider than it looks.
    private func removeArea(ofRow index: Int, in window: NSWindow) -> ClosedRange<Double> {
        let field = fields(in: window)[index]
        let start = field.convert(field.bounds, to: nil).maxX - 2
        return start...start + 28
    }

    /// The scroll bar goes over the rows, unless it always shows.
    @Test func scrollBarStaysClearOfTheX() async throws {
        let window = try await open("x^2")
        defer { window.close() }
        let area = removeArea(ofRow: 0, in: window)
        let bar = NSScroller.scrollerWidth(for: .regular, scrollerStyle: .overlay)
        if NSScroller.preferredScrollerStyle == .overlay {
            #expect(area.upperBound <= Self.size.width - bar)
        }
        try await click(x: area.upperBound - 1, y: y(ofRow: 0, in: window), in: window)
        #expect(texts(in: window) == [])
    }

    private enum Command: String { case undo, redo }

    /// Like the Edit menu, which asks the active text field first and then what it is in. Returns the
    /// name of what was undone, or nil if there was nothing.
    @discardableResult
    private func choose(_ command: Command, in window: NSWindow) async throws -> String? {
        let item = NSMenuItem(title: "", action: Selector((command.rawValue + ":")), keyEquivalent: "")
        var responder = window.firstResponder
        while let current = responder, !current.responds(to: item.action) {
            responder = current.nextResponder
        }
        let target = try #require(responder)
        guard (target as? NSMenuItemValidation)?.validateMenuItem(item) == true else { return nil }
        target.perform(item.action, with: nil)
        try await wait()
        return item.title
    }

    @Test func removedRowComesBackAndLeavesTheOthersAlone() async throws {
        let window = try await open("x^2")
        defer { window.close() }
        try await pressReturn(in: window)
        try await type("sin(x)", in: window)

        // Next to the x, but within 28 by 28 points.
        let area = removeArea(ofRow: 0, in: window)
        try await click(x: area.lowerBound + 3, y: y(ofRow: 0, in: window) + 9, in: window)
        #expect(texts(in: window) == ["sin(x)"])
        #expect(window.firstResponder is NSTextView)
        #expect(try await choose(.undo, in: window) == "Undo Remove Function")
        #expect(texts(in: window) == ["x^2", "sin(x)"])
        #expect(try await choose(.redo, in: window) == "Redo Remove Function")
        #expect(texts(in: window) == ["sin(x)"])
    }

    @Test func typingCanBeUndoneAfterLeavingTheRow() async throws {
        let window = try await open("x^2")
        defer { window.close() }
        try await pressReturn(in: window)
        #expect(texts(in: window) == ["x^2", ""])
        #expect(window.firstResponder is NSTextView)
        while try await choose(.undo, in: window) != nil {}
        #expect(texts(in: window) == [""])
        while try await choose(.redo, in: window) != nil {}
        #expect(texts(in: window) == ["x^2", ""])
    }

    /// What was typed last comes first, and stays in the field.
    @Test func activeFieldIsUndoneFirst() async throws {
        let window = try await open("x^2")
        defer { window.close() }
        try await pressReturn(in: window)
        try await type("sin(x)", in: window)
        #expect(try await choose(.undo, in: window) == "Undo Typing")
        #expect(texts(in: window) == ["x^2", ""])
        #expect(window.firstResponder is NSTextView)
    }

    @Test func contextMenuChangesTheRow() async throws {
        let window = try await open("x^2")
        defer { window.close() }
        try await pressReturn(in: window)
        try await chooseInContextMenu("Move Down", ofRow: 0, in: window)
        #expect(texts(in: window) == ["", "x^2"])
        try await chooseInContextMenu("Color and Line…", ofRow: 1, in: window)
        #expect(window.childWindows?.isEmpty == false)
    }

    private func chooseInContextMenu(
        _ title: String, ofRow index: Int, in window: NSWindow
    ) async throws {
        let content = try #require(window.contentView)
        // Beside the text, which has a menu of its own.
        let point = NSPoint(x: 806, y: Self.size.height - y(ofRow: index, in: window))
        let event = try #require(NSEvent.mouseEvent(
            with: .rightMouseDown, location: point, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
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
        var note = PlottedFunction.nextNote(after: [])
        note.noteText = "Two "
        let function = PlottedFunction.next(after: [note])
        let window = try await open(RowsOnly(functions: [note, function]).frame(width: 300))
        defer { window.close() }
        let text = try #require(textView(in: window))
        window.makeFirstResponder(text)
        text.setSelectedRange(NSRange(location: 4, length: 0))
        try await wait()
        try await type("waves", in: window)

        let area = removeArea(ofRow: 0, in: window)
        try await click(x: area.lowerBound + 14, y: y(ofRow: 0, in: window), in: window)
        #expect(texts(in: window) == [])
        #expect(try await choose(.undo, in: window) == "Undo Remove Function")
        #expect(texts(in: window) == [""] && textView(in: window)?.string == "Two waves")
        #expect(try await choose(.undo, in: window) == "Undo Typing")
        #expect(textView(in: window)?.string == "Two ")
        #expect(try await choose(.redo, in: window) == "Redo Typing")
        #expect(textView(in: window)?.string == "Two waves")
    }

    /// The text of the first text row.
    private func textView(in window: NSWindow) -> NSTextView? {
        func views(_ view: NSView) -> [NSTextView] {
            view.subviews.flatMap { ($0 as? NSTextView).map { [$0] } ?? views($0) }
        }
        return window.contentView.flatMap { views($0).first { !$0.isFieldEditor } }
    }

    @Test func undoOpensTheClosedSidebar() async throws {
        let window = try await open("x^2")
        defer { window.close() }
        try await pressReturn(in: window)
        let area = removeArea(ofRow: 0, in: window)
        try await click(x: area.lowerBound + 14, y: y(ofRow: 0, in: window), in: window)
        #expect(texts(in: window) == [""])
        try await click(x: 868, y: 672, in: window)
        try await wait()
        #expect(try isInView(#require(fields(in: window).first), in: window) == false)
        #expect(try await choose(.undo, in: window) != nil)
        try await wait()
        #expect(texts(in: window) == ["x^2", ""])
        #expect(try isInView(#require(fields(in: window).first), in: window))
    }

    private func isInView(_ field: NSTextField, in window: NSWindow) -> Bool {
        guard let content = window.contentView else { return false }
        return !field.isHiddenOrHasHiddenAncestor
            && content.bounds.intersects(field.convert(field.bounds, to: content))
    }
}

private struct RowsOnly: View {
    @State var functions: [PlottedFunction]

    var body: some View {
        FunctionSidebar(functions: $functions, editRequest: .constant(nil)) { EmptyView() }
    }
}
