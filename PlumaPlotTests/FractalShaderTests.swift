import CoreGraphics
import Foundation
import Metal
import Testing
@testable import PlumaPlot

/// Slow, so it stays off the main thread, which the tests with windows need.
@Suite(.serialized, .enabled(if: MTLCreateSystemDefaultDevice() != nil))
nonisolated struct FractalShaderTests {
    private static let size = CGSize(width: 301, height: 200)

    private func request(
        _ set: FractalSet, at center: Complex? = nil, zoom: Double = 1, size: CGSize = Self.size
    ) -> FractalRequest {
        FractalRequest(set, at: center, zoom: zoom, size: size, displayScale: 2)
    }

    /// The average difference of a color channel, of 255.
    private func difference(_ one: CGImage, _ other: CGImage) throws -> Double {
        #expect(one.width == other.width && one.height == other.height)
        let (one, other) = try (one.pixels(), other.pixels())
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

    @Test(arguments: [30.0, 1e7, 1.5e10], [0.5, .pi / 2, -2.8])
    func turnedDetailsLookTheSame(zoom: Double, angle: Double) async throws {
        let spiral = Complex(re: -0.743643887037151, im: 0.131825904205330)
        var request = request(.mandelbrot, at: spiral, zoom: zoom)
        request.viewport.turn(to: angle)
        try await expectSamePicture(request)
        // Formulas have a shader of their own.
        guard zoom < 1e7, let rule = FractalFormula.famous.first(where: { $0.id == .tricorn })?.rule else { return }
        var other = self.request(FractalSet(rule: rule), at: Complex(re: -0.3, im: 0.6), zoom: zoom)
        other.viewport.turn(to: angle)
        try await expectSamePicture(other)
    }

    /// Next to where the first step is a division by 0, points come back from very far away.
    @Test(arguments: [1.0, 1e5, 1e9], [Complex.zero, Complex(re: -0.7937005259841, im: 0)])
    func newtonLooksTheSame(zoom: Double, middle: Complex) async throws {
        let newton = try #require(FractalFormula.famous.first { $0.id == .newton })
        try await expectSamePicture(request(.julia(newton.rule, c: newton.firstPoint), at: middle, zoom: zoom))
    }

    @Test(arguments: [1.0, 1e5]) func newtonsPointsLookTheSame(zoom: Double) async throws {
        let newton = try #require(FractalFormula.famous.first { $0.id == .newton })
        let place = Complex(re: 0.305, im: 1.592)
        try await expectSamePicture(request(FractalSet(rule: newton.rule), at: place, zoom: zoom))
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

    // MARK: Other formulas

    /// The processor takes long for these in builds without optimization.
    private static let smallSize = CGSize(width: 61, height: 40)

    /// With neighboring points at a distance.
    private func request(
        _ set: FractalSet, at center: Complex, distance: Double
    ) -> FractalRequest {
        let home = set.home(in: Self.smallSize)
        return request(
            set, at: center, zoom: 1 / (2 * distance * home.scale), size: Self.smallSize
        )
    }

    private static let ship = "(abs(re(z)) - i abs(im(z)))^2 + c"

    @Test(arguments: [("z^2 + c", 0.0), ("z^3 + c", 0), ("z^4 + c", 0), ("conj(z)^2 + c", 0), (ship, 0),
                      ("c z (1 - z)", 0.5), ("z^2 + 0.01/z^2 + c", 0.6), ("z^-2 + c", 0),
                      ("sqrt(z^4 + 1) + c", 0), ("abs(z) z + c", 0)])
    func formulasLookTheSame(text: String, start: Double) async throws {
        let whole = try FractalSet(formula: text, start: start)
        let julia = FractalSet.julia(whole.rule, c: Complex(re: -0.5, im: 0.5))
        for (set, blockSize) in [(whole, 1), (julia, 1), (julia, 4)] {
            try await expectSamePicture(request(set, size: Self.smallSize), blockSize: blockSize)
        }
    }

    @Test(arguments: [("c sin(z)", Double.pi / 2), ("c e^z", 0), ("c tan(z)", 0.5), ("z^c + c", 1),
                      ("ln(z) c + c", 1), ("cos(z) + c", 0), ("z^z + c", 0)])
    func functionsLookTheSame(text: String, start: Double) async throws {
        let set = try FractalSet(formula: text, start: start)
        try await expectSamePicture(request(set, at: Complex(re: 0.4, im: 0.1), distance: 0.000_401))
    }

    /// Somewhere on the edge of the set, where every digit counts.
    private func edge(of set: FractalSet) throws -> Complex {
        func isInside(_ point: Complex) -> Bool {
            set.escapeTime(x: point.re, y: point.im, steps: 2000) == nil
        }
        // From one of the points of a grid to the next.
        for row in 0..<20 {
            for column in 0..<20 {
                var one = Complex(re: 0.13 * Double(column) - 1.31, im: 0.11 * Double(row) + 0.07)
                var other = Complex(re: one.re + 0.13, im: one.im)
                let isOneInside = isInside(one)
                guard isOneInside != isInside(other) else { continue }
                for _ in 0..<50 {
                    let middle = Complex(re: (one.re + other.re) / 2, im: one.im)
                    if isInside(middle) == isOneInside { one = middle } else { other = middle }
                }
                return one
            }
        }
        throw NoEdge()
    }

    private struct NoEdge: Error {}

    /// Just before the processor takes over. Others are chaotic there, such as `c tan(z)`, so that any
    /// rounding changes them.
    @Test(arguments: [("c e^z", 0.0), ("cos(z) + c", 0), ("sinh(z) + c", 0), ("z^2 + tan(z) + c", 0),
                      ("z^2 arcsin(z) + c", 0.5), ("z^2 arccos(z) + c", 0.5), ("c z^2.5 + 1", 0)])
    func detailsOfFunctionsLookTheSame(text: String, start: Double) async throws {
        let set = try FractalSet(formula: text, start: start)
        var request = request(set, at: try edge(of: set), distance: 1.01e-10)
        // So many steps take the processor even longer.
        request.size = CGSize(width: 31, height: 20)
        // Otherwise there is nothing to compare.
        let image = try #require(await FractalRenderer.image(for: request, blockSize: 1))
        #expect(Set(try image.pixels()).count > 50)
        try await expectSamePicture(request)
    }

    @Test func processorTakesFunctionsFurtherIn() throws {
        let set = try FractalSet(formula: "sin(z) + c")
        let center = Complex(re: 0.4, im: 0.1)
        #expect(!FractalShader.canDraw(request(set, at: center, distance: 0.99e-10), blockSize: 1))
    }

    @Test func detailsOfOtherFormulasLookTheSame() async throws {
        let cubic = try FractalSet(formula: "z^3 + c")
        // Halfway between inside and outside, again and again.
        var inside = 0.0, outside = 1.0
        for _ in 0..<50 {
            let middle = (inside + outside) / 2
            if cubic.escapeTime(x: middle, y: middle, steps: 2000) == nil {
                inside = middle
            } else {
                outside = middle
            }
        }
        try await expectSamePicture(request(cubic, at: Complex(re: inside, im: inside), distance: 1e-9))

        // Other parts are chaotic, so that any rounding changes them.
        let ship = try FractalSet(formula: Self.ship)
        try await expectSamePicture(
            request(ship, at: Complex(re: -1.755, im: 0.03), distance: 0.1 / 122)
        )
    }

    /// As when typing. Only the last ones are kept.
    @Test func manyFormulasAreNoProblem() async throws {
        let shader = try #require(await FractalShader.load())
        for number in 0..<20 {
            var request = request(try FractalSet(formula: "z^2 + 0.00\(number + 10) z + c"))
            request.size = CGSize(width: 20, height: 20)
            #expect(await shader.image(for: request, blockSize: 1) != nil)
            #expect(shader.programCount <= 16)
        }
    }

    @Test(arguments: [("z^2 + 10000000 c", 0.0), ("z^2 + 0/0 + c", 0), ("z^2 + c", 1e9)])
    func processorTakesHugeConstants(text: String, start: Double) throws {
        let request = request(try FractalSet(formula: text, start: start))
        #expect(!FractalShader.canDraw(request, blockSize: 1))
    }

    /// Numbers too large for single precision that get small again.
    @Test(arguments: [("1/z^20 + c", false), ("sec(z) + c", false), ("ln(z^30) + c", false),
                      ("abs(e^z) + c", false), ("e^(e^z) + c", false), ("z^-8 + c", true), ("z^1000 + c", true),
                      ("(e^z - e^-z)/2 + c", true), ("i e^z + c", true)])
    func processorTakesHugeValues(text: String, isDrawn: Bool) async throws {
        let request = request(try FractalSet(formula: text, start: 0.3), size: Self.smallSize)
        #expect(FractalShader.canDraw(request, blockSize: 4) == isDrawn)
        if isDrawn { try await expectSamePicture(request, blockSize: 4) }
    }
}
