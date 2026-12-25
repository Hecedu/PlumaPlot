import AppKit
import SwiftUI
import Testing
@testable import PlumaPlot

@MainActor @Suite(.serialized, .takesTurnsWithWindows) struct CurveStyleTests {
    private func function(
        _ text: String, thickness: Double = 2, lineStyle: LineStyle = .solid
    ) -> PlottedFunction {
        var function = PlottedFunction(colorIndex: 0)
        function.text = text
        function.thickness = thickness
        function.lineStyle = lineStyle
        return function
    }

    /// How many pixels of the graph are in the function's color.
    private func area(_ function: PlottedFunction, name: String) throws -> Int {
        let size = CGSize(width: 400, height: 300)
        let view = GraphView(functions: [function], viewport: .constant(GraphViewport()))
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, .light)
        let host = NSHostingView(rootView: view)
        host.appearance = NSAppearance(named: .aqua)
        host.frame = CGRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        let picture = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: picture)
        let png = try #require(picture.representation(using: .png, properties: [:]))
        Attachment.record(png, named: "\(name).png")
        var count = 0
        for x in 0..<picture.pixelsWide {
            for y in 0..<picture.pixelsHigh {
                guard let color = picture.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                // Blue, and not the light blue of an area.
                if color.blueComponent - color.redComponent > 0.4 { count += 1 }
            }
        }
        return count
    }

    @Test(arguments: ["x^2/2", "x^2 + y^2 = 4", "r = 2", "(t, sin(t))", "x = 2", "y <= x"])
    func changesLine(text: String) throws {
        let name = text.replacing("/", with: "÷")
        let areas = try [1, 2, 3.5, 10].map {
            try area(function(text, thickness: $0), name: "\(name) \($0)")
        }
        #expect(areas[0] > 0 && zip(areas, areas.dropFirst()).allSatisfy { $0 < $1 })

        // 2 points wide: dashes of 6 + 2 on every 12 points, and dots 2 points wide on every 5.
        let solid = Double(areas[1])
        let dashed = try area(function(text, lineStyle: .dashed), name: "\(name) dashed")
        let dotted = try area(function(text, lineStyle: .dotted), name: "\(name) dotted")
        #expect((0.5...0.8).contains(Double(dashed) / solid), "\(Double(dashed) / solid)")
        #expect((0.15...0.45).contains(Double(dotted) / solid), "\(Double(dotted) / solid)")
    }

    @Test func pointsGrowWithThickness() throws {
        let small = try area(function("(1, 1)", thickness: 1), name: "small point")
        let large = try area(function("(1, 1)", thickness: 5), name: "large point")
        #expect(small > 0 && large > 2 * small)
    }

    @Test func boundaryOfStrictInequalityIsNeverSolid() {
        var function = function("y < x")
        #expect(function.lineStyles == [.dashed, .dotted])
        #expect(function.lineStyle == .dashed)
        function.lineStyle = .dotted
        #expect(function.lineStyle == .dotted)
        // Solid is still what the user chose.
        function.lineStyle = .solid
        function.text = "y <= x"
        #expect(function.lineStyle == .solid)
    }

    @Test func onlyLinesHaveStyles() {
        #expect(function("(1, 2)").lineStyles.isEmpty)
        #expect(function("x").lineStyles == LineStyle.allCases)
        var table = PlottedFunction.nextTable(after: [])
        #expect(table.lineStyles.isEmpty)
        var data = DataTable()
        data.setText("1\t2\n2\t3", of: data.rows[0].x.id)
        data.showsLine = true
        table.table = data
        #expect(table.lineStyles == LineStyle.allCases)
    }

    @Test func colorChangeFreesTheOldColor() {
        var first = function("x")
        first.colorIndex = 1
        #expect(PlottedFunction.next(after: [first]).colorIndex == 0)
        #expect(first.color == PlottedFunction.palette[1].color)
        first.customColor = .mint
        #expect(first.color == .mint)
        #expect(PlottedFunction.next(after: [first, function("x")]).colorIndex == 1)
        // Even if it is the one from before
        first.colorIndex = 1
        #expect(first.color == PlottedFunction.palette[1].color)
    }

    @Test(.timeLimit(.minutes(1))) func dashesOnlyWhatIsInView() throws {
        let clock = ContinuousClock()
        let duration = try clock.measure {
            _ = try area(function("10^9 sin(100x)", lineStyle: .dotted), name: "steep")
        }
        #expect(duration < .seconds(3), "\(duration)")
    }

    @Test func clippedLinesKeepTheirPoints() {
        let line = [CGPoint(x: -10, y: 5), CGPoint(x: 5, y: 5), CGPoint(x: 5, y: 30),
                    CGPoint(x: 8, y: 30), CGPoint(x: 8, y: 0)]
        #expect(line.clipped(to: CGRect(x: 0, y: 0, width: 10, height: 10)) == [
            [CGPoint(x: 0, y: 5), CGPoint(x: 5, y: 5), CGPoint(x: 5, y: 10)],
            [CGPoint(x: 8, y: 10), CGPoint(x: 8, y: 0)],
        ])
    }

    @Test func colorPanelChangesOneFunctionAtATime() {
        var changes: [String] = []
        let panel = NSColorPanel.shared
        defer { panel.close() }
        func choose(_ color: NSColor) {
            panel.color = color
            NSApp.sendAction(#selector(ColorPanel.change), to: ColorPanel.shared, from: panel)
        }
        ColorPanel.shared.open(with: .red) { _ in changes.append("first") }
        #expect(panel.isVisible)
        changes = []
        choose(.green)
        #expect(!changes.isEmpty && changes.allSatisfy { $0 == "first" })
        changes = []
        ColorPanel.shared.open(with: .blue) { _ in changes.append("second") }
        #expect(!changes.contains("first"))
        choose(.brown)
        #expect(changes.contains("second") && !changes.contains("first"))
    }

    @Test(arguments: [
        (NSEvent.EventType.rightMouseDown, NSEvent.ModifierFlags(), true),
        (.leftMouseDown, .control, true), (.leftMouseDown, NSEvent.ModifierFlags(), false),
    ])
    func secondaryClickOpensSettings(
        type: NSEvent.EventType, modifiers: NSEvent.ModifierFlags, isOpen: Bool
    ) async throws {
        let window = try await openWindow()
        defer { window.close() }
        try await click(badge, in: window, type: type, modifiers: modifiers)
        #expect((window.childWindows?.isEmpty == false) == isOpen)
        // A normal click hides the curve instead.
        #expect(try (curve(in: window).area > 0) == isOpen)
    }

    @Test func settingsChangeTheCurve() async throws {
        let window = try await openWindow()
        defer { window.close() }
        try await click(badge, in: window, type: .rightMouseDown)
        let popover = try #require(window.childWindows?.first)
        let medium = try curve(in: window)

        try await click(CGPoint(x: 736, y: 127), in: window, dragTo: CGPoint(x: 850, y: 127))
        let thick = try curve(in: window)
        #expect(thick.area > medium.area * 2, "\(medium) \(thick)")
        #expect(popover.isVisible)

        try await click(CGPoint(x: 823, y: 161), in: window)
        let dashed = try curve(in: window)
        #expect(dashed.area < thick.area * 0.9, "\(thick) \(dashed)")

        try await click(CGPoint(x: 851, y: 73), in: window)
        let green = try curve(in: window)
        #expect(abs(green.hue - 1.0 / 3) < 0.1, "\(green)")

        let panel = NSColorPanel.shared
        defer { panel.close() }
        #expect(!panel.isVisible)
        try await click(CGPoint(x: 935, y: 73), in: window)
        #expect(panel.isVisible)
        if let view = popover.contentView?.superview ?? popover.contentView,
           let picture = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: picture)
            Attachment.record(
                try #require(picture.representation(using: .png, properties: [:])),
                named: "popover.png"
            )
        }

        // The panel keeps working once the settings are gone.
        try await click(CGPoint(x: 200, y: 600), in: window)
        #expect(window.childWindows?.isEmpty != false)
        panel.color = .magenta
        NSApp.sendAction(#selector(ColorPanel.change), to: ColorPanel.shared, from: panel)
        try await Task.sleep(for: .milliseconds(300))
        let magenta = try curve(in: window)
        #expect(abs(magenta.hue - 5.0 / 6) < 0.05, "\(magenta)")
    }

    /// The number of the first row, from the top left of the window.
    private let badge = CGPoint(x: 823, y: 23)

    /// A window with a graph of y = x.
    private func openWindow() async throws -> NSWindow {
        let size = NSSize(width: 1100, height: 700)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: ContentView())
        window.setContentSize(size)
        window.makeKeyAndOrderFront(nil)
        try await Task.sleep(for: .milliseconds(400))
        // Takes longer while other tests keep the processor busy.
        for _ in 0..<50 where !(window.firstResponder is NSTextView) {
            try await Task.sleep(for: .milliseconds(100))
        }
        let editor = try #require(window.firstResponder as? NSTextView)
        editor.insertText("x", replacementRange: editor.selectedRange())
        try await Task.sleep(for: .milliseconds(200))
        return window
    }

    /// Goes through the event queue like the mouse does, to the popover if there is one here.
    private func click(
        _ point: CGPoint, in window: NSWindow, dragTo end: CGPoint? = nil,
        type: NSEvent.EventType = .leftMouseDown, modifiers: NSEvent.ModifierFlags = []
    ) async throws {
        let height = try #require(window.contentView).bounds.height
        func onScreen(_ point: CGPoint) -> CGPoint {
            window.convertPoint(toScreen: NSPoint(x: point.x, y: height - point.y))
        }
        let popover = window.childWindows?.first { $0.frame.contains(onScreen(point)) }
        let target = popover ?? window
        let up: NSEvent.EventType = type == .rightMouseDown ? .rightMouseUp : .leftMouseUp
        var events = [(type, point)]
        if let end { events.append((.leftMouseDragged, end)) }
        events.append((up, end ?? point))
        for (type, point) in events {
            NSApp.postEvent(try #require(NSEvent.mouseEvent(
                with: type, location: target.convertPoint(fromScreen: onScreen(point)),
                modifierFlags: modifiers, timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: target.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
                pressure: 1
            )), atStart: false)
        }
        try await Task.sleep(for: .milliseconds(600))
    }

    /// How many pixels of the graph have a color, and which one it is, from 0 to 1.
    private func curve(in window: NSWindow) throws -> (area: Double, hue: Double) {
        let view = try #require(window.contentView)
        let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: picture)
        var hues: [Double] = []
        // Leaves out the window's buttons, and the popover, which isn't in the picture anyway.
        for x in stride(from: picture.pixelsWide / 10, to: picture.pixelsWide / 2, by: 2) {
            for y in stride(from: 0, to: picture.pixelsHigh, by: 2) {
                guard let color = picture.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                      color.saturationComponent > 0.4, color.brightnessComponent > 0.4
                else { continue }
                hues.append(color.hueComponent)
            }
        }
        return (Double(hues.count), hues.sorted().dropFirst(hues.count / 2).first ?? 0)
    }
}
