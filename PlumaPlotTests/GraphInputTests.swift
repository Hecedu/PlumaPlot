import AppKit
import Testing
@testable import PlumaPlot

struct GraphInputTests {
    private func event(
        _ type: NSEvent.EventType, x: Double, clicks: Int = 1, modifiers: NSEvent.ModifierFlags = []
    ) throws -> NSEvent {
        try .mouse(type, at: CGPoint(x: x, y: 30), clickCount: clicks, modifiers: modifiers)
    }

    /// Sends one scroll event to the graph, returning the zoom factors and pans it caused.
    func scroll(_ amount: Int32, units: CGScrollEventUnit) throws -> (zooms: [Double], pans: [CGSize]) {
        let view = GraphInput.InputView()
        var zooms: [Double] = []
        var pans: [CGSize] = []
        view.input.onZoom = { factor, _ in zooms.append(factor) }
        view.input.onPan = { pans.append($0) }
        try view.scroll(y: amount, units: units)
        return (zooms, pans)
    }

    /// Presses, drags and releases the mouse, returning what it caused.
    func drag(startingOnCurve: Bool) throws -> [String] {
        let view = GraphInput.InputView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        var calls: [String] = []
        view.input.onPan = { _ in calls.append("pan") }
        view.input.onTraceStart = { location in
            calls.append("start \(Int(location.x))")
            return startingOnCurve
        }
        view.input.onTrace = { calls.append("trace \(Int($0.x))") }
        view.input.onTraceEnd = { calls.append("end") }
        view.input.onPanEnd = { calls.append("pan end") }

        view.mouseDown(with: try event(.leftMouseDown, x: 10))
        view.mouseDragged(with: try event(.leftMouseDragged, x: 20))
        view.mouseUp(with: try event(.leftMouseUp, x: 20))
        return calls
    }

    @Test func draggingACurveTracesAndNeverPans() throws {
        #expect(try drag(startingOnCurve: true) == ["start 10", "trace 20", "end"])
        #expect(try drag(startingOnCurve: false) == ["start 10", "pan", "pan end"])
    }

    /// Presses, drags and releases the mouse twice in a row with Command, as quickly as a double-click.
    @Test(arguments: [true, false]) func commandClickPlacesThePoint(hasPlace: Bool) throws {
        let view = GraphInput.InputView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        view.input.zoomsWhileHolding = true
        var calls: [String] = []
        view.input.onPlace = { location in
            calls.append("place \(Int(location.x))")
            return hasPlace
        }
        view.input.onPan = { _ in calls.append("pan") }
        view.input.onZoom = { _, _ in calls.append("zoom") }
        view.input.onTrace = { calls.append("trace \(Int($0.x))") }
        view.input.onTraceEnd = { calls.append("end") }
        for (flags, clicks) in [(NSEvent.ModifierFlags.command, 1), (.command, 2), ([], 1)] {
            view.mouseDown(with: try event(.leftMouseDown, x: 10, clicks: clicks, modifiers: flags))
            view.continueZooming(for: 0.1)
            view.mouseDragged(with: try event(.leftMouseDragged, x: 20, clicks: clicks, modifiers: flags))
            view.mouseUp(with: try event(.leftMouseUp, x: 20, clicks: clicks, modifiers: flags))
        }
        let placed = ["place 10", "trace 20", "end"]
        #expect(calls == (hasPlace ? placed + placed + ["pan"] : ["place 10", "pan", "place 10", "zoom", "pan"]))
    }

    /// Only the 3D graph tells them apart.
    @Test(arguments: [true, false]) func draggingWithShiftMoves(hasMove: Bool) throws {
        let view = GraphInput.InputView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        var calls: [String] = []
        view.input.onPan = { _ in calls.append("pan") }
        if hasMove { view.input.onMove = { _ in calls.append("move") } }
        for flags in [NSEvent.ModifierFlags.shift, []] {
            view.mouseDown(with: try event(.leftMouseDown, x: 20, modifiers: flags))
            view.mouseDragged(with: try event(.leftMouseDragged, x: 20, modifiers: flags))
            view.mouseUp(with: try event(.leftMouseUp, x: 20, modifiers: flags))
        }
        #expect(calls == [hasMove ? "move" : "pan", "pan"])
    }

