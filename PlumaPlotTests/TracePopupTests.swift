import AppKit
import SwiftUI
import Testing
@testable import PlumaPlot

/// Traces curves with mouse events, at 60 points per unit, with (0, 0) at (400, 300).
@MainActor @Suite(.serialized, .takesTurnsWithWindows) struct TracePopupTests {
    private static let size = NSSize(width: 800, height: 600)

    private let window = NSWindow(size: size, styleMask: [.borderless])

    private func open(_ text: String, appearance: NSAppearance.Name) async throws {
        window.appearance = NSAppearance(named: appearance)
        window.show(
            GraphView(functions: [PlottedFunction(text)], viewport: .constant(GraphViewport())), isKey: false
        )
        try await updateWindows(for: .milliseconds(300))
    }

    private func send(_ type: NSEvent.EventType, x: Double, y: Double) async throws {
        window.sendEvent(try .mouse(type, at: NSPoint(x: x, y: Self.size.height - y), in: window))
        try await updateWindows(for: .milliseconds(100))
    }

    private func picture(named name: String) throws -> Data? {
        try #require(window.contentView).picture(named: name).tiffRepresentation
    }

    @Test(arguments: [
        ("inside", "x^2/4", 400.0, 300.0, 520.0, 400.0, NSAppearance.Name.darkAqua),
        ("above", "x^2", 400, 300, 640, 200, .aqua),
        ("undefined", "sqrt(x)", 460, 240, 340, 330, .aqua),
        ("beside", "x^2/4", 400, 308, 520, 308, .aqua),
        ("sideways", "x = y^2", 400, 300, 700, 180, .darkAqua),
        ("circle", "x^2 + y^2 = 9", 586, 300, 560, 140, .aqua),
        ("parametric", "(3cos(3t), 3sin(2t))", 580, 300, 500, 130, .aqua),
        ("point", "(2, 1), (-1, -2)", 524, 243, 600, 100, .aqua),
        ("polar", "r = 2 + 2cos(θ)", 640, 300, 520, 140, .darkAqua),
    ])
    func popupShowsWhileHeld(
        name: String, text: String, startX: Double, startY: Double, endX: Double, endY: Double,
        appearance: NSAppearance.Name
    ) async throws {
        try await open(text, appearance: appearance)
        defer { window.close() }
        let before = try picture(named: "\(name)-before")
        try await send(.leftMouseDown, x: startX, y: startY)
        #expect(try picture(named: "\(name)-pressed") != before)
        try await send(.leftMouseDragged, x: endX, y: endY)
        #expect(try picture(named: "\(name)-held") != before)
        try await send(.leftMouseUp, x: endX, y: endY)
        #expect(try picture(named: "\(name)-after") == before)
    }
}
