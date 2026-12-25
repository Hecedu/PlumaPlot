import CoreGraphics
import Testing
@testable import PlumaPlot

/// At 60 points per unit, with (0, 0) at (400, 300).
struct CurveTracerTests {
    let tracer = CurveTracer(viewport: GraphViewport(), size: CGSize(width: 800, height: 600))

    func functions(_ texts: String...) -> [PlottedFunction] {
        texts.enumerated().map { index, text in
            var function = PlottedFunction(colorIndex: index)
            function.text = text
            return function
        }
    }

    func trace(
        _ text: String, from start: CGPoint, to end: CGPoint
    ) throws -> CurveTracer.TracedPoint {
        let functions = functions(text)
        var trace = try #require(tracer.grab(at: start, in: functions))
        trace.pointer = end
        return try #require(tracer.point(for: trace, in: functions))
    }

    // MARK: Grabbing

    @Test func curvesAreGrabbedFromBesideTheLine() {
        let functions = functions("1")
        for y in [230.1, 240, 249.9] {
            #expect(tracer.grab(at: CGPoint(x: 500, y: y), in: functions) != nil)
        }
        for y in [229.9, 250.1] {
            #expect(tracer.grab(at: CGPoint(x: 500, y: y), in: functions) == nil)
        }
    }

    @Test func steepCurvesAreGrabbedWhereTheyAreClicked() throws {
        // Passes through (404, 100) on screen, where a step of one point across is 50 up.
        let start = CGPoint(x: 412, y: 100)
        let trace = try #require(tracer.grab(at: start, in: functions("50x")))
        #expect(abs(trace.offset + 8) < 0.01)
        #expect(tracer.grab(at: CGPoint(x: 415, y: 100), in: functions("50x")) == nil)
    }

    @Test func polesAndHiddenFunctionsAreNotGrabbed() {
        // The curve jumps from the bottom to the top of the view at x = 0.
        #expect(tracer.grab(at: CGPoint(x: 400, y: 300), in: functions("1/x")) == nil)
        var functions = functions("1", "x +", "")
        functions[0].isVisible = false
        #expect(tracer.grab(at: CGPoint(x: 500, y: 240), in: functions) == nil)
    }

    @Test func theClosestCurveIsGrabbedAndThenTheTopOne() {
        let close = functions("1", "1.05")
        #expect(tracer.grab(at: CGPoint(x: 500, y: 239.5), in: close)?.functionID == close[0].id)
        #expect(tracer.grab(at: CGPoint(x: 500, y: 230), in: close)?.functionID == close[1].id)
        let same = functions("x", "x")
        #expect(tracer.grab(at: CGPoint(x: 400, y: 300), in: same)?.functionID == same[1].id)
    }

    // MARK: Following

    @Test func thePointFollowsThePointerAlongTheInput() throws {
        let start = CGPoint(x: 400, y: 300)
        // The height of the pointer doesn't matter.
        for y in [-50.0, 60, 590] {
            let traced = try trace("x^2", from: start, to: CGPoint(x: 520, y: y))
            #expect(traced.point == SearchPoint(x: 2, y: 4))
        }
        let sideways = try trace("x = y^2", from: start, to: CGPoint(x: 10, y: 180))
        #expect(sideways.axis == .vertical)
        #expect(sideways.point == SearchPoint(x: 4, y: 2))
    }

    @Test func thePointStopsAtTheEdgeOfTheView() throws {
        let traced = try trace("0", from: CGPoint(x: 400, y: 300), to: CGPoint(x: 5000, y: 300))
        #expect(traced.input == 6.67)
    }

    @Test func inputsAreRoundedToWhatShowsOnScreen() throws {
        #expect(try trace(
            "x", from: CGPoint(x: 400, y: 300), to: CGPoint(x: 407, y: 300)
        ).point == SearchPoint(x: 0.12, y: 0.12))

        let functions = functions("x")
        var viewport = GraphViewport()
        viewport.zoom(by: 1.0 / 6000)
        let tracer = CurveTracer(viewport: viewport, size: tracer.size)
        let trace = try #require(tracer.grab(at: CGPoint(x: 450, y: 250), in: functions))
        #expect(tracer.point(for: trace, in: functions)?.input == 5000)
    }

    @Test func undefinedPlacesHaveNoPoint() throws {
        let traced = try trace("sqrt(x)", from: CGPoint(x: 460, y: 240), to: CGPoint(x: 340, y: 240))
        #expect(traced.input == -1)
        #expect(traced.point == nil)
    }

    @Test func aRemovedFunctionIsLetGo() throws {
        let trace = try #require(tracer.grab(at: CGPoint(x: 400, y: 300), in: functions("x")))
        #expect(tracer.point(for: trace, in: functions("x")) == nil)
    }
}
