import CoreGraphics
import Foundation
import Metal
import Testing
@testable import PlumaPlot

@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil)) struct FractalShaderTests {
    private static let size = CGSize(width: 301, height: 200)

    private func request(
        _ set: FractalSet, at center: Complex? = nil, zoom: Double = 1
    ) -> FractalRequest {
        var viewport = set.home(in: Self.size)
        if let center { viewport.center(on: CGPoint(x: center.re, y: center.im)) }
        viewport.zoom(by: zoom)
        return FractalRequest(
            set: set, viewport: viewport, size: Self.size, displayScale: 2,
            steps: FractalExplorer().steps(for: viewport), palette: FractalPalette.all[0]
        )
    }

    private func pixels(_ image: CGImage) throws -> [UInt32] {
        let data = try #require(image.dataProvider?.data) as Data
        return data.withUnsafeBytes { Array($0.bindMemory(to: UInt32.self)) }
    }

    /// The average difference of a color channel, of 255.
    private func difference(_ one: CGImage, _ other: CGImage) throws -> Double {
        #expect(one.width == other.width && one.height == other.height)
        let (one, other) = try (pixels(one), pixels(other))
        try #require(one.count == other.count)
        var sum = 0
        for (a, b) in zip(one, other) {
            for shift in [0, 8, 16] {
                sum += abs(Int(a >> shift & 0xFF) - Int(b >> shift & 0xFF))
            }
        }
        return Double(sum) / Double(one.count * 3)
    }

    /// Differs by less than half of what moving the picture by a quarter of a pixel does. That depends on
    /// how much there is to see.
    private func expectSamePicture(_ request: FractalRequest, blockSize: Int = 1) async throws {
        let shader = try #require(await FractalShader.load())
        #expect(FractalShader.canDraw(request, blockSize: blockSize))
        let image = try #require(await shader.image(for: request, blockSize: blockSize))
        let expected = try #require(
            await FractalRenderer.processorImage(for: request, blockSize: blockSize)
        )
        var moved = request
        let quarter = 0.25 * Double(blockSize) / request.displayScale
        moved.viewport.pan(by: CGSize(width: quarter, height: 0))
        let movedImage = try #require(
            await FractalRenderer.processorImage(for: moved, blockSize: blockSize)
        )
        let limit = try difference(movedImage, expected) / 2
        // Smooth pictures hardly change when moved, but rounding may still change a color by one.
        #expect(try difference(image, expected) < max(0.5, limit))
    }

    @Test(arguments: [1, 4]) func wholeSetsLookTheSame(blockSize: Int) async throws {
        try await expectSamePicture(request(.mandelbrot), blockSize: blockSize)
        for c in [Complex(re: -0.123, im: 0.745), Complex(re: 0, im: 1), Complex(re: -0.8, im: 0.156)] {
            try await expectSamePicture(request(.julia(c: c)), blockSize: blockSize)
        }
    }

    /// The last one is just before the processor takes over.
    @Test(arguments: [30.0, 1e3, 1e5, 1e7, 1.5e10])
    func detailsLookTheSame(zoom: Double) async throws {
        let spiral = Complex(re: -0.743643887037151, im: 0.131825904205330)
        try await expectSamePicture(request(.mandelbrot, at: spiral, zoom: zoom))
        #expect(!FractalShader.canDraw(
            request(.mandelbrot, at: spiral, zoom: 1.7e10), blockSize: 1
        ))
    }

    /// The edge of the heart, which is filled without trying. Rounded numbers would move it.
    @Test func edgeOfTheHeartIsExact() async throws {
        let angle = 1.0
        let edge = Complex(
            re: cos(angle) / 2 - cos(2 * angle) / 4, im: sin(angle) / 2 - sin(2 * angle) / 4
        )
        try await expectSamePicture(request(.mandelbrot, at: edge, zoom: 1e7))
    }

    @Test func processorDrawsTheRest() async throws {
        let deep = request(.mandelbrot, at: Complex(re: -0.75, im: 0.1), zoom: 1e30)
        let huge = request(.julia(c: Complex(re: 1e300, im: -1e300)))
        let far = request(.mandelbrot, at: Complex(re: 9e7, im: 0))
        for request in [deep, huge, far] {
            #expect(!FractalShader.canDraw(request, blockSize: 1))
            #expect(await FractalRenderer.image(for: request, blockSize: 1) != nil)
        }
    }

    @Test func cancelledPictureIsDropped() async throws {
        let shader = try #require(await FractalShader.load())
        let request = request(.mandelbrot)
        let task = Task { await shader.image(for: request, blockSize: 1) }
        task.cancel()
        #expect(await task.value == nil)
    }

    /// Instead of when it is all done, which would take minutes. It stops right away by itself, but can
    /// wait long for its turn among all the other tests.
    @Test(.timeLimit(.minutes(2))) func slowPictureStopsSoon() async throws {
        let shader = try #require(await FractalShader.load())
        // All inside, without a cycle to find early.
        var request = request(.julia(c: Complex(re: -0.390541, im: -0.586788)), zoom: 30)
        request.size = CGSize(width: 2000, height: 1500)
        request.steps = 500_000
        let task = Task { [request] in await shader.image(for: request, blockSize: 1) }
        try await Task.sleep(for: .milliseconds(200))
        let start = ContinuousClock.now
        task.cancel()
        #expect(await task.value == nil)
        #expect(ContinuousClock.now - start < .seconds(60))
    }

    @Test func nothingToDrawOn() async throws {
        let shader = try #require(await FractalShader.load())
        var request = request(.mandelbrot)
        request.size = .zero
        #expect(await shader.image(for: request, blockSize: 1) == nil)
    }
}
