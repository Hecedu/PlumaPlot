import AppKit
import SwiftUI
import Testing
@testable import PlumaPlot

/// Traces curves with mouse events, at 60 points per unit, with (0, 0) at (400, 300).
@MainActor @Suite(.serialized, .takesTurnsWithWindows) struct CurveTracingTests {
    private static let size = NSSize(width: 800, height: 600)

    private let window = NSWindow(
        contentRect: NSRect(origin: .zero, size: size),
        styleMask: [.borderless], backing: .buffered, defer: false
    )

    private func open(_ text: String, appearance: NSAppearance.Name) async throws {
        var function = PlottedFunction(colorIndex: 0)
        function.text = text
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        window.contentViewController = NSHostingController(
            rootView: GraphView(functions: [function], viewport: .constant(GraphViewport()))
        )
        window.setContentSize(Self.size)
        window.orderFront(nil)
        try await Task.sleep(for: .milliseconds(300))
    }

    private func send(_ type: NSEvent.EventType, x: Double, y: Double) async throws {
        window.sendEvent(try #require(NSEvent.mouseEvent(
            with: type, location: NSPoint(x: x, y: Self.size.height - y), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        )))
        try await Task.sleep(for: .milliseconds(100))
    }

    private func picture(named name: String) throws -> NSBitmapImageRep {
        let view = try #require(window.contentView)
        let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: picture)
        let png = try #require(picture.representation(using: .png, properties: [:]))
        Attachment.record(png, named: "\(name).png")
        return picture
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
        let before = try picture(named: "\(name)-before").tiffRepresentation
        try await send(.leftMouseDown, x: startX, y: startY)
        #expect(try picture(named: "\(name)-pressed").tiffRepresentation != before)
        try await send(.leftMouseDragged, x: endX, y: endY)
        #expect(try picture(named: "\(name)-held").tiffRepresentation != before)
        try await send(.leftMouseUp, x: endX, y: endY)
        #expect(try picture(named: "\(name)-after").tiffRepresentation == before)
    }
}
