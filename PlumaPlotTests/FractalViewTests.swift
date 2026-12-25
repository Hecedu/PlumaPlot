import AppKit
import SwiftUI
import Testing
@testable import PlumaPlot

@MainActor @Suite(.serialized) struct FractalViewTests {
    private static let size = NSSize(width: 800, height: 600)

    @Observable final class Model {
        var explorer = FractalExplorer()
    }

    private struct Host: View {
        @Bindable var model: Model

        var body: some View { FractalView(explorer: $model.explorer) }
    }

    private func open(_ view: some View) async throws -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.contentViewController = NSHostingController(rootView: view)
        window.setContentSize(Self.size)
        // Not as the key window, which tests that type need to be.
        window.orderFront(nil)
        try await Task.sleep(for: .milliseconds(400))
        return window
    }

    /// At a point measured from the top left.
    private func event(
        _ type: NSEvent.EventType, x: Double, y: Double, clickCount: Int = 1, in window: NSWindow
    ) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(
            with: type, location: NSPoint(x: x, y: Self.size.height - y), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, clickCount: clickCount, pressure: 1
        ))
    }

    private func click(x: Double, y: Double, in window: NSWindow) async throws {
        let frameView = try #require(window.contentView?.superview)
        let input = frameView.hitTest(NSPoint(x: x, y: Self.size.height - y)) as? GraphInput.InputView
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try event(type, x: x, y: y, in: window)
            // The window keeps clicks from it while another app is in front, as is common while
            // testing.
            switch (input, type) {
            case (let input?, .leftMouseDown): input.mouseDown(with: event)
            case (let input?, _): input.mouseUp(with: event)
            case (nil, _): window.sendEvent(event)
            }
            try await Task.sleep(for: .milliseconds(30))
        }
        try await Task.sleep(for: .milliseconds(100))
    }

    /// That of the large picture, or of the small one on top.
    private func inputView(in view: NSView?, isSmall: Bool = false) -> GraphInput.InputView? {
        guard let view else { return nil }
        if let input = view as? GraphInput.InputView, (input.frame.width <= 200) == isSmall {
            return input
        }
        return view.subviews.lazy.compactMap { inputView(in: $0, isSmall: isSmall) }.first
    }

    private func fieldCount(in view: NSView?) -> Int {
        guard let view, !view.isHiddenOrHasHiddenAncestor else { return 0 }
        let isField = (view as? NSTextField).map { $0.isEditable && $0.isEnabled } ?? false
        return view.subviews.reduce(isField ? 1 : 0) { $0 + fieldCount(in: $1) }
    }

    @Test(.timeLimit(.minutes(1))) func onlyClicksPlaceThePoint() async throws {
        let model = Model()
        let window = try await open(Host(model: model))
        defer { window.close() }
        // Among many other tests, the layout can take a while.
        while inputView(in: window.contentView)?.frame.size != Self.size {
            try await Task.sleep(for: .milliseconds(20))
        }
        let input = try #require(inputView(in: window.contentView))
        let start = model.explorer.c

        input.mouseMoved(with: try event(.mouseMoved, x: 300, y: 400, in: window))
        #expect(model.explorer.c == start)
        // On the small picture.
        let small = try #require(inputView(in: window.contentView, isSmall: true))
        let corner = small.convert(CGPoint.zero, to: nil)
        try await click(x: corner.x + 20, y: Self.size.height - corner.y + 20, in: window)
        #expect(model.explorer.c == start)
        try await click(x: 200, y: 300, in: window)
        #expect(model.explorer.c != start)
    }

    /// Drags with the view under the pointer, which gets the mouse until it is released.
    private func drag(from start: CGPoint, to end: CGPoint, in window: NSWindow) throws {
        let frameView = try #require(window.contentView?.superview)
        let hit = frameView.hitTest(NSPoint(x: start.x, y: Self.size.height - start.y))
        let input = try #require(hit as? GraphInput.InputView)
        input.mouseDown(with: try event(.leftMouseDown, x: start.x, y: start.y, in: window))
        input.mouseDragged(with: try event(.leftMouseDragged, x: end.x, y: end.y, in: window))
        input.mouseUp(with: try event(.leftMouseUp, x: end.x, y: end.y, in: window))
    }

    @Test(.timeLimit(.minutes(1))) func pointCanBeDragged() async throws {
        let model = Model()
        let window = try await open(Host(model: model))
        defer { window.close() }
        while inputView(in: window.contentView)?.frame.size != Self.size
            || inputView(in: window.contentView, isSmall: true)?.frame.width != 200 {
            try await Task.sleep(for: .milliseconds(20))
        }
        try await click(x: 200, y: 300, in: window)
        try drag(from: CGPoint(x: 203, y: 300), to: CGPoint(x: 303, y: 350), in: window)
        let home = FractalSet.mandelbrot.home(in: Self.size)
        let mark = home.screenPoint(x: model.explorer.c.re, y: model.explorer.c.im, in: Self.size)
        #expect(abs(mark.x - 300) < 0.1 && abs(mark.y - 350) < 0.1)
        #expect(model.explorer.viewport(in: Self.size) == home)

        // The same point in the small picture.
        model.explorer.swap()
        try await Task.sleep(for: .milliseconds(300))
        let input = try #require(inputView(in: window.contentView, isSmall: true))
        let corner = input.convert(CGPoint.zero, to: nil)
        let small = input.frame.size, smallHome = FractalSet.mandelbrot.home(in: small)
        let start = smallHome.screenPoint(x: model.explorer.c.re, y: model.explorer.c.im, in: small)
        let (x, y) = (corner.x + start.x, Self.size.height - corner.y + start.y)
        try drag(from: CGPoint(x: x, y: y), to: CGPoint(x: x + 30, y: y - 20), in: window)
        let end = smallHome.screenPoint(x: model.explorer.c.re, y: model.explorer.c.im, in: small)
        #expect(abs(end.x - start.x - 30) < 0.1 && abs(end.y - start.y + 20) < 0.1)

        // Next to it, neither picture moves.
        let c = model.explorer.c, viewport = model.explorer.viewport(in: Self.size)
        try drag(
            from: CGPoint(x: corner.x + 10, y: Self.size.height - corner.y + 10),
            to: CGPoint(x: corner.x + 60, y: Self.size.height - corner.y + 60), in: window
        )
        #expect(model.explorer.c == c && model.explorer.viewport(in: Self.size) == viewport)
    }

    /// The small picture's frame, measured from the top left of the window. `nil` while hidden.
    private func thumbnailFrame(in window: NSWindow) -> CGRect? {
        guard let input = inputView(in: window.contentView, isSmall: true) else { return nil }
        let frame = input.convert(input.bounds, to: nil)
        return CGRect(
            x: frame.minX, y: Self.size.height - frame.maxY, width: frame.width, height: frame.height
        )
    }

    /// Waits for animations.
    private func waitForThumbnail(
        in window: NSWindow, sourceLocation: SourceLocation = #_sourceLocation,
        until isDone: (CGRect?) -> Bool
    ) async throws {
        let start = ContinuousClock.now
        while !isDone(thumbnailFrame(in: window)) {
            try #require(
                ContinuousClock.now - start < .seconds(8),
                "It is at \(String(describing: thumbnailFrame(in: window)))",
                sourceLocation: sourceLocation
            )
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    @Test(.timeLimit(.minutes(1))) func thumbnailCanBeDraggedToEachCorner() async throws {
        let model = Model()
        #expect(model.explorer.thumbnailCorner == .bottomLeft)
        model.explorer.thumbnailCorner = .topRight
        let window = try await open(Host(model: model))
        defer { window.close() }
        try await waitForThumbnail(in: window) { $0?.minX == 588 }
        let c = model.explorer.c, viewport = model.explorer.viewport(in: Self.size)
        // Below the title bar.
        let top = try #require(thumbnailFrame(in: window)).minY

        for (corner, target) in [
            (FractalCorner.bottomRight, CGPoint(x: 588, y: 394)), (.bottomLeft, CGPoint(x: 12, y: 394)),
            (.topLeft, CGPoint(x: 12, y: top)), (.topRight, CGPoint(x: 588, y: top)),
        ] {
            let input = try #require(inputView(in: window.contentView, isSmall: true))
            let start = try #require(thumbnailFrame(in: window))
            // A little short of it.
            let distance = CGSize(
                width: (target.x - start.minX) * 0.8, height: (target.y - start.minY) * 0.8
            )
            let point = CGPoint(x: start.minX + 10, y: start.minY + 10)
            input.mouseDown(with: try event(.leftMouseDown, x: point.x, y: point.y, in: window))
            let drag = try #require(CGEvent(
                mouseEventSource: nil, mouseType: .leftMouseDragged, mouseCursorPosition: .zero,
                mouseButton: .left
            ))
            drag.setIntegerValueField(.mouseEventDeltaX, value: Int64(distance.width))
            drag.setIntegerValueField(.mouseEventDeltaY, value: Int64(distance.height))
            input.mouseDragged(with: try #require(NSEvent(cgEvent: drag)))
            // Along with the pointer, before it is let go.
            try await waitForThumbnail(in: window) { frame in
                guard let frame else { return false }
                return abs(frame.minX - start.minX - distance.width) < 2
                    && abs(frame.minY - start.minY - distance.height) < 2
            }
            input.mouseUp(with: try event(.leftMouseUp, x: point.x, y: point.y, in: window))
            #expect(model.explorer.thumbnailCorner == corner)
            try await waitForThumbnail(in: window) { frame in
                guard let frame else { return false }
                return abs(frame.minX - target.x) < 0.1 && abs(frame.minY - target.y) < 0.1
            }
        }
        #expect(model.explorer.c == c && model.explorer.viewport(in: Self.size) == viewport)
    }

    @Test(.timeLimit(.minutes(1))) func hiddenThumbnailComesBackWhereItWas() async throws {
        let model = Model()
        model.explorer.thumbnailCorner = .bottomLeft
        let window = try await open(Host(model: model))
        defer { window.close() }
        try await waitForThumbnail(in: window) { $0?.minX == 12 }
        let frame = thumbnailFrame(in: window)

        model.explorer.isThumbnailHidden = true
        try await waitForThumbnail(in: window) { $0 == nil }
        // Where it was, only the button is in the way of the large picture.
        try await click(x: 150, y: 450, in: window)
        #expect(model.explorer.c.im != 0)

        model.explorer.isThumbnailHidden = false
        try await waitForThumbnail(in: window) { $0 == frame }
    }

    /// With the clock of the screen, unlike the tests of the input.
    @Test(.timeLimit(.minutes(1))) func holdingADoubleClickZooms() async throws {
        let model = Model()
        let window = try await open(Host(model: model))
        defer { window.close() }
        while inputView(in: window.contentView)?.frame.size != Self.size {
            try await Task.sleep(for: .milliseconds(20))
        }
        let input = try #require(inputView(in: window.contentView))
        let start = model.explorer.c
        let home = model.explorer.home(in: Self.size)
        let point = CGPoint(x: 200, y: 300)
        let target = home.mathPoint(at: point, in: Self.size)

        try await click(x: point.x, y: point.y, in: window)
        input.mouseDown(with: try event(
            .leftMouseDown, x: point.x, y: point.y, clickCount: 2, in: window
        ))
        #expect(model.explorer.c == start)
        while model.explorer.viewport(in: Self.size).scale < 2 * home.scale {
            try await Task.sleep(for: .milliseconds(10))
        }
        input.mouseUp(with: try event(.leftMouseUp, x: point.x, y: point.y, clickCount: 2, in: window))
        let viewport = model.explorer.viewport(in: Self.size)
        let end = viewport.mathPoint(at: point, in: Self.size)
        #expect(abs(end.x - target.x) < 1e-9 && abs(end.y - target.y) < 1e-9)

        try await Task.sleep(for: .milliseconds(200))
        #expect(model.explorer.viewport(in: Self.size) == viewport)
        #expect(model.explorer.c == start)
    }

    /// With the clock of the screen, unlike the tests of the explorer.
    @Test(.timeLimit(.minutes(1))) func wheelGlidesUntilItsGoal() async throws {
        let model = Model()
        let window = try await open(Host(model: model))
        defer { window.close() }
        while inputView(in: window.contentView)?.frame.size != Self.size {
            try await Task.sleep(for: .milliseconds(20))
        }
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

    @Test func eachModeHasItsSidebar() async throws {
        for (mode, count) in [(AppMode.graph, 1), (.fractal, 2)] {
            let window = try await open(ContentView(mode: mode).frame(width: 800, height: 600))
            #expect(fieldCount(in: window.contentView) == count)
            window.close()
        }
    }

    @Test(arguments: [0.5, 1.0 / 3, -0.743643887037151, 1e-5, -2e-9, 0, 3, 1e300])
    func numbersAreReadBack(value: Double) throws {
        let format = ConstantFormat()
        let result = try format.parseStrategy.parse(format.format(value))
        #expect(abs(result - value) <= 1e-9 * abs(value), "\(format.format(value))")
    }

    @Test func typedNumberIsUsedOnceConfirmed() {
        var draft = NumberDraft(0.1875)
        #expect(draft.text == "0.1875")
        // Nothing was typed.
        let unchanged = draft.confirm()
        #expect(unchanged == nil)

        draft.text = "1/4"
        let number = draft.confirm()
        #expect(number == 0.25)
        #expect(draft.text == "0.25")
        #expect(draft.message == nil)
    }

    /// What was typed stays, to correct it.
    @Test(arguments: ["0.3x+", "", "1/0"])
    func wrongNumberIsExplained(text: String) {
        var draft = NumberDraft(0.1875)
        draft.text = text
        let number = draft.confirm()
        #expect(number == nil)
        #expect(draft.text == text)
        #expect(draft.message?.isEmpty == false)

        // The point was moved in the meantime.
        draft.show(0.5)
        #expect(draft.text == "0.5")
        #expect(draft.message == nil)
    }

    @Test func constantsAreRead() throws {
        #expect(try ConstantFormat().parseStrategy.parse("1/4") == 0.25)
        #expect(throws: (any Error).self) { try ConstantFormat().parseStrategy.parse("x") }
        #expect(throws: (any Error).self) { try ConstantFormat().parseStrategy.parse("1/0") }
    }
}
