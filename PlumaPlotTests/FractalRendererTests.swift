import AppKit
import Testing
@testable import PlumaPlot

struct FractalRendererTests {
    private func isInside(_ set: FractalSet, _ x: Double, _ y: Double) -> Bool {
        set.escapeTime(x: x, y: y, steps: 2000) == nil
    }

    private func request(
        _ set: FractalSet, size: CGSize = CGSize(width: 80, height: 60), displayScale: Double = 1
    ) -> FractalRequest {
        FractalRequest(set, size: size, displayScale: displayScale, steps: 300)
    }

    /// The sum of the three colors.
    private func brightness(of picture: NSBitmapImageRep, x: Int, y: Int) throws -> Double {
        let color = try #require(picture.colorAt(x: x, y: y))
        return color.redComponent + color.greenComponent + color.blueComponent
    }

    @Test(arguments: [(0.0, 0.0), (-1, 0), (-2, 0), (0, 1), (0.25, 0), (-1.7549, 0), (-0.12, 0.74)])
    func insideMandelbrot(x: Double, y: Double) {
        #expect(isInside(.mandelbrot, x, y))
    }

    @Test(arguments: [(1.0, 0.0), (0.5, 0), (0.26, 0), (-2.01, 0), (0, 1.1), (-0.75, 0.05)])
    func outsideMandelbrot(x: Double, y: Double) {
        #expect(!isInside(.mandelbrot, x, y))
    }

    @Test func juliaOfZeroIsTheUnitDisk() {
        let set = FractalSet.julia(c: .zero)
        for angle in stride(from: 0.0, to: 6.2, by: 0.3) {
            #expect(isInside(set, 0.99 * cos(angle), 0.99 * sin(angle)))
            #expect(!isInside(set, 1.01 * cos(angle), 1.01 * sin(angle)))
        }
    }

