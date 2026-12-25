import AppKit
import Testing
@testable import PlumaPlot

struct GraphInputTests {
    /// Sends one scroll event to the graph, returning the zoom factors and pans it caused.
    func scroll(_ amount: Int32, units: CGScrollEventUnit) throws -> (zooms: [Double], pans: [CGSize]) {
        let view = GraphInput.InputView()
        var zooms: [Double] = []
        var pans: [CGSize] = []
        view.onZoom = { factor, _ in zooms.append(factor) }
        view.onPan = { pans.append($0) }

        let event = try #require(CGEvent(
            scrollWheelEvent2Source: nil, units: units, wheelCount: 1,
            wheel1: amount, wheel2: 0, wheel3: 0
        ))
        view.scrollWheel(with: try #require(NSEvent(cgEvent: event)))
        return (zooms, pans)
    }

    /// Presses, drags and releases the mouse, returning what it caused.
    func drag(startingOnCurve: Bool, distance: Double = 10) throws -> [String] {
        let view = GraphInput.InputView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        var calls: [String] = []
        view.onPan = { _ in calls.append("pan") }
        view.onTraceStart = { location in
            calls.append("start \(Int(location.x))")
            return startingOnCurve
        }
        view.onTrace = { calls.append("trace \(Int($0.x))") }
        view.onTraceEnd = { calls.append("end") }
        view.onPanEnd = { calls.append("pan end") }
        view.onClick = { _ in calls.append("click") }

        func event(_ type: NSEvent.EventType, x: Double) throws -> NSEvent {
            try #require(NSEvent.mouseEvent(
                with: type, location: CGPoint(x: x, y: 30), modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
        }
        view.mouseDown(with: try event(.leftMouseDown, x: 10))
        view.mouseDragged(with: try event(.leftMouseDragged, x: 10 + distance))
        view.mouseUp(with: try event(.leftMouseUp, x: 10 + distance))
        return calls
    }

    @Test func draggingACurveTracesAndNeverPans() throws {
        #expect(try drag(startingOnCurve: true) == ["start 10", "trace 20", "end"])
        #expect(try drag(startingOnCurve: false) == ["start 10", "pan", "pan end"])
        // Hardly moving it isn't a click next to it.
        #expect(try drag(startingOnCurve: true, distance: 1) == ["start 10", "trace 11", "end"])
    }

    /// A hand is never quite still while clicking.
    @Test(arguments: [(0.0, true), (2, true), (15, false)])
    func clickIsNotADrag(distance: Double, isClick: Bool) throws {
        let view = GraphInput.InputView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        var clicks: [CGPoint] = []
        view.onClick = { clicks.append($0) }
        for (type, x) in [
            (NSEvent.EventType.leftMouseDown, 10), (.leftMouseDragged, 10 + distance),
            // Back at the start, which doesn't make it a click.
            (.leftMouseDragged, 10), (.leftMouseUp, 10),
        ] {
            let event = try #require(NSEvent.mouseEvent(
                with: type, location: CGPoint(x: x, y: 30), modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
            switch type {
            case .leftMouseDown: view.mouseDown(with: event)
            case .leftMouseDragged: view.mouseDragged(with: event)
            default: view.mouseUp(with: event)
            }
        }
        #expect(clicks.map(\.x) == (isClick ? [10] : []))
    }

    /// Double-clicks and holds the mouse, moves it, and lets go, returning what it caused.
    private func doubleClick(
        modifiers: NSEvent.ModifierFlags = [], isZooming: Bool = true
    ) throws -> (zooms: [(factor: Double, x: Double)], calls: [String]) {
        let view = GraphInput.InputView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        view.zoomsWhileHolding = isZooming
        var zooms: [(factor: Double, x: Double)] = []
        var calls: [String] = []
        view.onZoom = { zooms.append(($0, $1.x)) }
        view.onPan = { _ in calls.append("pan") }
        view.onClick = { _ in calls.append("click") }
        view.onHoldZoomStart = { calls.append("start") }

        func event(_ type: NSEvent.EventType, x: Double, clicks: Int) throws -> NSEvent {
            try #require(NSEvent.mouseEvent(
                with: type, location: CGPoint(x: x, y: 30), modifierFlags: modifiers, timestamp: 0,
                windowNumber: 0, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1
            ))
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
        // Only the first click counts as one.
        #expect(zoomIn.calls == ["click", "start"])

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
        view.onZoomStep = { factor, _ in counts.steps += factor > 1 ? 1 : 0 }
        view.onZoom = { factor, _ in counts.zooms += factor > 1 ? 1 : 0 }
        let event = try #require(CGEvent(
            scrollWheelEvent2Source: nil, units: unit, wheelCount: 1, wheel1: 3, wheel2: 0, wheel3: 0
        ))
        view.scrollWheel(with: try #require(NSEvent(cgEvent: event)))
        #expect(counts == (steps, zooms))
    }

    @Test func graphPansAfterADoubleClick() throws {
        let result = try doubleClick(isZooming: false)
        #expect(result.zooms.isEmpty)
        #expect(result.calls == ["click", "pan"])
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
