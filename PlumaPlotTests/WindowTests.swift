import AppKit
import SwiftUI
import Testing
@testable import PlumaPlot

/// The window has no title bar, so its top has to move it.
@MainActor @Suite(.serialized) struct WindowTests {
    private static let size = NSSize(width: 1100, height: 700)

    private final class DragWindow: NSWindow {
        var wasMoved = false

        override func performDrag(with event: NSEvent) { wasMoved = true }
    }

    private func open() async throws -> DragWindow {
        let window = DragWindow(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.contentViewController = NSHostingController(rootView: ContentView())
        window.setContentSize(Self.size)
        window.makeKeyAndOrderFront(nil)
        try await Task.sleep(for: .milliseconds(400))
        return window
    }

    /// Presses the mouse at a point measured from the top left, and moves it before letting go.
    private func drag(_ window: NSWindow, x: Double, y: Double, step: Double) async throws {
        let types: [NSEvent.EventType] = [
            .leftMouseDown, .leftMouseDragged, .leftMouseDragged, .leftMouseUp,
        ]
        for (index, type) in types.enumerated() {
            window.sendEvent(try #require(NSEvent.mouseEvent(
                with: type,
                location: NSPoint(x: x + step * Double(index), y: Self.size.height - y),
                modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
                pressure: 1
            )))
            try await Task.sleep(for: .milliseconds(30))
        }
        try await Task.sleep(for: .milliseconds(200))
    }

    private func hasTextField(in view: NSView) -> Bool {
        (view as? NSTextField)?.isEditable == true || view.subviews.contains(where: hasTextField)
    }

    @Test(arguments: [(200.0, 14.0, true), (600, 14, true), (200, 60, false)])
    func topOfGraphMovesWindow(x: Double, y: Double, isMoved: Bool) async throws {
        let window = try await open()
        defer { window.close() }
        try await drag(window, x: x, y: y, step: 8)
        #expect(window.wasMoved == isMoved)
    }

    /// The first row is where a title bar would be.
    @Test func firstRowTakesClicks() async throws {
        let window = try await open()
        defer { window.close() }
        let content = try #require(window.contentView)
        #expect(hasTextField(in: content))
        try await drag(window, x: 1069, y: 22, step: 0)
        #expect(!hasTextField(in: content))
        #expect(!window.wasMoved)
    }
}
