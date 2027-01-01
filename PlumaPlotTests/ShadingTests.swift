import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import PlumaPlot

/// The areas of a contour are found as thousands of small pieces. Drawing them takes far less time
/// when they are joined, and has to look the same.
struct ShadingTests {
    private func shading(areas: [CGRect] = [], shapes: [[CGPoint]] = []) -> Path {
        var contour = Contour(areas: areas, shapes: shapes)
        contour.joinAreas()
        return contour.shading
    }

    /// Clockwise from the top left, like the cells of the grid.
    private func square(_ x: Double, _ y: Double, size: Double = 4) -> [CGPoint] {
        [
            CGPoint(x: x, y: y), CGPoint(x: x + size, y: y),
            CGPoint(x: x + size, y: y + size), CGPoint(x: x, y: y + size),
        ]
    }

    private func cornerCount(_ path: Path) -> Int {
        var count = 0
        path.forEach { element in
            switch element {
            case .move, .line: count += 1
            default: break
            }
        }
        return count
    }

    @Test func neighborsBecomeOneShape() {
        let path = shading(shapes: [square(0, 0), square(4, 0), square(0, 4), square(4, 4)])
        #expect(cornerCount(path) == 4)
        #expect(path.boundingRect == CGRect(x: 0, y: 0, width: 8, height: 8))
    }

    @Test func stripsJoinCellsAndOtherStrips() {
        let path = shading(
            areas: [
                CGRect(x: 0, y: 0, width: 12, height: 4), CGRect(x: 4, y: 4, width: 8, height: 4),
            ],
            shapes: [square(0, 4)]
        )
        #expect(cornerCount(path) == 4)
        #expect(path.boundingRect == CGRect(x: 0, y: 0, width: 12, height: 8))
    }

    @Test func holesStayEmpty() {
        let ring = (0..<9).filter { $0 != 4 }.map {
            square(Double($0 % 3) * 4, Double($0 / 3) * 4)
        }
        let path = shading(shapes: ring)
        #expect(cornerCount(path) == 8)
        #expect(!path.contains(CGPoint(x: 6, y: 6)))
        #expect(path.contains(CGPoint(x: 2, y: 6)) && path.contains(CGPoint(x: 10, y: 10)))
    }

    /// Tiny shapes between the grid's points are found on their own, and may cover others.
    @Test func overlappingPiecesStayFilled() {
        let path = shading(shapes: [square(0, 0), square(2, 2), square(0, 0)])
        for point in [CGPoint(x: 1, y: 1), CGPoint(x: 3, y: 3), CGPoint(x: 5, y: 5)] {
            #expect(path.contains(point))
        }
        #expect(!path.contains(CGPoint(x: 5, y: 1)))
    }

    @Test func nothingToShadeStaysEmpty() {
        #expect(shading().isEmpty)
    }

    private func contour(_ text: String, zoom: Double) throws -> Contour {
        try PlumaPlotTests.contour(text, zoom: zoom, size: CGSize(width: 480, height: 360))
    }

    /// The equation has an area too.
    @Test(arguments: [
        ("y > x^2", 1), ("y >= sqrt(x)", 1), ("sin(x^2+y^2) > 0", 1), ("sin(x*y) > 0", 0.25),
        ("tan(x)*tan(y) > 1", 1), ("x^2 + y^2 < 0.001", 1), ("floor(x) = floor(y)", 1),
    ])
    func coversTheSameAsThePieces(text: String, zoom: Double) throws {
        let contour = try contour(text, zoom: zoom)
        let pieces = contour.areas.map { Path($0) } + contour.shapes.map { shape in
            Path { path in
                path.addLines(shape)
                path.closeSubpath()
            }
        }
        let joined = contour.shading.cgPath
        /// How much is covered at each pixel, from 0 to 255.
        func picture(_ draw: (CGContext) -> Void) throws -> [UInt8] {
            let context = try #require(CGContext(
                data: nil, width: 480, height: 360, bitsPerComponent: 8, bytesPerRow: 480,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ))
            // Each pixel is either in or out, so that edges between the pieces don't show.
            context.setShouldAntialias(false)
            context.setFillColor(gray: 1, alpha: 1)
            draw(context)
            let data = try #require(context.data).assumingMemoryBound(to: UInt8.self)
            return Array(UnsafeBufferPointer(start: data, count: 480 * 360))
        }
        let expected = try picture { context in
            for piece in pieces {
                context.addPath(piece.cgPath)
                context.fillPath()
            }
        }
        let actual = try picture { context in
            context.addPath(joined)
            context.fillPath()
        }
        #expect(expected.contains(255))
        let differentCount = zip(expected, actual).count { $0 != $1 }
        // Corners are rounded a little, which can tip a pixel right on an edge.
        #expect(differentCount <= 480 * 360 / 2000)
    }

    @Test func denseAreasHaveFarFewerCorners() throws {
        let contour = try contour("sin(x^2+y^2) > 0", zoom: 1)
        let count = 4 * contour.areas.count + contour.shapes.map(\.count).reduce(0, +)
        #expect(!contour.shading.isEmpty)
        #expect(cornerCount(contour.shading) < count / 3)
    }

    @Test func equationsWithoutAreasHaveNoShading() throws {
        #expect(try contour("x^2 + y^2 = 4", zoom: 1).shading.isEmpty)
    }
}
