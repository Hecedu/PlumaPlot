import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import PlumaPlot

struct PlaneGridTests {
    private let size = CGSize(width: 800, height: 600)
    private var bounds: CGRect { CGRect(origin: .zero, size: size) }
    private let names = (re: CGSize(width: 30, height: 18), im: CGSize(width: 30, height: 18))

    /// About as wide as the digits of the font for numbers.
    private func measure(_ text: String) -> CGSize {
        CGSize(width: 6.5 * Double(text.count), height: 13)
    }

    private func viewport(re: Double, im: Double, width: Double, angle: Double = 0) -> GraphViewport {
        var viewport = FractalSet.mandelbrot.home(in: size)
        viewport.show(center: CGPoint(x: re, y: im), width: width, in: size)
        viewport.turn(to: angle)
        return viewport
    }

    private func numbers(of layout: PlaneGridLayout, in area: CGRect) -> [PlaneGridLayout.Number] {
        let names = layout.nameFrames(re: names.re, im: names.im, in: area)
        return layout.numbers(in: area, avoiding: [names.re, names.im], measure: measure)
    }

    private func overlap(_ frames: [CGRect]) -> Bool {
        frames.indices.contains { index in frames[..<index].contains { $0.intersects(frames[index]) } }
    }

    @Test func wholeSetHasLinesAtHalves() {
        let home = FractalSet.mandelbrot.home(in: size)
        let layout = PlaneGridLayout(viewport: home, size: size)
        #expect(layout.columns.map(\.value) == [-2, -1.5, -1, -0.5, 0, 0.5])
        #expect(layout.rows.map(\.value) == [-1, -0.5, 0, 0.5, 1])
        #expect(layout.columns.filter(\.isAxis).map(\.value) == [0])
        #expect(layout.rows.filter(\.isAxis).map(\.value) == [0])
        for column in layout.columns {
            #expect(abs(column.start.x - home.screenPoint(x: column.value, y: 0, in: size).x) < 1e-6)
        }
        for row in layout.rows {
            #expect(abs(row.start.y - home.screenPoint(x: 0, y: row.value, in: size).y) < 1e-6)
        }
        // All but the axes.
        let texts = numbers(of: layout, in: bounds).map(\.text)
        #expect(texts.sorted()
            == ["-0.5", "-0.5", "-1.0", "-1.0", "-1.5", "-2.0", "0.5", "0.5", "1.0"].sorted())
    }

    /// From all of a set to the last zoom, with numbers of up to 13 decimals.
    @Test(arguments: [3, 0.03, 1e-5, 1e-9, 1e-11, 3.2e-12])
    func numbersNeverOverlap(width: Double) {
        for (re, im) in [(-0.743643887037151, 0.131825904205330), (0.28, -0.0085), (0, 0)] {
            let layout = PlaneGridLayout(viewport: viewport(re: re, im: im, width: width), size: size)
            let numbers = numbers(of: layout, in: bounds)
            let names = layout.nameFrames(re: names.re, im: names.im, in: bounds)
            #expect(!overlap(numbers.map(\.frame) + [names.re, names.im]), "\(width) at \(re)")
            #expect(numbers.allSatisfy { bounds.contains($0.frame) })
            #expect(numbers.count >= 4)
            // Lines stay, also those without a number.
            #expect(layout.columns.count >= 4 && layout.rows.count >= 2)
        }
    }

    /// Numbers that differ have enough decimals to tell.
    @Test func numbersAreDistinct() {
        let deep = viewport(re: -0.743643887037151, im: 0.131825904205330, width: 3.2e-12)
        let layout = PlaneGridLayout(viewport: deep, size: size)
        let texts = numbers(of: layout, in: bounds).map(\.text)
        #expect(Set(texts).count == texts.count)
    }

    /// Lines next to each other would have the same number there, or none that an Int can count.
    @Test func farFromTheOriginThereAreNoLines() {
        let far = viewport(re: 1e8, im: -1e8, width: 3.2e-12)
        let layout = PlaneGridLayout(viewport: far, size: size)
        #expect(layout.columns.isEmpty && layout.rows.isEmpty)
        #expect(numbers(of: layout, in: bounds).isEmpty)
    }

    /// Behind the sidebar or the window's buttons they could not be read.
    @Test(arguments: [(-0.75, 0.0), (-0.75, 0.1), (0.3, -0.1), (0.3, 0.1)])
    func numbersAndNamesStayInTheirArea(re: Double, im: Double) {
        let area = CGRect(x: 0, y: 30, width: 500, height: 570)
        for width in [3.0, 0.1] {
            let layout = PlaneGridLayout(viewport: viewport(re: re, im: im, width: width), size: size)
            let names = layout.nameFrames(re: names.re, im: names.im, in: area)
            #expect(area.contains(names.re) && area.contains(names.im) && !names.re.intersects(names.im))
            let frames = numbers(of: layout, in: area).map(\.frame)
            #expect(!frames.isEmpty && frames.allSatisfy(area.contains))
        }
    }

    /// The small picture would hide a part of them, so that they look like other numbers.
    @Test func numbersStayClearOfTheSmallPicture() {
        let container = CGSize(width: 800, height: 570)
        let layout = PlaneGridLayout(viewport: viewport(re: -0.75, im: 0.1, width: 0.1), size: size)
        for corner in FractalCorner.allCases {
            let small = FractalThumbnail.frame(in: corner, of: container).offsetBy(dx: 0, dy: 30)
            #expect(small.size == CGSize(width: 200, height: 150))
            #expect(CGRect(x: 0, y: 30, width: 800, height: 570).contains(small))
            // Its buttons stay in the same corner.
            let buttons = FractalThumbnail.frame(in: corner, of: container, isHidden: true)
                .offsetBy(dx: 0, dy: 30)
            #expect(small.contains(buttons))
            #expect(corner.isLeft ? buttons.minX == small.minX : buttons.maxX == small.maxX)
            #expect(corner.isTop ? buttons.minY == small.minY : buttons.maxY == small.maxY)
            let area = CGRect(x: 0, y: 30, width: 800, height: 570 - FractalThumbnail.margins.bottom)
            let numbers = layout.numbers(in: area, avoiding: [small], measure: measure)
            #expect(numbers.count > 4 && !numbers.contains { $0.frame.intersects(small) })
            // Above the window's buttons.
            #expect(numbers.allSatisfy { $0.frame.maxY < 600 - 44 })
        }
    }

    // MARK: Turned

    private static let angles = Array(stride(from: -3.0, through: 3, by: 0.25)) + [-.pi / 2, .pi / 2, .pi]

    /// Lines go through all points with their value, from one edge to another.
    @Test(arguments: angles) func turnedLinesAreInPlace(angle: Double) {
        let viewport = viewport(re: -0.7, im: 0.2, width: 3, angle: angle)
        let layout = PlaneGridLayout(viewport: viewport, size: size)
        #expect(layout.columns.contains(where: \.isAxis) && layout.rows.contains(where: \.isAxis))
        for (lines, value) in [(layout.columns, \CGPoint.x), (layout.rows, \CGPoint.y)] {
            #expect(lines.count >= 4)
            for line in lines {
                for end in [line.start, line.end] {
                    #expect(abs(viewport.mathPoint(at: end, in: size)[keyPath: value] - line.value) < 1e-9)
                    #expect(!bounds.insetBy(dx: 1e-6, dy: 1e-6).contains(end))
                }
            }
        }
    }

    @Test(arguments: angles) func turnedNumbersNeverOverlap(angle: Double) {
        let area = CGRect(x: 0, y: 30, width: 500, height: 570)
        for (re, im) in [(0, 0), (-0.743643887037151, 0.131825904205330), (0.28, -0.0085), (0.4, 0.4)] {
            for width in [3, 0.1, 1e-5, 3.2e-12] {
                let viewport = viewport(re: re, im: im, width: width, angle: angle)
                let layout = PlaneGridLayout(viewport: viewport, size: size)
                let names = layout.nameFrames(re: names.re, im: names.im, in: area)
                let numbers = numbers(of: layout, in: area)
                let frames = numbers.map(\.frame) + [names.re, names.im]
                #expect(!overlap(frames), "\(width) at \(re)")
                #expect(frames.allSatisfy(area.contains))
                #expect(numbers.count >= 2, "\(width) at \(re)")
            }
        }
    }

    /// The same as upright, seen from the side.
    @Test func namesAreAtTheEndsOfTheirAxes() {
        let viewport = viewport(re: 0, im: 0, width: 3, angle: .pi / 2)
        let frames = PlaneGridLayout(viewport: viewport, size: size)
            .nameFrames(re: names.re, im: names.im, in: bounds)
        // Up and to the left.
        #expect(frames.re.minY < 10 && abs(frames.re.midX - 400) < 40)
        #expect(frames.im.minX < 10 && abs(frames.im.midY - 300) < 40)
    }

    /// A window that is too small for anything.
    @Test func noRoomIsFine() {
        let layout = PlaneGridLayout(viewport: viewport(re: 0, im: 0, width: 3), size: size)
        #expect(numbers(of: layout, in: .zero).isEmpty)
        #expect(PlaneGridLayout(viewport: viewport(re: 0, im: 0, width: 3), size: .zero).columns.count <= 1)
    }

    // MARK: Drawing

    /// Every point of a set stands for one or the other.
    @Test func axesAreNamedAfterWhatPointsAre() {
        var explorer = FractalExplorer()
        #expect(explorer.largeSet.variableName == "c" && explorer.smallSet.variableName == "z")
        explorer.choose(.tricorn)
        #expect(explorer.largeSet.variableName == "c")
        explorer.swap()
        #expect(explorer.largeSet.variableName == "z")
    }

    /// How bright each point is, from 0 to 1, by row.
    @MainActor private func brightness(on background: Color, coveredWidth: Double = 0) throws -> [[Double]] {
        let grid = PlaneGrid(
            viewport: FractalSet.mandelbrot.home(in: size), variableName: "c", coveredWidth: coveredWidth
        )
        let renderer = ImageRenderer(
            content: grid.background(background).frame(width: size.width, height: size.height)
        )
        let image = try #require(renderer.cgImage)
        let width = image.width, height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height)
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try #require(CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return (0..<height).map { row in
            (0..<width).map { Double(bytes[row * width + $0]) / 255 }
        }
    }

    /// Whatever the colors of the picture are.
    @Test @MainActor func linesAreVisibleOnBlackAndWhite() throws {
        let layout = PlaneGridLayout(viewport: FractalSet.mandelbrot.home(in: size), size: size)
        for (background, level) in [(Color.black, 0.0), (.white, 1)] {
            // Below all numbers and names.
            let row = try brightness(on: background)[590]
            func difference(at x: Double) -> Double {
                (Int(x) - 2...Int(x) + 2).map { abs(row[$0] - level) }.max() ?? 0
            }
            for column in layout.columns {
                #expect(difference(at: column.start.x) > (column.isAxis ? 0.4 : 0.2), "\(column)")
                #expect(difference(at: column.start.x + 40) < 0.01)
            }
        }
    }

    @Test @MainActor func numbersAreNotBehindTheSidebar() throws {
        let whole = try brightness(on: .black), covered = try brightness(on: .black, coveredWidth: 300)
        // The number 0.5 next to the real axis is at 688, and what is shown ends at 500.
        let axis = 300, columns = 670..<707
        func text(in rows: [[Double]]) -> Int {
            rows[axis + 4..<axis + 20].reduce(0) { $0 + $1[columns].count { $0 > 0.7 } }
        }
        #expect(text(in: whole) > 20 && text(in: covered) == 0)
    }
}