    @Test func setsAreSymmetric() {
        let julia = FractalSet.julia(c: Complex(re: -0.8, im: 0.156))
        for index in 0..<50 {
            let x = -1.5 + Double(index) * 0.06, y = 0.03 + Double(index % 7) * 0.1
            #expect(FractalSet.mandelbrot.escapeTime(x: x, y: y, steps: 500)
                == FractalSet.mandelbrot.escapeTime(x: x, y: -y, steps: 500))
            #expect(julia.escapeTime(x: x, y: y, steps: 500)
                == julia.escapeTime(x: -x, y: -y, steps: 500))
        }
    }

    /// Without steps in the colors, however many whole steps it takes.
    @Test func escapeTimeIsSmooth() throws {
        var previous = try #require(FractalSet.mandelbrot.escapeTime(x: 1, y: 0, steps: 500))
        for x in stride(from: 1.0, through: 0.4, by: -0.001) {
            let time = try #require(FractalSet.mandelbrot.escapeTime(x: x, y: 0, steps: 500))
            #expect(abs(time - previous) < 0.1)
            previous = time
        }
    }

    /// More steps only decide about more points.
    @Test func detailKeepsColors() {
        let few = FractalSet.mandelbrot.escapeTime(x: 0.3, y: 0.02, steps: 100)
        #expect(few != nil)
        #expect(few == FractalSet.mandelbrot.escapeTime(x: 0.3, y: 0.02, steps: 10_000))
    }

    @Test(arguments: [1e3, 1e150, 1e300, .greatestFiniteMagnitude])
    func hugeValuesEscape(value: Double) throws {
        for set in [FractalSet.mandelbrot, .julia(c: Complex(re: value, im: -value))] {
            let time = try #require(set.escapeTime(x: value, y: value, steps: 100))
            #expect(time.isFinite && time >= 0)
        }
    }

    @Test func pixelsAreDistinctAtTheZoomLimit() {
        let size = CGSize(width: 800, height: 600)
        var viewport = FractalSet.mandelbrot.home(in: size)
        let home = viewport.scale
        viewport.center(on: CGPoint(x: -1.7, y: 0.9))
        viewport.zoom(by: 1e30)
        #expect(viewport.scale / home > 5e11)
        let points = (0..<20).map {
            viewport.mathPoint(at: CGPoint(x: 700 + Double($0) / 2, y: 20 + Double($0) / 2), in: size)
        }
        #expect(Set(points.map(\.x)).count == 20)
        #expect(Set(points.map(\.y)).count == 20)
    }

    @Test func homeShowsTheWholeSet() {
        for size in [CGSize(width: 200, height: 900), CGSize(width: 900, height: 200)] {
            let viewport = FractalSet.mandelbrot.home(in: size)
            for (x, y) in [(-2.0, 0.0), (0.47, 0), (-0.12, 1.12), (-0.12, -1.12)] {
                let point = viewport.screenPoint(x: x, y: y, in: size)
                #expect(CGRect(origin: .zero, size: size).contains(point))
            }
        }
        // Before there is a size.
        #expect(FractalSet.mandelbrot.home(in: .zero).scale > 0)
    }

    @Test(arguments: [1, 4]) func pictureIsBlackInside(blockSize: Int) async throws {
        let request = request(.mandelbrot, displayScale: 2)
        let image = try #require(await FractalRenderer.image(for: request, blockSize: blockSize))
        #expect(image.width == 160 / blockSize && image.height == 120 / blockSize)
        let picture = NSBitmapImageRep(cgImage: image)

        func brightness(x: Double, y: Double) throws -> Double {
            let point = request.viewport.screenPoint(x: x, y: y, in: request.size)
            return try self.brightness(
                of: picture, x: Int(point.x * 2) / blockSize, y: Int(point.y * 2) / blockSize
            )
        }
        #expect(try brightness(x: 0, y: 0) == 0)
        #expect(try brightness(x: -1, y: 0) == 0)
        #expect(try brightness(x: 0.6, y: 0.6) > 0)
    }

    /// The imaginary axis points up.
    @Test func pictureIsUpright() async throws {
        let request = request(.julia(c: .zero), size: CGSize(width: 60, height: 60))
        var moved = request
        moved.viewport.center(on: CGPoint(x: 0, y: 1))
        let picture = NSBitmapImageRep(
            cgImage: try #require(await FractalRenderer.image(for: moved, blockSize: 1))
        )
        #expect(try brightness(of: picture, x: 30, y: 5) > 0)
        #expect(try brightness(of: picture, x: 30, y: 45) == 0)
    }

    /// A quarter turn has the same points, in other places. The real axis points up.
    @Test func turnedPictureHasTheSamePixels() async throws {
        func pixels(_ request: FractalRequest) async throws -> [UInt32] {
            try #require(await FractalRenderer.processorImage(for: request, blockSize: 1)).pixels()
        }
        let side = 60
        let request = request(.mandelbrot, size: CGSize(width: side, height: side))
        var turned = request
        turned.viewport.turn(to: .pi / 2)
        let before = try await pixels(request), after = try await pixels(turned)
        var differences = 0
        for row in 0..<side {
            for column in 0..<side where after[(side - 1 - column) * side + row] != before[row * side + column] {
                differences += 1
            }
        }
        // Rounding may decide about a few at the edge.
        #expect(differences < 20 && after != before)
    }

    @Test func turnedPixelsAreDistinctAtTheZoomLimit() throws {
        var request = request(.mandelbrot)
        request.viewport.center(on: CGPoint(x: -1.7, y: 0.9))
        request.viewport.zoom(by: 1e30)
        request.viewport.turn(to: .pi / 4)
        let grid = try #require(FractalGrid(request, blockSize: 1))
        let points = (0..<20).map { grid.point(column: $0, row: 0) }
        #expect(Set(points.map(\.x)).count == 20 && Set(points.map(\.y)).count == 20)
    }

    @Test func cancelledPictureIsDropped() async {
        let request = request(.mandelbrot, size: CGSize(width: 2000, height: 1500))
        let task = Task { await FractalRenderer.image(for: request, blockSize: 1) }
        task.cancel()
        #expect(await task.value == nil)
    }

    @Test func colorsRepeatWithoutASeam() {
        func color(_ palette: FractalPalette, at time: Double) -> UInt32 {
            palette.colors[FractalPalette.index(at: FractalEscape(time: time))]
        }
        for palette in FractalPalette.all {
            for index in 0..<4000 {
                let time = Double(index) * 0.5
                let (one, other) = (color(palette, at: time), color(palette, at: time + 0.01))
                for shift in [0, 8, 16] {
                    let change = Int(one >> shift & 0xFF) - Int(other >> shift & 0xFF)
                    #expect(abs(change) < 24, "\(palette.name) at \(time)")
                }
            }
        }
    }

    // MARK: Themes

    /// Red, green and blue at even distances along a theme.
    private func samples(_ palette: FractalPalette) -> [[Double]] {
        stride(from: 0, to: palette.colors.count, by: 32).map { index in
            [16, 8, 0].map { Double(palette.colors[index] >> $0 & 0xFF) }
        }
    }

    @Test func themesHaveTheirOwnNames() {
        #expect(FractalPalette.all.count >= 30)
        #expect(Set(FractalPalette.all.map(\.name)).count == FractalPalette.all.count)
        #expect(FractalPalette.all[0].name == "Dusk")
    }

    /// Otherwise the details would blend into each other.
    @Test func themesHaveLightAndDark() {
        for palette in FractalPalette.all {
            let brightness = samples(palette).map { 0.299 * $0[0] + 0.587 * $0[1] + 0.114 * $0[2] }
            #expect(brightness.max()! - brightness.min()! > 100, "\(palette.name)")
        }
    }

    @Test func themesLookDifferent() {
        let all = FractalPalette.all
        for (index, one) in all.enumerated() {
            for other in all[(index + 1)...] {
                let differences = zip(samples(one), samples(other)).map { one, other in
                    zip(one, other).map { abs($0 - $1) }.max()!
                }
                let average = differences.reduce(0, +) / Double(differences.count)
                #expect(average > 30, "\(one.name) and \(other.name)")
            }
        }
    }
}
