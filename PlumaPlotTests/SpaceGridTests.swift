import CoreGraphics
import Testing
@testable import PlumaPlot

struct SpaceGridTests {
    private static let size = CGSize(width: 600, height: 500)

    private func grid(
        _ direction: SpaceDirection, zoom: Double = 1, center: SpacePoint = .zero, isOrthographic: Bool = false
    ) -> SpaceGrid {
        var viewport = SpaceViewport(direction: direction, isOrthographic: isOrthographic)
        viewport.zoom(by: zoom)
        viewport.center(on: center)
        return SpaceGrid(projection: SpaceProjection(viewport: viewport, size: Self.size))
    }

    /// The corners of the cube on screen.
    private func outline(_ grid: SpaceGrid) -> CGRect {
        let corners = (0..<8).map { index in
            grid.projection.project(unit: SpacePoint { index >> $0.rawValue & 1 == 0 ? -1 : 1 }).point
        }
        let x = corners.map(\.x), y = corners.map(\.y)
        return CGRect(x: x.min()!, y: y.min()!, width: x.max()! - x.min()!, height: y.max()! - y.min()!)
    }

    @Test func gridIsBehindEverything() {
        #expect(grid(.angled).farSides == SpacePoint(-1, 1, -1))
        let below = SpaceDirection(yaw: 1, pitch: -0.5)
        #expect(grid(below).farSides == SpacePoint(-1, -1, 1))
        for line in grid(.angled).majorLines + grid(.angled).minorLines {
            let onSide = SpaceAxis.allCases.contains { axis in
                line.start[axis] == line.end[axis] && line.start[axis] == grid(.angled).farSides[axis]
            }
            #expect(onSide)
        }
    }

    @Test func eachAxisHasNumbersAndAName() {
        let labels = grid(.angled).labels
        for axis in SpaceAxis.allCases {
            #expect(labels.filter { $0.axis == axis && $0.isName }.map(\.text) == [axis.name])
            #expect(labels.filter { $0.axis == axis && !$0.isName }.map(\.text) == ["-5", "0", "5"])
        }
    }

    /// Like the 2D graph: x below the graph and y on its left.
    @Test(arguments: [false, true]) func labelsAreOutsideOfTheGraphFromAbove(isOrthographic: Bool) {
        let grid = grid(.above, isOrthographic: isOrthographic), outline = outline(grid)
        #expect(Set(grid.labels.map(\.axis)) == [.x, .y])
        for label in grid.labels {
            if label.axis == .x {
                #expect(abs(label.point.y - outline.maxY) < 0.01 && label.direction.dy > 0.99)
            } else {
                #expect(abs(label.point.x - outline.minX) < 0.01 && label.direction.dx < -0.99)
            }
        }
    }

    @Test func labelsAreBelowAndLeftFromTheFront() {
        let grid = grid(.front), outline = outline(grid)
        #expect(Set(grid.labels.map(\.axis)) == [.x, .z])
        #expect(grid.labels.filter { $0.axis == .x }.allSatisfy { abs($0.point.y - outline.maxY) < 0.01 })
        #expect(grid.labels.filter { $0.axis == .z }.allSatisfy { abs($0.point.x - outline.minX) < 0.01 })
    }

    @Test func labelsPointAwayFromTheCube() {
        for yaw in stride(from: -3.0, through: 3, by: 0.37) {
            for pitch in stride(from: -1.5, through: 1.5, by: 0.31) {
                let grid = grid(SpaceDirection(yaw: yaw, pitch: pitch))
                let middle = grid.projection.middle
                for label in grid.labels {
                    let outward = (label.point.x - middle.x) * label.direction.dx
                        + (label.point.y - middle.y) * label.direction.dy
                    #expect(outward >= -1e-9)
                }
            }
        }
    }

    @Test(arguments: [1e-6, 1e-3, 0.3, 1, 7, 1e4])
    func numbersKeepTheirDistance(zoom: Double) {
        let grid = grid(.angled, zoom: zoom, center: SpacePoint(1.3, -200, 7))
        for axis in SpaceAxis.allCases {
            let points = grid.labels.filter { $0.axis == axis && !$0.isName }.map(\.point)
            #expect(!points.isEmpty && points.count < 12)
            for (a, b) in zip(points, points.dropFirst()) { #expect(a.distance(to: b) > 20) }
        }
        #expect(grid.minorLines.count < 200)
    }

    @Test func axesGoThroughTheOrigin() {
        #expect(grid(.angled).axes.count == 3)
        // Only the x axis is in view.
        #expect(grid(.angled, center: SpacePoint(20, 0, 0)).axes == [
            SpaceGrid.Line(start: SpacePoint(-1, 0, 0), end: SpacePoint(1, 0, 0)),
        ])
    }
}
