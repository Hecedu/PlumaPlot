import CoreGraphics
import Foundation
import Testing
@testable import PlumaPlot

struct GraphGeometryTests {
    let size = CGSize(width: 800, height: 600)

    func curves(_ text: String, viewport: GraphViewport = GraphViewport()) throws -> [[CGPoint]] {
        let expression = try MathExpression(parsing: text)
        return CurveSampler(viewport: viewport, size: size).segments(for: expression)
    }

    // MARK: Viewport

    @Test func originIsCenteredAndYPointsUp() {
        let viewport = GraphViewport()
        #expect(viewport.screenPoint(x: 0, y: 0, in: size) == CGPoint(x: 400, y: 300))
        #expect(viewport.screenPoint(x: 0, y: 1, in: size).y < 300)
    }

    @Test func panningMovesContentWithThePointer() {
        var viewport = GraphViewport()
        viewport.pan(by: CGSize(width: 30, height: 20))
        #expect(viewport.screenPoint(x: 0, y: 0, in: size) == CGPoint(x: 430, y: 320))
    }

    @Test func zoomKeepsThePointUnderThePointerFixed() {
        var viewport = GraphViewport()
        let anchor = CGPoint(x: 650, y: 120)
        let before = viewport.mathPoint(at: anchor, in: size)
        viewport.zoom(by: 2.5, around: anchor, in: size)
        let after = viewport.mathPoint(at: anchor, in: size)
        #expect(abs(before.x - after.x) < 1e-9)
        #expect(abs(before.y - after.y) < 1e-9)
    }

    @Test func zoomIsBounded() {
        var viewport = GraphViewport()
        for _ in 0..<500 { viewport.zoom(by: 2) }
        #expect(viewport.scale == GraphViewport.scaleRange.upperBound)
        for _ in 0..<500 { viewport.zoom(by: 0.5) }
        #expect(viewport.scale == GraphViewport.scaleRange.lowerBound)
    }

    // MARK: Grid

    @Test(arguments: [0.001, 0.37, 1, 42, 60, 99, 12_345])
    func gridStepsAreRoundAndReadablySpaced(scale: Double) {
        let grid = GridSpacing(scale: scale)
        let leading = grid.major / pow(10, floor(log10(grid.major) + 1e-9))
        #expect([1.0, 2, 5].contains { abs($0 - leading) < 1e-6 })
        #expect(grid.major * scale >= GridSpacing.minimumMajorSpacing - 1e-6)
        #expect(grid.major * scale <= GridSpacing.minimumMajorSpacing * 2.5 + 1e-6)
    }

    @Test func gridLabelsUseOnlyTheNeededDecimals() {
        #expect(GridSpacing(major: 0.5).label(for: 1.5) == "1.5")
        #expect(GridSpacing(major: 2).label(for: -4) == "-4")
        #expect(GridSpacing(major: 0.02).label(for: 0.1 + 0.2) == "0.30")
    }

    // MARK: Curves

    @Test func continuousCurvesAreOnePiece() throws {
        for text in ["x", "x^3", "sin(x)", "cbrt(x)", "abs(x)", "100x"] {
            #expect(try curves(text).count == 1, "\(text)")
        }
    }

    @Test func curvePassesThroughExpectedPoints() throws {
        let points = try #require(try curves("x").first)
        #expect(points.allSatisfy { abs(($0.x - 400) - (300 - $0.y)) < 1e-6 })
        #expect(points.first?.x == 0)
        #expect(points.last?.x == 800)
    }

    @Test func curvesBreakAtPolesAndJumps() throws {
        #expect(try curves("1/x").count == 2)
        #expect(try curves("1/(x-0.123)").count == 2)
        // 800 points at 60 per unit shows x in ±6.67: poles at ±π/2 and ±3π/2.
        #expect(try curves("tan(x)").count == 5)
        #expect(try curves("sign(x-0.123)").count == 2)
    }

    @Test func curvesReachTheEdgeOfTheirDomain() throws {
        // A radius-2.003 half circle must come all the way down to the axis at both ends.
        let circle = try curves("sqrt(2.003^2 - x^2)")
        #expect(circle.count == 1)
        #expect(abs(try #require(circle.first?.first).y - 300) < 0.5)
        #expect(abs(try #require(circle.first?.last).y - 300) < 0.5)
    }

    @Test func functionsOfYAreDrawnSideways() throws {
        // x = y² opens to the right, passing through (1, 1) and (1, -1).
        let parabola = try #require(try curves("x = y^2").first)
        #expect(parabola.allSatisfy { point in
            let (x, y) = ((point.x - 400) / 60, (300 - point.y) / 60)
            return abs(x - y * y) < 1e-6
        })
        let line = try #require(try curves("x = 3").first)
        #expect(line.allSatisfy { abs($0.x - 580) < 1e-6 })
        #expect(line.first?.y == 0)
        #expect(line.last?.y == 600)
    }

    @Test func nowhereDefinedFunctionsDrawNothing() throws {
        #expect(try curves("sqrt(-1 - x^2)").isEmpty)
    }
}
