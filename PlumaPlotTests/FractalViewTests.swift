import AppKit
import SwiftUI
import Testing
@testable import PlumaPlot

@MainActor @Suite(.serialized, .takesTurnsWithWindows) struct FractalViewTests {
    private static let size = NSSize(width: 800, height: 600)

    @Observable final class Model {
        var explorer = FractalExplorer()
    }

    private struct Host: View {
        @Bindable var model: Model

        var body: some View { FractalView(explorer: $model.explorer) }
    }

    private func open(_ view: some View) async throws -> NSWindow {
        let window = NSWindow(size: Self.size, styleMask: [.titled, .fullSizeContentView])
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.show(view, isKey: false)
        try await updateWindows(for: .milliseconds(400))
        return window
    }

    /// Among many other tests, the layout can take a while.
    private func open(_ model: Model) async throws -> NSWindow {
        let window = try await open(Host(model: model))
        while graphInput(in: window)?.frame.size != Self.size
            || graphInput(in: window, isSmall: true)?.frame.width != 200 {
            try await Task.sleep(for: .milliseconds(20))
        }
        return window
    }

    /// At a point measured from the top left.
    private func event(
        _ type: NSEvent.EventType, x: Double, y: Double, clickCount: Int = 1,
        modifiers: NSEvent.ModifierFlags = [], in window: NSWindow
    ) throws -> NSEvent {
        let location = NSPoint(x: x, y: Self.size.height - y)
        return try .mouse(type, at: location, in: window, clickCount: clickCount, modifiers: modifiers)
    }