    /// Double-clicks and holds the mouse, moves it, and lets go, returning what it caused.
    private func doubleClick(
        modifiers: NSEvent.ModifierFlags = [], isZooming: Bool = true
    ) throws -> (zooms: [(factor: Double, x: Double)], calls: [String]) {
        let view = GraphInput.InputView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        view.input.zoomsWhileHolding = isZooming
        var zooms: [(factor: Double, x: Double)] = []
        var calls: [String] = []
        view.input.onZoom = { zooms.append(($0, $1.x)) }
        view.input.onPan = { _ in calls.append("pan") }

        func event(_ type: NSEvent.EventType, x: Double, clicks: Int) throws -> NSEvent {
            try self.event(type, x: x, clicks: clicks, modifiers: modifiers)
        }
        view.mouseDown(with: try event(.leftMouseDown, x: 10, clicks: 1))
        view.mouseUp(with: try event(.leftMouseUp, x: 10, clicks: 1))
        view.continueZooming(for: 0.1)
        view.mouseDown(with: try event(.leftMouseDown, x: 10, clicks: 2))
        view.continueZooming(for: 0.1)
        view.continueZooming(for: 0.2)
        view.mouseDragged(with: try event(.leftMouseDragged, x: 50, clicks: 2))
        view.continueZooming(for: 0.1)
        view.mouseUp(with: try event(.leftMouseUp, x: 50, clicks: 2))
        view.continueZooming(for: 0.1)
        return (zooms, calls)
    }

    @Test func holdingADoubleClickZoomsAtThePointer() throws {
        let zoomIn = try doubleClick()
        #expect(zoomIn.zooms.map(\.x) == [10, 10, 50])
        #expect(zoomIn.zooms.allSatisfy { $0.factor > 1 })
        // As fast, however often the screen is drawn.
        #expect(abs(zoomIn.zooms[1].factor - pow(zoomIn.zooms[0].factor, 2)) < 1e-9)
        #expect(zoomIn.calls.isEmpty)

        let zoomOut = try doubleClick(modifiers: .option)
        #expect(zoomOut.zooms.map(\.x) == [10, 10, 50])
        for (one, other) in zip(zoomIn.zooms, zoomOut.zooms) {
            #expect(abs(one.factor * other.factor - 1) < 1e-9)
        }
    }

    /// The wheel jumps from line to line, but fingers on a trackpad are followed directly.
    @Test(arguments: [(CGScrollEventUnit.line, 1, 0), (.pixel, 0, 1)])
    func linesOfTheWheelAreSteps(unit: CGScrollEventUnit, steps: Int, zooms: Int) throws {
        let view = GraphInput.InputView()
        var counts = (steps: 0, zooms: 0)
        view.input.onZoomStep = { factor, _ in counts.steps += factor > 1 ? 1 : 0 }
        view.input.onZoom = { factor, _ in counts.zooms += factor > 1 ? 1 : 0 }
        try view.scroll(y: 3, units: unit)
        #expect(counts == (steps, zooms))
    }

    @Test func graphPansAfterADoubleClick() throws {
        let result = try doubleClick(isZooming: false)
        #expect(result.zooms.isEmpty)
        #expect(result.calls == ["pan"])
    }

    /// Apps that smooth the wheel, such as Mos, send pixel events that look like a trackpad's.
    @Test(arguments: [CGScrollEventUnit.line, .pixel])
    func scrollingZoomsAndNeverPans(units: CGScrollEventUnit) throws {
        let up = try scroll(5, units: units)
        #expect(up.zooms.count == 1)
        #expect(up.zooms.allSatisfy { $0 > 1 })
        #expect(up.pans.isEmpty)

        let down = try scroll(-5, units: units)
        #expect(down.zooms.count == 1)
        #expect(down.zooms.allSatisfy { $0 < 1 && $0 > 0 })
        #expect(down.pans.isEmpty)
    }
}
