import AppKit
import SwiftUI
import Testing
@testable import PlumaPlot

/// Contours are found while the graph moves on. What is on screen has to be right all the same.
@MainActor @Suite(.serialized, .takesTurnsWithWindows) struct MovingContourTests {
    private static let size = CGSize(width: 400, height: 300)

    @Observable final class Model {
        var viewport = GraphViewport()
        let functions: [PlottedFunction]
        let contours = ContourUpdater()

        init(_ text: String) {
            functions = [PlottedFunction(text)]
        }
    }

    private struct Graph: View {
        @Bindable var model: Model

        var body: some View {
            GraphView(
                functions: model.functions, viewport: $model.viewport, isGridShown: false,
                contours: model.contours
            )
        }
    }

    private func open(_ model: Model) -> NSWindow {
        let window = NSWindow(size: Self.size, styleMask: [.borderless])
        window.contentView = NSHostingView(rootView: Graph(model: model))
        window.orderFrontRegardless()
        return window
    }

    private func picture(of window: NSWindow) throws -> NSBitmapImageRep {
        try #require(window.contentView).picture()
    }

    /// The same graph in a window that never moved.
    private func freshPicture(of text: String, in viewport: GraphViewport) throws -> NSBitmapImageRep {
        let model = Model(text)
        model.viewport = viewport
        let window = open(model)
        defer { window.close() }
        return try picture(of: window)
    }

    /// How many pixels look different, of every other row and column.
    private func difference(_ first: NSBitmapImageRep, _ second: NSBitmapImageRep) -> Int {
        var count = 0
        for x in stride(from: 0, to: first.pixelsWide, by: 2) {
            for y in stride(from: 0, to: first.pixelsHigh, by: 2) {
                guard let a = first.colorAt(x: x, y: y), let b = second.colorAt(x: x, y: y),
                      abs(a.redComponent - b.redComponent) > 0.1 else { continue }
                count += 1
            }
        }
        return count
    }

    /// Above the parabola and nowhere else, also while the last contour moves along with the view.
    @Test(.timeLimit(.minutes(2))) func areasAreShaded() throws {
        let model = Model("y > x^2 - 1"), window = open(model)
        defer { window.close() }
        /// From white to the color of the function, away from the axes and their numbers.
        func isShaded(x: Double, y: Double) throws -> Bool {
            let picture = try picture(of: window)
            let scale = Double(picture.pixelsWide) / Self.size.width
            let point = model.viewport.screenPoint(x: x, y: y, in: Self.size)
            func color(_ point: CGPoint) throws -> NSColor {
                try #require(picture.colorAt(x: Int(point.x * scale), y: Int(point.y * scale)))
            }
            let background = try color(model.viewport.screenPoint(x: 2.3, y: -1.3, in: Self.size))
            let place = try color(point)
            return abs(place.redComponent - background.redComponent) > 0.05
                || abs(place.greenComponent - background.greenComponent) > 0.05
        }
        #expect(try isShaded(x: 0.4, y: 1.4) && !isShaded(x: 2.4, y: 1.4))
        model.viewport.pan(by: CGSize(width: -30, height: 20))
        #expect(try isShaded(x: 0.4, y: 1.4) && !isShaded(x: 2.4, y: 1.4))
    }

    @Test(.timeLimit(.minutes(2)), arguments: ["x^2 + y^2 = 4", "y > x^2 - 1", "x^2 + y^2 = 0"])
    func contoursKeepUpWithTheView(text: String) async throws {
        let model = Model(text), window = open(model)
        defer { window.close() }
        let start = try picture(of: window)

        model.viewport.pan(by: CGSize(width: -60, height: 35))
        let moving = try picture(of: window)
        model.viewport.zoom(by: 0.5)
        try await updateWindows(for: .milliseconds(100))
        while model.contours.isUpdating { try await Task.sleep(for: .milliseconds(5)) }
        try await updateWindows(for: .milliseconds(100))
        let resting = try picture(of: window)
        #expect(model.contours.found.values.first?.request.viewport == model.viewport)

        #expect(difference(resting, try freshPicture(of: text, in: model.viewport)) < 20)
        #expect(difference(start, moving) > 0 && difference(moving, resting) > 0)
    }

    /// Before there is a new contour, the last one is where it belongs.
    @Test func lastContourMovesRightAway() throws {
        let model = Model("x^2 + y^2 = 1"), window = open(model)
        defer { window.close() }
        _ = try picture(of: window)
        model.viewport.pan(by: CGSize(width: -60, height: 35))
        let moving = try picture(of: window)
        // Nothing else had a chance to run.
        #expect(model.contours.found.values.allSatisfy { $0.request.viewport != model.viewport })

        #expect(difference(moving, try freshPicture(of: "x^2 + y^2 = 1", in: model.viewport)) < 20)
    }
}
