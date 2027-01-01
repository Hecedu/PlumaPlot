import AppKit
import SwiftUI
import Testing
@testable import PlumaPlot

/// The window has no title bar, so its top has to move it.
@MainActor @Suite(.serialized, .takesTurnsWithWindows) final class WindowTests {
    private static let size = NSSize(width: 1100, height: 700)

    private final class DragWindow: NSWindow {
        var wasMoved = false

        override func performDrag(with event: NSEvent) { wasMoved = true }
    }

    private let window = DragWindow(size: size, styleMask: [.titled, .fullSizeContentView])

    init() async throws {
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.show(ContentView())
        try await updateWindows(for: .milliseconds(400))
    }

    isolated deinit { window.close() }

    /// Presses the mouse at a point measured from the top left, and moves it before letting go.
    private func drag(x: Double, y: Double, step: Double) async throws {
        let types = [NSEvent.EventType.leftMouseDown, .leftMouseDragged, .leftMouseDragged, .leftMouseUp]
        for (index, type) in types.enumerated() {
            let location = NSPoint(x: x + step * Double(index), y: Self.size.height - y)
            window.sendEvent(try .mouse(type, at: location, in: window))
            try await updateWindows(for: .milliseconds(30))
        }
        try await updateWindows(for: .milliseconds(200))
    }

    @Test(arguments: [(200.0, 14.0, true), (600, 14, true), (200, 60, false)])
    func topOfGraphMovesWindow(x: Double, y: Double, isMoved: Bool) async throws {
        try await drag(x: x, y: y, step: 8)
        #expect(window.wasMoved == isMoved)
    }

    /// As high as a title bar, in all modes. The sidebar starts below it.
    @Test(arguments: AppMode.allCases) func topOfSidebarMovesWindow(mode: AppMode) async throws {
        window.show(ContentView(mode: mode))
        try await updateWindows(for: .milliseconds(400))
        let height = try #require(window.contentView).safeAreaInsets.top
        #expect(height > 20)
        try await drag(x: 950, y: height / 2, step: 8)
        #expect(window.wasMoved)
    }

