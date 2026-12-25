import CoreGraphics
import Foundation
import Testing
@testable import PlumaPlot

struct FractalLayersTests {
    private static let size = CGSize(width: 400, height: 300)

    private func request(
        x: Double = 0, zoom: Double = 1, set: FractalSet = .mandelbrot, steps: Int = 300,
        palette: Int = 0, widening: Double = 1
    ) -> FractalRequest {
        var viewport = set.home(in: Self.size)
        viewport.zoom(by: zoom)
        viewport.center(on: CGPoint(x: x, y: 0))
        return FractalRequest(
            set: set, viewport: viewport, size: Self.size, displayScale: 2, steps: steps,
            palette: FractalPalette.all[palette]
        ).widened(by: widening)
    }

    private func layer(_ request: FractalRequest, blockSize: Int) throws -> FractalLayer {
        let grid = try #require(FractalGrid(request, blockSize: blockSize))
        let image = try #require(grid.image(pixels: Data(count: grid.columns * grid.rows * 4)))
        return FractalLayer(image: image, request: request, blockSize: blockSize)
    }

    /// As they are after a while at rest.
    private func fullLayers() throws -> FractalLayers {
        var layers = FractalLayers()
        layers.add(try layer(request(), blockSize: 1))
        layers.add(try layer(request(widening: 4), blockSize: 16))
        layers.add(try layer(request(widening: 1.5), blockSize: 4))
        return layers
    }

    @Test func sharpIsInFront() throws {
        let layers = try fullLayers()
        #expect(layers.visible(at: request().viewport).map(\.blockSize) == [16, 4, 1])
    }

    @Test func roughGoesBehindSharp() throws {
        var layers = try fullLayers()
        layers.add(try layer(request(x: 0.1, widening: 1.5), blockSize: 4))
        #expect(layers.visible(at: request(x: 0.1).viewport).map(\.blockSize) == [16, 4, 1])
        #expect(layers.rough?.request.viewport.center.x == 0.1)
        #expect(layers.sharp?.request.viewport.center.x == 0)
    }

    @Test func otherLookRemovesTheRest() throws {
        let others = [
            request(set: .julia(c: Complex(re: 0, im: 1))), request(palette: 1),
            // More detail.
            request(steps: 600),
        ]
        for other in others {
            var layers = try fullLayers()
            #expect(!layers.match(other))
            layers.add(try layer(other.widened(by: 1.5), blockSize: 4))
            #expect(layers.visible(at: other.viewport).map(\.blockSize) == [4])
        }
    }

    /// The number of steps rises along with the zoom, which isn't another look.
    @Test func zoomingKeepsTheRest() throws {
        #expect(try fullLayers().match(request(zoom: 2, steps: 400)))
    }

    @Test(arguments: [(3.9, [16, 4, 1]), (4.1, [16, 4]), (0.1, [16, 4, 1])])
    func stretchedSharpIsHidden(zoom: Double, visible: [Int]) throws {
        let layers = try fullLayers()
        #expect(layers.visible(at: request(zoom: zoom).viewport).map(\.blockSize) == visible)
    }

    /// Nothing to recognize.
    @Test func farAwayLayersAreHidden() throws {
        let layers = try fullLayers()
        #expect(layers.visible(at: request(zoom: 2000).viewport).isEmpty)
    }

    @Test func frameFollowsTheView() throws {
        let start = request()
        let one = try layer(start, blockSize: 1), wide = try layer(start.widened(by: 1.5), blockSize: 4)
        #expect(one.frame(on: start.viewport, in: Self.size) == CGRect(origin: .zero, size: Self.size))
        #expect(wide.frame(on: start.viewport, in: Self.size) == CGRect(x: -100, y: -75, width: 600, height: 450))

        var viewport = start.viewport
        viewport.pan(by: CGSize(width: 30, height: -20))
        let moved = one.frame(on: viewport, in: Self.size)
        #expect(abs(moved.minX - 30) < 1e-6 && abs(moved.minY + 20) < 1e-6)
    }

    /// Enough to get a new one before the old one runs out.
    @Test func backdropRunsOut() throws {
        let layers = try fullLayers()
        #expect(layers.backdropHasRoom(for: request()))
        #expect(layers.backdropHasRoom(for: request(zoom: 0.7)))
        #expect(!layers.backdropHasRoom(for: request(zoom: 0.4)))
        #expect(!layers.backdropHasRoom(for: request(x: 6)))
        #expect(!FractalLayers().backdropHasRoom(for: request()))
    }
}