    private func click(
        x: Double, y: Double, modifiers: NSEvent.ModifierFlags = [], in window: NSWindow
    ) async throws {
        let frameView = try #require(window.contentView?.superview)
        let inputView = frameView.hitTest(NSPoint(x: x, y: Self.size.height - y)) as? GraphInput.InputView
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try event(type, x: x, y: y, modifiers: modifiers, in: window)
            // The window keeps clicks from it while another app is in front, as is common while
            // testing.
            switch (inputView, type) {
            case (let inputView?, .leftMouseDown): inputView.mouseDown(with: event)
            case (let inputView?, _): inputView.mouseUp(with: event)
            case (nil, _): window.sendEvent(event)
            }
            try await updateWindows(for: .milliseconds(30))
        }
        try await updateWindows(for: .milliseconds(100))
    }

    /// That of the large picture, or of the small one on top.
    private func graphInput(in window: NSWindow, isSmall: Bool = false) -> GraphInput.InputView? {
        window.graphInputs.first { ($0.frame.width <= 200) == isSmall }
    }

    @Test(.timeLimit(.minutes(1))) func clicksLeaveThePoint() async throws {
        let model = Model()
        let window = try await open(model)
        defer { window.close() }
        let inputView = try #require(graphInput(in: window))
        let start = model.explorer.c

        inputView.mouseMoved(with: try event(.mouseMoved, x: 300, y: 400, in: window))
        #expect(model.explorer.c == start)
        // On the small picture.
        let small = try #require(thumbnailFrame(in: window))
        try await click(x: small.minX + 20, y: small.minY + 20, in: window)
        #expect(model.explorer.c == start)
        // Next to the point, and on it.
        try await click(x: 200, y: 300, in: window)
        #expect(model.explorer.c == start)
        let home = model.explorer.home(in: Self.size)
        let mark = home.screenPoint(of: start, in: Self.size)
        try await click(x: mark.x + 3, y: mark.y, in: window)
        #expect(model.explorer.c == start)
        #expect(model.explorer.viewport(in: Self.size) == home)
    }

    /// Drags with the view under the pointer, which gets the mouse until it is released.
    private func drag(from start: CGPoint, to end: CGPoint, in window: NSWindow) throws {
        let frameView = try #require(window.contentView?.superview)
        let hit = frameView.hitTest(NSPoint(x: start.x, y: Self.size.height - start.y))
        let inputView = try #require(hit as? GraphInput.InputView)
        inputView.mouseDown(with: try event(.leftMouseDown, x: start.x, y: start.y, in: window))
        inputView.mouseDragged(with: try event(.leftMouseDragged, x: end.x, y: end.y, in: window))
        inputView.mouseUp(with: try event(.leftMouseUp, x: end.x, y: end.y, in: window))
    }

    @Test(.timeLimit(.minutes(1))) func pointCanBeDragged() async throws {
        let model = Model()
        let window = try await open(model)
        defer { window.close() }
        let home = FractalSet.mandelbrot.home(in: Self.size)
        let first = home.screenPoint(of: model.explorer.c, in: Self.size)
        try drag(from: CGPoint(x: first.x + 3, y: first.y), to: CGPoint(x: 303, y: 350), in: window)
        let mark = home.screenPoint(of: model.explorer.c, in: Self.size)
        #expect(abs(mark.x - 300) < 0.1 && abs(mark.y - 350) < 0.1)
        #expect(model.explorer.viewport(in: Self.size) == home)

        // The same point in the small picture.
        model.explorer.swap()
        try await updateWindows(for: .milliseconds(300))
        let small = try #require(thumbnailFrame(in: window))
        let smallHome = FractalSet.mandelbrot.home(in: small.size)
        let start = smallHome.screenPoint(of: model.explorer.c, in: small.size)
        let (x, y) = (small.minX + start.x, small.minY + start.y)
        try drag(from: CGPoint(x: x, y: y), to: CGPoint(x: x + 30, y: y - 20), in: window)
        let end = smallHome.screenPoint(of: model.explorer.c, in: small.size)
        #expect(abs(end.x - start.x - 30) < 0.1 && abs(end.y - start.y + 20) < 0.1)

        // Next to it, neither picture moves.
        let c = model.explorer.c, viewport = model.explorer.viewport(in: Self.size)
        try drag(
            from: CGPoint(x: small.minX + 10, y: small.minY + 10),
            to: CGPoint(x: small.minX + 60, y: small.minY + 60), in: window
        )
        #expect(model.explorer.c == c && model.explorer.viewport(in: Self.size) == viewport)
    }

    /// On the large and on the small picture. A Julia set has no place for it.
    @Test(.timeLimit(.minutes(1))) func commandClickMovesThePoint() async throws {
        let model = Model()
        let window = try await open(model)
        defer { window.close() }
        // Zoomed in and turned.
        let viewport = model.explorer.changeViewport(in: Self.size) {
            $0.zoom(by: 40, around: CGPoint(x: 300, y: 200), in: Self.size)
            $0.turn(to: 0.5)
        }
        try await updateWindows(for: .milliseconds(200))
        try await click(x: 400, y: 150, modifiers: .command, in: window)
        let mark = viewport.screenPoint(of: model.explorer.c, in: Self.size)
        // It is rounded to about a point on screen.
        #expect(mark.distance(to: CGPoint(x: 400, y: 150)) < 1)
        #expect(model.explorer.viewport(in: Self.size) == viewport)

        model.explorer.swap()
        try await updateWindows(for: .milliseconds(300))
        let c = model.explorer.c
        try await click(x: 400, y: 150, modifiers: .command, in: window)
        #expect(model.explorer.c == c)
        let small = try #require(thumbnailFrame(in: window))
        try await click(x: small.minX + 50, y: small.minY + 60, modifiers: .command, in: window)
        let place = FractalSet.mandelbrot.home(in: small.size)
            .screenPoint(of: model.explorer.c, in: small.size)
        #expect(abs(place.x - 50) < 0.1 && abs(place.y - 60) < 0.1)
        #expect(model.explorer.isJuliaLarge)
    }

    // MARK: Sidebar

    @Observable final class SidebarModel {
        var explorer = FractalExplorer()
        var isGraph = false
        var isPresented = true
        var areas: [GraphArea] = []
    }

    private struct SidebarHost: View {
        @Bindable var model: SidebarModel

        var body: some View {
            Group {
                if model.isGraph {
                    GraphView(functions: [], viewport: .constant(GraphViewport()))
                        .extendedGraph { model.areas.append($0) }
                } else {
                    FractalView(explorer: $model.explorer) { model.areas.append($0) }
                }
            }
            .inspector(isPresented: $model.isPresented) {
                Text("Sidebar").inspectorColumnWidth(300)
            }
        }
    }

    /// Waits for animations.
    private func wait<Value>(
        for value: () -> Value, sourceLocation: SourceLocation = #_sourceLocation,
        until isDone: (Value) -> Bool
    ) async throws {
        let start = ContinuousClock.now
        while !isDone(value()) {
            try #require(
                ContinuousClock.now - start < .seconds(8), "It is \(value())",
                sourceLocation: sourceLocation
            )
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    /// It is as large as the window, also while the sidebar slides.
    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func pictureKeepsItsSizeUnderTheSidebar(isGraph: Bool) async throws {
        let model = SidebarModel()
        model.isGraph = isGraph
        let window = try await open(SidebarHost(model: model))
        defer { window.close() }
        try await wait(for: { model.areas.last }) {
            $0 == GraphArea(size: Self.size, coveredWidth: 300)
        }
        model.areas = [try #require(model.areas.last)]

        for (isPresented, width) in [(false, 0.0), (true, 300)] {
            model.isPresented = isPresented
            try await wait(for: { model.areas.last?.coveredWidth }) { $0 == width }
            if !isGraph {
                // The sidebar has a pointer of its own.
                try await wait(for: { graphInput(in: window)?.frame.width }) {
                    $0 == Self.size.width - width
                }
            }
            // It doesn't open again before it is done with closing.
            try await updateWindows(for: .milliseconds(300))
        }
        #expect(model.areas.allSatisfy { $0.size == Self.size })
    }

    /// The small picture's frame, measured from the top left of the window. `nil` while hidden.
    private func thumbnailFrame(in window: NSWindow) -> CGRect? {
        guard let inputView = graphInput(in: window, isSmall: true) else { return nil }
        let frame = inputView.convert(inputView.bounds, to: nil)
        return CGRect(
            x: frame.minX, y: Self.size.height - frame.maxY, width: frame.width, height: frame.height
        )
    }

    @Test(.timeLimit(.minutes(1))) func thumbnailCanBeDraggedToEachCorner() async throws {
        let model = Model()
        #expect(model.explorer.thumbnailCorner == .bottomLeft)
        model.explorer.thumbnailCorner = .topRight
        let window = try await open(model)
        defer { window.close() }
        try await wait(for: { thumbnailFrame(in: window) }) { $0?.minX == 588 }
        let c = model.explorer.c, viewport = model.explorer.viewport(in: Self.size)
        // Below the title bar.
        let top = try #require(thumbnailFrame(in: window)).minY

        for (corner, target) in [
            (FractalCorner.bottomRight, CGPoint(x: 588, y: 394)), (.bottomLeft, CGPoint(x: 12, y: 394)),
            // Below the Graph/Fractal switch.
            (.topLeft, CGPoint(x: 12, y: top + 44)), (.topRight, CGPoint(x: 588, y: top)),
        ] {
            let inputView = try #require(graphInput(in: window, isSmall: true))
            let start = try #require(thumbnailFrame(in: window))
            // A little short of it.
            let distance = CGSize(
                width: (target.x - start.minX) * 0.8, height: (target.y - start.minY) * 0.8
            )
            let point = CGPoint(x: start.minX + 10, y: start.minY + 10)
            inputView.mouseDown(with: try event(.leftMouseDown, x: point.x, y: point.y, in: window))
            let drag = try #require(CGEvent(
                mouseEventSource: nil, mouseType: .leftMouseDragged, mouseCursorPosition: .zero,
                mouseButton: .left
            ))
            drag.setIntegerValueField(.mouseEventDeltaX, value: Int64(distance.width))
            drag.setIntegerValueField(.mouseEventDeltaY, value: Int64(distance.height))
            inputView.mouseDragged(with: try #require(NSEvent(cgEvent: drag)))
            // Along with the pointer, before it is let go.
            try await wait(for: { thumbnailFrame(in: window) }) { frame in
                guard let frame else { return false }
                return abs(frame.minX - start.minX - distance.width) < 2
                    && abs(frame.minY - start.minY - distance.height) < 2
            }
            inputView.mouseUp(with: try event(.leftMouseUp, x: point.x, y: point.y, in: window))
            #expect(model.explorer.thumbnailCorner == corner)
            try await wait(for: { thumbnailFrame(in: window) }) { frame in
                guard let frame else { return false }
                return abs(frame.minX - target.x) < 0.1 && abs(frame.minY - target.y) < 0.1
            }
        }
        #expect(model.explorer.c == c && model.explorer.viewport(in: Self.size) == viewport)
    }

    @Test(.timeLimit(.minutes(1))) func hiddenThumbnailComesBackWhereItWas() async throws {
        let model = Model()
        model.explorer.thumbnailCorner = .bottomLeft
        let window = try await open(model)
        defer { window.close() }
        try await wait(for: { thumbnailFrame(in: window) }) { $0?.minX == 12 }
        let frame = thumbnailFrame(in: window)

        model.explorer.isThumbnailHidden = true
        try await wait(for: { thumbnailFrame(in: window) }) { $0 == nil }
        // Where it was, only the button is in the way of the large picture.
        let covered = CGPoint(x: 150, y: 450)
        let home = model.explorer.home(in: Self.size)
        model.explorer.c = Complex(home.mathPoint(at: covered, in: Self.size))
        try await updateWindows(for: .milliseconds(100))
        try drag(from: covered, to: CGPoint(x: 250, y: 400), in: window)
        let end = home.screenPoint(of: model.explorer.c, in: Self.size)
        #expect(abs(end.x - 250) < 0.1 && abs(end.y - 400) < 0.1)

        model.explorer.isThumbnailHidden = false
        try await wait(for: { thumbnailFrame(in: window) }) { $0 == frame }
    }

    /// With the clock of the screen, unlike the tests of the input.
    @Test(.timeLimit(.minutes(1))) func holdingADoubleClickZooms() async throws {
        let model = Model()
        let window = try await open(model)
        defer { window.close() }
        let inputView = try #require(graphInput(in: window))
        let start = model.explorer.c
        let home = model.explorer.home(in: Self.size)
        let point = CGPoint(x: 200, y: 300)
        let target = home.mathPoint(at: point, in: Self.size)

        try await click(x: point.x, y: point.y, in: window)
        inputView.mouseDown(with: try event(
            .leftMouseDown, x: point.x, y: point.y, clickCount: 2, in: window
        ))
        #expect(model.explorer.c == start)
        while model.explorer.viewport(in: Self.size).scale < 2 * home.scale {
            try await Task.sleep(for: .milliseconds(10))
        }
        inputView.mouseUp(with: try event(.leftMouseUp, x: point.x, y: point.y, clickCount: 2, in: window))
        let viewport = model.explorer.viewport(in: Self.size)
        let end = viewport.mathPoint(at: point, in: Self.size)
        #expect(abs(end.x - target.x) < 1e-9 && abs(end.y - target.y) < 1e-9)

        try await updateWindows(for: .milliseconds(200))
        #expect(model.explorer.viewport(in: Self.size) == viewport)
        #expect(model.explorer.c == start)
    }

    /// With the clock of the screen, unlike the tests of the explorer.
    @Test(.timeLimit(.minutes(1))) func wheelGlidesUntilItsGoal() async throws {
        let model = Model()
        let window = try await open(model)
        defer { window.close() }
        let home = model.explorer.home(in: Self.size)
        model.explorer.zoom(by: 1.5, around: .zero, in: Self.size, glides: true)
        var scales: Set<Double> = []
        while model.explorer.isGliding {
            scales.insert(model.explorer.viewport(in: Self.size).scale)
            try await Task.sleep(for: .milliseconds(2))
        }
        let end = model.explorer.viewport(in: Self.size).scale
        #expect(abs(end / home.scale - 1.5) < 1e-9)
        #expect(scales.allSatisfy { $0 >= home.scale && $0 <= end })
    }

    /// With two fingers, and with the actions of VoiceOver, which also reads the angle.
    @Test(.voiceOver, .timeLimit(.minutes(1))) func pictureIsTurned() async throws {
        let model = Model()
        let window = try await open(model)
        defer { window.close() }
        let inputView = try #require(graphInput(in: window))
        func angle() -> Double { model.explorer.viewport(in: Self.size).angle }
        for _ in 0..<93 { inputView.input.onRotate(.pi / 180, CGPoint(x: 500, y: 200)) }
        #expect(abs(angle() - 88 * .pi / 180) < 1e-6)
        inputView.input.onRotateEnd(CGPoint(x: 500, y: 200))
        try await wait(for: angle) { $0 == .pi / 2 }

        try await updateWindows(for: .milliseconds(200))
        let name = model.explorer.formula.nameInSentences
        let picture = try #require(window.spokenElements.first { $0.label == name })
        #expect(picture["accessibilityValue"] as? String == "Rotated 90° left")
        #expect(Set(picture.actions.map(\.name)).isSuperset(of: ["Rotate Left", "Rotate Right"]))
        try picture.perform("Rotate Left")
        try await wait(for: angle) { $0 == .pi }
    }

    @Test(.voiceOver) func eachModeHasItsSidebar() async throws {
        for (mode, count) in [(AppMode.graph, 1), (.fractal, 2)] {
            let window = try await open(ContentView(mode: mode).frame(width: 800, height: 600))
            defer { window.close() }
            if mode == .fractal {
                // Only this page has fields.
                let isPage: (SpokenElement) -> Bool = { $0.role == "AXRadioButton" && $0.label == "Julia Set" }
                try await wait(for: { window.spokenElements.contains(where: isPage) }) { $0 }
                window.spokenElements.first(where: isPage)?.press()
            }
            try await wait(for: {
                window.textFields.count { $0.isEnabled && !$0.isHiddenOrHasHiddenAncestor }
            }) { $0 == count }
        }
    }
}