    /// Like that of a title bar. What scrolls ends there, rather than going on behind it.
    @Test(arguments: AppMode.allCases) func sidebarHasABorderAtTheTop(mode: AppMode) async throws {
        // Pictures of views have white lines, which only show on a dark background.
        window.appearance = NSAppearance(named: .darkAqua)
        window.show(ContentView(mode: mode))
        try await updateWindows(for: .milliseconds(400))
        let view = try #require(window.contentView), top = view.safeAreaInsets.top
        let lists = view.views(of: NSScrollView.self).map { $0.convert($0.bounds, to: nil) }
            .filter { $0.minX >= 800 && $0.width > 250 && $0.height > 300 }
        #expect(!lists.isEmpty)
        // The pages for fractals are switched in between, which stays in place.
        let switcherHeight = mode == .fractal ? 49.0 : 0
        #expect(lists.contains { abs(Self.size.height - $0.maxY - top - 1 - switcherHeight) < 0.5 }, "\(lists)")
        #expect(lists.allSatisfy { list in
            [0, switcherHeight].contains { abs(Self.size.height - list.maxY - top - 1 - $0) < 0.5 }
        }, "\(lists)")

        let picture = try view.picture(), scale = Double(picture.pixelsWide) / Self.size.width
        func brightness(_ y: Double) -> Double {
            Double(picture.colorAt(x: Int(950 * scale), y: Int(y * scale))?.brightnessComponent ?? 0)
        }
        #expect(brightness(top + 0.5) > brightness(top - 6) + 0.05)
    }

    /// Just below where a title bar would be.
    @Test func firstRowTakesClicks() async throws {
        let top = try #require(window.contentView).safeAreaInsets.top
        let field = try #require(window.textFields.first)
        #expect(Self.size.height - field.convert(field.bounds, to: nil).maxY > top)
        try await drag(x: 1069, y: top + 22, step: 0)
        #expect(window.textFields.isEmpty)
        #expect(!window.wasMoved)
    }

    // MARK: Sidebar

    /// Where the y-axis is drawn, and the middle of what the sidebar leaves in view at that moment.
    private func axis() throws -> (place: Double, middle: Double) {
        let picture = try #require(window.contentView).picture()
        let input = try #require(window.graphInputs.first)
        let scale = Double(picture.pixelsWide) / Self.size.width
        /// Between the lines of the grid and the numbers, the axis is the darkest in each row.
        func brightness(_ x: Int) -> Double {
            [205.0, 270, 447].reduce(0) { sum, y in
                sum + (picture.colorAt(x: x, y: Int(y * scale))?.redComponent ?? 1)
            }
        }
        let columns = 0..<Int(input.frame.width * scale)
        let darkest = try #require(columns.min { brightness($0) < brightness($1) })
        return ((Double(darkest) + 0.5) / scale, input.frame.width / 2)
    }

    /// The origin follows the middle of the part in view at every step of the sidebar, and doesn't jump
    /// there at the end.
    @Test(.timeLimit(.minutes(2))) func graphStaysCenteredWhileTheSidebarSlides() async throws {
        window.appearance = NSAppearance(named: .aqua)
        try await updateWindows(for: .milliseconds(200))
        // The system skips steps while other tests keep the processor busy.
        var stepCounts: [Double: Int] = [:]
        for _ in 0..<8 where stepCounts.isEmpty || stepCounts.values.contains(where: { $0 <= 4 }) {
            for (button, start, end) in [(868.0, 400.0, 550.0), (1072, 550, 400)] {
                let before = try axis()
                #expect(abs(before.place - start) < 1.5 && before.middle == start)
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    window.sendEvent(try .mouse(type, at: NSPoint(x: button, y: 28), in: window))
                    // As long as a real click. Without it, the system can skip the slide after the picture above.
                    if type == .leftMouseDown { try await updateWindows(for: .milliseconds(100)) }
                }
                var places: [Double] = []
                let clock = ContinuousClock.now
                while ContinuousClock.now - clock < .seconds(1.2) {
                    try await updateWindows(for: .milliseconds(8))
                    let (place, middle) = try axis()
                    #expect(abs(place - middle) < 1.5, "at \(place), not \(middle)")
                    if places.last != place { places.append(place) }
                }
                stepCounts[button] = max(stepCounts[button] ?? 0, places.count)
                #expect(places == (end > start ? places.sorted() : places.sorted(by: >)), "\(places)")
                #expect(abs(try #require(places.last) - end) < 1.5)
            }
        }
        #expect(stepCounts.values.allSatisfy { $0 > 4 }, "\(stepCounts)")
    }

    // MARK: Controls

    /// The colors in a part of the graph that has no controls. One if it is empty.
    private func colorCount() throws -> Int {
        let view = try #require(window.contentView), picture = try view.picture()
        let scale = Double(picture.pixelsWide) / view.bounds.width
        var colors: Set<NSColor> = []
        for x in Int(250 * scale)..<Int(600 * scale) {
            for y in Int(200 * scale)..<Int(500 * scale) {
                if let color = picture.colorAt(x: x, y: y) { colors.insert(color) }
            }
        }
        return colors.count
    }

    /// Next to the zoom buttons.
    @Test func gridButtonHidesAndShowsTheGrid() async throws {
        #expect(try colorCount() > 1)
        try await drag(x: 152, y: 672, step: 0)
        #expect(try colorCount() == 1)
        try await drag(x: 152, y: 672, step: 0)
        #expect(try colorCount() > 1)
    }

    /// Below the window's buttons, at the same place in all modes.
    @Test func modeSwitchIsAtTheTopLeft() async throws {
        let y = try #require(window.contentView).safeAreaInsets.top + 28
        #expect(window.graphInputs.count == 1)
        try await drag(x: 76, y: y, step: 0)
        #expect(try colorCount() > 1)
        #expect(window.graphInputs.count == 1)
        try await drag(x: 130, y: y, step: 0)
        // The large picture and the small one.
        #expect(window.graphInputs.count == 2)
        try await drag(x: 40, y: y, step: 0)
        #expect(window.graphInputs.count == 1)
        #expect(!window.wasMoved)
    }
}
