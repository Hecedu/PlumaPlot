import CoreGraphics
import Foundation
import Testing
@testable import PlumaPlot

@MainActor struct ContourUpdaterTests {
    private let id = UUID()

    private func finder(_ text: String, x: Double = 0, zoom: Double = 1) throws -> ContourFinder {
        try contourFinder(text, viewport: GraphViewport(center: CGPoint(x: x, y: 0), scale: 60 * zoom))
    }

    private func waitForRest(of updater: ContourUpdater) async throws {
        while updater.isUpdating { try await Task.sleep(for: .milliseconds(2)) }
    }

    @Test(.timeLimit(.minutes(2))) func lastContourStaysUntilTheNextIsFound() async throws {
        let updater = ContourUpdater(cache: ContourCache())
        let first = try finder("x^2 + y^2 = 2"), second = try finder("x^2 + y^2 = 2", x: 1)
        updater.update(to: [id: first])
        try await waitForRest(of: updater)
        #expect(updater.found[id]?.request == first)

        updater.update(to: [id: second])
        // The interface doesn't have to wait for it.
        #expect(updater.found[id]?.request == first)
        try await waitForRest(of: updater)
        #expect(updater.found[id]?.request == second)
        #expect(updater.found[id]?.result.segments.isEmpty == false)
    }

    @Test(.timeLimit(.minutes(2))) func endsWithTheLastView() async throws {
        let updater = ContourUpdater(cache: ContourCache())
        for index in 0..<20 {
            updater.update(to: [id: try finder("x^2 + y^2 = 3", x: Double(index) * 0.01)])
            try await Task.sleep(for: .milliseconds(1))
        }
        try await waitForRest(of: updater)
        #expect(updater.found[id]?.request == (try finder("x^2 + y^2 = 3", x: 0.19)))
    }

    @Test(.timeLimit(.minutes(2))) func removedFunctionsAreDropped() async throws {
        let updater = ContourUpdater(cache: ContourCache()), other = UUID()
        updater.update(to: [id: try finder("x + y = 1"), other: try finder("x + y = 2")])
        try await waitForRest(of: updater)
        #expect(updater.found.count == 2)
        updater.update(to: [other: try finder("x + y = 2")])
        #expect(Array(updater.found.keys) == [other])

        // Also one that is still being looked for.
        updater.update(to: [id: try finder("x + y = 3"), other: try finder("x + y = 2")])
        updater.update(to: [other: try finder("x + y = 2")])
        try await waitForRest(of: updater)
        #expect(Array(updater.found.keys) == [other])
    }

    /// So that tracing right after that doesn't have to look for it again.
    @Test(.timeLimit(.minutes(2))) func contoursAreShared() async throws {
        let cache = ContourCache(), finder = try finder("x^2 + y^2 = 5")
        let updater = ContourUpdater(cache: cache)
        #expect(cache.known(by: finder) == nil)
        updater.update(to: [id: finder])
        try await waitForRest(of: updater)
        #expect(cache.known(by: finder) != nil)
    }

    /// Until there is a new one, the last contour moves along with the rest of the graph.
    @Test func lastContourMovesWithTheView() throws {
        let finder = try finder("x + y = 1", x: 0.7, zoom: 2)
        let found = ContourUpdater.Found(request: finder, result: Contour())
        var viewport = finder.viewport
        #expect(found.transform(to: viewport, size: viewSize) == .identity)

        viewport.zoom(by: 1.3, around: CGPoint(x: 200, y: 50), in: viewSize)
        viewport.pan(by: CGSize(width: 31, height: -12))
        let newSize = CGSize(width: 900, height: 500)
        let transform = found.transform(to: viewport, size: newSize)
        for (x, y) in [(0.0, 0.0), (1.5, -2), (-3, 1)] {
            let moved = finder.viewport.screenPoint(x: x, y: y, in: viewSize).applying(transform)
            let expected = viewport.screenPoint(x: x, y: y, in: newSize)
            #expect(moved.distance(to: expected) < 1e-9)
        }
    }
}
