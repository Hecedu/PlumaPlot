import AppKit
import SwiftUI
import Testing
@testable import PlumaPlot

/// Clicks the math keyboard with mouse events, in the whole window.
@MainActor @Suite(.serialized, .takesTurnsWithWindows) struct MathKeyboardTests {
    private static let size = NSSize(width: 1100, height: 700)

    private let window = NSWindow(
        contentRect: NSRect(origin: .zero, size: size),
        styleMask: [.titled], backing: .buffered, defer: false
    )

    private var editor: NSTextView? { window.firstResponder as? NSTextView }

    /// Opens the keyboard and puts the cursor in the first function.
    private func open() async throws {
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: ContentView())
        window.setContentSize(Self.size)
        window.makeKeyAndOrderFront(nil)
        try await Task.sleep(for: .milliseconds(400))
        try await click(x: 262, y: 28)
        let content = try #require(window.contentView)
        let field = try #require(textFields(in: content).first)
        window.makeFirstResponder(field)
        try await Task.sleep(for: .milliseconds(100))
    }

    private func textFields(in view: NSView) -> [NSTextField] {
        view.subviews.flatMap { ($0 as? NSTextField).map { [$0] } ?? textFields(in: $0) }
            .filter(\.isEditable)
    }

    /// Measured from the bottom left of the sidebar.
    private func click(x: Double, y: Double) async throws {
        let location = NSPoint(x: Self.size.width - 300 + x, y: y)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseDragged, .leftMouseUp] {
            window.sendEvent(try #require(NSEvent.mouseEvent(
                with: type, location: location, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            )))
            // Lets SwiftUI update in between, as it does during a real click.
            try await Task.sleep(for: .milliseconds(30))
        }
        try await Task.sleep(for: .milliseconds(200))
    }

    private func press(_ label: String) async throws {
        let row = try #require(MathKey.rows.firstIndex { $0.contains { $0.label == label } })
        let column = try #require(MathKey.rows[row].firstIndex { $0.label == label })
        try await click(x: 38 + 56 * Double(column), y: 214 - 36 * Double(row))
    }

    /// Chooses from the menu of the + button. The menu blocks the click until it closes.
    private func add(_ title: String) async throws {
        var titles: [String] = []
        let observer = NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil
        ) { notification in
            nonisolated(unsafe) let object = notification.object
            MainActor.assumeIsolated {
                guard let menu = object as? NSMenu else { return }
                titles = menu.items.map(\.title)
                RunLoop.main.perform(inModes: [.eventTracking]) {
                    MainActor.assumeIsolated {
                        let index = menu.indexOfItem(withTitle: title)
                        if index >= 0 { menu.performActionForItem(at: index) }
                        menu.cancelTrackingWithoutAnimation()
                    }
                }
            }
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        try await click(x: 272, y: 271)
        #expect(titles == ["Equation", "Table", "Text"])
    }

    @Test(arguments: [("Table", "1\t2", 1, 0), ("Text", "1\t2", 0, 1), ("Equation", "x", 0, 0)])
    func addedRowIsReadyToTypeIn(
        title: String, text: String, tables: Int, notes: Int
    ) async throws {
        try await open()
        defer { window.close() }
        let first = try #require(editor)
        first.insertText("sin(x)", replacementRange: first.selectedRange())
        try await add(title)
        let editor = try #require(editor)
        #expect(editor.string.isEmpty)
        editor.insertText(text, replacementRange: editor.selectedRange())
        try await Task.sleep(for: .milliseconds(100))
        let content = try #require(window.contentView)
        // The cells of two rows, or the field of an equation. Text isn't in a field.
        #expect(textFields(in: content).count == 1 + (tables > 0 ? 4 : notes > 0 ? 0 : 1))
    }

    /// The button moves to the graph along with the sidebar, or else it couldn't come back.
    @Test func sidebarClosesAndOpensAgain() async throws {
        try await open()
        defer { window.close() }
        let content = try #require(window.contentView)
        func isFieldInView() -> Bool {
            textFields(in: content).contains {
                !$0.isHiddenOrHasHiddenAncestor
                    && content.bounds.intersects($0.convert($0.bounds, to: content))
            }
        }
        #expect(isFieldInView())
        try await click(x: 68, y: 28)
        try await Task.sleep(for: .milliseconds(500))
        #expect(!isFieldInView())
        try await click(x: 272, y: 28)
        try await Task.sleep(for: .milliseconds(500))
        #expect(isFieldInView())
    }

    @Test func clickedKeysNest() async throws {
        try await open()
        defer { window.close() }
        try await press("√")
        #expect(editor?.string == "√()")
        #expect(editor?.selectedRange() == NSRange(location: 2, length: 0))
        try await press("sin")
        try await press("π")
        #expect(editor?.string == "√(sin(π))")
        #expect(editor?.selectedRange() == NSRange(location: 7, length: 0))
    }

    @Test func clickedKeyTypesAtCursor() async throws {
        try await open()
        defer { window.close() }
        let editor = try #require(editor)
        editor.insertText("x+1", replacementRange: editor.selectedRange())
        try await Task.sleep(for: .milliseconds(100))
        editor.setSelectedRange(NSRange(location: 1, length: 0))
        try await press("x²")
        #expect(editor.string == "x²+1")
        #expect(editor.selectedRange() == NSRange(location: 2, length: 0))
    }

    @Test func clickedKeyAddsToLastFunctionWhenNoneIsActive() async throws {
        try await open()
        defer { window.close() }
        editor?.insertText("x+1", replacementRange: NSRange(location: 0, length: 0))
        try await Task.sleep(for: .milliseconds(100))
        window.makeFirstResponder(nil)
        #expect(editor == nil)
        try await press("π")
        #expect(editor?.string == "x+1π")
    }

    @Test func addedFunctionTakesTheCursor() async throws {
        try await open()
        defer { window.close() }
        try await press("π")
        for _ in 0..<9 { try await add("Equation") }
        try await press("θ")
        let editor = try #require(editor)
        #expect(editor.string == "θ")

        // In view, above the keyboard and the button
        let frame = editor.convert(editor.bounds, to: nil)
        #expect(frame.minY > 287 && frame.maxY < Self.size.height)
    }
}
