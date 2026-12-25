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
    func drag(startingOnCurve: Bool) throws -> [String] {
        let view = GraphInput.InputView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        var calls: [String] = []
        view.onPan = { _ in calls.append("pan") }
        view.onTraceStart = { location in
            calls.append("start \(Int(location.x))")
            return startingOnCurve
        }
        view.onTrace = { calls.append("trace \(Int($0.x))") }
        view.onTraceEnd = { calls.append("end") }

        func event(_ type: NSEvent.EventType, x: Double) throws -> NSEvent {
            try #require(NSEvent.mouseEvent(
                with: type, location: CGPoint(x: x, y: 30), modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
        }
        view.mouseDown(with: try event(.leftMouseDown, x: 10))
        view.mouseDragged(with: try event(.leftMouseDragged, x: 20))
        view.mouseUp(with: try event(.leftMouseUp, x: 20))
        return calls
    }

    @Test func draggingACurveTracesAndNeverPans() throws {
        #expect(try drag(startingOnCurve: true) == ["start 10", "trace 20", "end"])
        #expect(try drag(startingOnCurve: false) == ["start 10", "pan"])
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
