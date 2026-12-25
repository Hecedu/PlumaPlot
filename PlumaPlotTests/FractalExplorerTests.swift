import CoreGraphics
import Foundation
import Testing
@testable import PlumaPlot

struct FractalExplorerTests {
    private let size = CGSize(width: 800, height: 600)

    /// (z + z²) / 2, which Fatou described in 1906, is z² + c seen through u = z/2 + 1/4.
    @Test func startsWithFatousExample() {
        let c = FractalExplorer().c
        for z in [-1.5, -0.25, 0, 0.5, 1, 2] {
            let u = z / 2 + 0.25, next = (z + z * z) / 2
            #expect(abs(u * u + c.re - (next / 2 + 0.25)) < 1e-12)
        }
        #expect(c.im == 0)
    }

    @Test func clicksPlaceThePoint() {
        var explorer = FractalExplorer()
        let home = explorer.home(in: size)
        explorer.placePoint(at: home.screenPoint(x: -1, y: 0.25, in: size), in: size)
        #expect(abs(explorer.c.re + 1) < 0.01 && abs(explorer.c.im - 0.25) < 0.01)
        explorer.placePoint(at: home.screenPoint(x: 0, y: 1, in: size), in: size)
        #expect(abs(explorer.c.re) < 0.01 && abs(explorer.c.im - 1) < 0.01)
    }

    /// The first click of a double-click is only known to be one afterwards.
    @Test func placingCanBeUndone() {
        var explorer = FractalExplorer()
        explorer.placePoint(at: CGPoint(x: 300, y: 200), in: size)
        let first = explorer.c
        explorer.placePoint(at: CGPoint(x: 400, y: 300), in: size)
        #expect(explorer.c != first)
        explorer.undoPlacing()
        #expect(explorer.c == first)
        // Only the last one, and only once.
        explorer.undoPlacing()
        #expect(explorer.c == first)

        // Clicking the Julia set places nothing, so there is nothing to undo.
        explorer.placePoint(at: CGPoint(x: 400, y: 300), in: size)
        explorer.swap()
        explorer.c = Complex(re: 0.1, im: 0.2)
        explorer.placePoint(at: CGPoint(x: 10, y: 10), in: size)
        explorer.undoPlacing()
        #expect(explorer.c == Complex(re: 0.1, im: 0.2))
    }

    @Test func pointCanBeMoved() {
        var explorer = FractalExplorer()
        // Right from the start.
        let mark = explorer.home(in: size).screenPoint(x: explorer.c.re, y: explorer.c.im, in: size)
        #expect(explorer.isOnPoint(mark, in: size))

        explorer.placePoint(at: CGPoint(x: 300, y: 200), in: size)
        #expect(explorer.isOnPoint(CGPoint(x: 306, y: 200), in: size))
        #expect(!explorer.isOnPoint(CGPoint(x: 320, y: 200), in: size))
        let isGrabbedBeside = explorer.grabPoint(at: CGPoint(x: 320, y: 200), in: size)
        #expect(!isGrabbedBeside)

        // Grabbed off center, it doesn't jump.
        let c = explorer.c
        let isGrabbed = explorer.grabPoint(at: CGPoint(x: 306, y: 204), in: size)
        #expect(isGrabbed)
        explorer.movePoint(to: CGPoint(x: 306, y: 204), in: size)
        #expect(abs(explorer.c.re - c.re) < 1e-3 && abs(explorer.c.im - c.im) < 1e-3)
        explorer.movePoint(to: CGPoint(x: 406, y: 304), in: size)
        let moved = explorer.home(in: size).screenPoint(x: explorer.c.re, y: explorer.c.im, in: size)
        #expect(abs(moved.x - 400) < 0.1 && abs(moved.y - 300) < 0.1)
    }

    /// A double-click on the point zooms, and doesn't bring back an earlier one.
    @Test func grabbingKeepsThePointWhenZooming() {
        var explorer = FractalExplorer()
        explorer.placePoint(at: CGPoint(x: 300, y: 200), in: size)
        let c = explorer.c
        let isGrabbed = explorer.grabPoint(at: CGPoint(x: 300, y: 200), in: size)
        #expect(isGrabbed)
        explorer.undoPlacing()
        #expect(explorer.c == c)
    }

    @Test func pointCanBeMovedInTheSmallPicture() {
        var explorer = FractalExplorer()
        let small = CGSize(width: 200, height: 150)
        let home = FractalSet.mandelbrot.home(in: small)
        func mark() -> CGPoint { home.screenPoint(x: explorer.c.re, y: explorer.c.im, in: small) }
        // It shows the Julia set.
        let isJuliaGrabbed = explorer.grabPoint(at: mark(), in: small, isSmall: true)
        #expect(!isJuliaGrabbed)

        // Wherever the large Mandelbrot set was left.
        explorer.visit(FractalPlace.mandelbrot[4], in: size)
        explorer.swap()
        let isLargeGrabbed = explorer.grabPoint(at: mark(), in: size)
        #expect(!isLargeGrabbed)
        let isGrabbed = explorer.grabPoint(at: mark(), in: small, isSmall: true)
        #expect(isGrabbed)
        explorer.movePoint(to: CGPoint(x: 120, y: 30), in: small, isSmall: true)
        #expect(abs(mark().x - 120) < 0.1 && abs(mark().y - 30) < 0.1)
        #expect(explorer.largeSet == .julia(c: explorer.c))
    }

    // MARK: Steps

    /// Far enough to see, but not to jump.
    @Test func stepsMoveThePointAFewPixels() {
        var explorer = FractalExplorer()
        for place in [FractalPlace.mandelbrot[0], FractalPlace.mandelbrot[2], FractalPlace.mandelbrot[5]] {
            explorer.visit(place, in: size)
            let before = explorer.c
            explorer.stepPoint(\.im, by: 1, in: size)
            let distance = (explorer.c.im - before.im) * explorer.viewport(in: size).scale
            #expect((0.4...5).contains(distance), "\(place.name)")
            #expect(explorer.c.re == before.re)
        }
    }

    /// Without digits that nobody typed, like 0.19750000000000001.
    @Test func stepsAreExact() {
        var explorer = FractalExplorer()
        explorer.stepPoint(\.re, by: 1, in: size)
        #expect(explorer.c.re == 0.1975)
        explorer.stepPoint(\.re, by: -10, in: size)
        #expect(explorer.c.re == 0.0975)
        for _ in 0..<10 { explorer.stepPoint(\.re, by: 1, in: size) }
        #expect(explorer.c.re == 0.1975)
        explorer.stepPoint(\.im, by: -3, in: size)
        #expect(explorer.c.im == -0.03)

        // Too large to have any decimals.
        explorer.c.re = 1e300
        explorer.stepPoint(\.re, by: 1, in: size)
        #expect(explorer.c.re == 1e300)
    }

    /// No more digits than make a difference on screen.
    @Test func placedPointIsRound() {
        var explorer = FractalExplorer()
        explorer.placePoint(at: CGPoint(x: 123.4, y: 234.5), in: size)
        #expect(explorer.c.re == (explorer.c.re * 1e4).rounded() / 1e4)

        // Neighboring points differ, however far it is zoomed in.
        var viewport = explorer.home(in: size)
        viewport.center(on: CGPoint(x: -0.75, y: 0.1))
        viewport.zoom(by: 1e30)
        explorer.setViewport(viewport, in: size)
        explorer.placePoint(at: CGPoint(x: 400, y: 300), in: size)
        let c = explorer.c
        explorer.placePoint(at: CGPoint(x: 401, y: 301), in: size)
        #expect(explorer.c.re != c.re && explorer.c.im != c.im)
    }

    @Test func swappingKeepsPointAndPositions() {
        var explorer = FractalExplorer()
        explorer.placePoint(at: CGPoint(x: 300, y: 200), in: size)
        let c = explorer.c
        var mandelbrot = explorer.viewport(in: size)
        mandelbrot.zoom(by: 10)
        explorer.setViewport(mandelbrot, in: size)

        explorer.swap()
        #expect(explorer.isJuliaLarge)
        #expect(explorer.largeSet == .julia(c: c) && explorer.smallSet == .mandelbrot)
        #expect(explorer.viewport(in: size) == explorer.home(in: size))
        // Clicks are on the Julia set now.
        explorer.placePoint(at: CGPoint(x: 10, y: 10), in: size)
        #expect(explorer.c == c)
        var julia = explorer.viewport(in: size)
        julia.zoom(by: 3)
        explorer.setViewport(julia, in: size)

        explorer.swap()
        #expect(explorer.viewport(in: size) == mandelbrot)
        #expect(explorer.c == c)
        explorer.swap()
        #expect(explorer.viewport(in: size) == julia)
    }

    @Test func thumbnailGoesToTheNearestCorner() {
        let nearest = [(100.0, 100.0), (700, 100), (100, 500), (700, 500)].map {
            FractalCorner(nearest: CGPoint(x: $0.0, y: $0.1), in: size)
        }
        #expect(nearest == [.topLeft, .topRight, .bottomLeft, .bottomRight])
        // Dragged out of the window.
        #expect(FractalCorner(nearest: CGPoint(x: -50, y: 900), in: size) == .bottomLeft)

        // In the middle of the thumbnail in each corner, that is the nearest.
        for corner in FractalCorner.allCases {
            let center = FractalThumbnail.center(in: corner, of: size)
            #expect(FractalCorner(nearest: center, in: size) == corner)
        }
    }

    @Test func untouchedViewFitsTheWindow() {
        var explorer = FractalExplorer()
        let small = CGSize(width: 300, height: 200)
        #expect(explorer.viewport(in: size) == explorer.home(in: size))
        #expect(explorer.viewport(in: small) == explorer.home(in: small))

        var zoomed = explorer.viewport(in: size)
        zoomed.zoom(by: 2)
        explorer.setViewport(zoomed, in: size)
        #expect(explorer.viewport(in: small) == zoomed)
        explorer.setViewport(explorer.home(in: size), in: size)
        #expect(explorer.viewport(in: small) == explorer.home(in: small))
    }

    // MARK: Gliding

    private static let view = CGSize(width: 800, height: 600)

    /// Goes on until it stops by itself. Returns how long that took.
    private func finishGlide(of explorer: inout FractalExplorer) -> Double {
        var frames = 0
        while explorer.isGliding, frames < 1000 {
            explorer.advanceGlide(by: 1.0 / 120, in: Self.view)
            frames += 1
        }
        return Double(frames) / 120
    }

    @Test(arguments: [1.1, 1.5, 1 / 1.5, 20]) func glideEndsAtItsGoal(factor: Double) {
        var explorer = FractalExplorer()
        let anchor = CGPoint(x: 200, y: 100)
        let start = explorer.viewport(in: Self.view)
        let target = start.mathPoint(at: anchor, in: Self.view)
        explorer.zoom(by: factor, around: anchor, in: Self.view, glides: true)
        #expect(explorer.isGliding && explorer.viewport(in: Self.view) == start)

        explorer.advanceGlide(by: 1.0 / 120, in: Self.view)
        let next = explorer.viewport(in: Self.view)
        #expect(abs(log(next.scale / start.scale)) < abs(log(factor)))
        #expect(next.scale != start.scale)
        let held = next.mathPoint(at: anchor, in: Self.view)
        #expect(abs(held.x - target.x) < 1e-12 && abs(held.y - target.y) < 1e-12)

        #expect(finishGlide(of: &explorer) < 0.4)
        var goal = start
        goal.zoom(by: factor, around: anchor, in: Self.view)
        let end = explorer.viewport(in: Self.view)
        #expect(abs(end.scale / goal.scale - 1) < 1e-12)
        #expect(abs(end.center.x - goal.center.x) < 1e-12 && abs(end.center.y - goal.center.y) < 1e-12)
    }

    @Test func glidesAddUp() {
        var explorer = FractalExplorer()
        let start = explorer.viewport(in: Self.view).scale
        for _ in 0..<5 {
            explorer.zoom(by: 1.5, around: .zero, in: Self.view, glides: true)
            explorer.advanceGlide(by: 1.0 / 120, in: Self.view)
        }
        _ = finishGlide(of: &explorer)
        #expect(abs(explorer.viewport(in: Self.view).scale / start / pow(1.5, 5) - 1) < 1e-12)
    }

    @Test func glideStopsAtTheLimit() {
        var explorer = FractalExplorer()
        explorer.zoom(by: 1e30, around: .zero, in: Self.view, glides: true)
        _ = finishGlide(of: &explorer)
        let limit = FractalSet.scaleRange.upperBound
        #expect(!explorer.isGliding && explorer.viewport(in: Self.view).scale / limit > 1 - 1e-12)
        explorer.zoom(by: 2, around: .zero, in: Self.view, glides: true)
        #expect(!explorer.isGliding)
    }

    @Test func movingTakesOverFromAGlide() {
        var explorer = FractalExplorer()
        explorer.zoom(by: 1.5, around: .zero, in: Self.view, glides: true)
        explorer.advanceGlide(by: 1.0 / 120, in: Self.view)
        var viewport = explorer.viewport(in: Self.view)
        viewport.pan(by: CGSize(width: 10, height: 0))
        explorer.setViewport(viewport, in: Self.view)
        #expect(!explorer.isGliding && explorer.viewport(in: Self.view) == viewport)
    }

    @Test func leavingEndsAGlide() {
        for leave in [
            { $0.swap() }, { $0.visit(FractalPlace.mandelbrot[1], in: Self.view) },
            { $0.goHome(in: Self.view) },
        ] as [(inout FractalExplorer) -> Void] {
            var explorer = FractalExplorer()
            explorer.zoom(by: 1.5, around: .zero, in: Self.view, glides: true)
            explorer.advanceGlide(by: 1.0 / 120, in: Self.view)
            leave(&explorer)
            #expect(!explorer.isGliding)
        }
    }

    @Test func zoomsAtOnceWithoutGliding() {
        var explorer = FractalExplorer()
        let anchor = CGPoint(x: 200, y: 100)
        var goal = explorer.viewport(in: Self.view)
        goal.zoom(by: 1.5, around: anchor, in: Self.view)
        explorer.zoom(by: 1.5, around: anchor, in: Self.view, glides: false)
        #expect(!explorer.isGliding && explorer.viewport(in: Self.view) == goal)
    }

    @Test func onlyPlacesAndHomeAreJumps() {
        var explorer = FractalExplorer()
        explorer.visit(FractalPlace.mandelbrot[1], in: Self.view)
        #expect(explorer.jumpCount == 1)
        explorer.zoom(by: 1.5, around: .zero, in: Self.view, glides: false)
        #expect(explorer.jumpCount == 1)
        explorer.goHome(in: Self.view)
        #expect(explorer.jumpCount == 2)
        #expect(explorer.viewport(in: Self.view) == explorer.home(in: Self.view))
    }

    @Test func detailRisesWithTheZoom() {
        var explorer = FractalExplorer()
        var viewport = explorer.home(in: size)
        let far = explorer.steps(for: viewport)
        viewport.zoom(by: 1e6)
        let near = explorer.steps(for: viewport)
        #expect(near > 2 * far)
        explorer.detail = 4
        #expect(explorer.steps(for: viewport) == 4 * near)
    }

    @Test func placesShowTheirSet() {
        for place in FractalPlace.mandelbrot + FractalPlace.julia {
            var explorer = FractalExplorer()
            explorer.swap()
            explorer.visit(place, in: size)
            #expect(explorer.largeSet == place.set)
            #expect(explorer.isShowing(place, in: size), "\(place.name)")

            let viewport = explorer.viewport(in: size)
            if let part = place.part {
                #expect(viewport.center == CGPoint(x: part.center.re, y: part.center.im))
                #expect(abs(size.width / viewport.scale - part.width) < 1e-9 * part.width)
            } else {
                #expect(viewport == explorer.home(in: size))
            }
            // Something to see: points inside and outside, also at the size of a thumbnail.
            for size in [size, CGSize(width: 86, height: 64)] {
                let viewport = place.viewport(in: size)
                let times = (0..<400).map { index in
                    let point = viewport.mathPoint(
                        at: CGPoint(
                            x: Double(index % 20) / 20 * size.width,
                            y: Double(index / 20) / 20 * size.height
                        ),
                        in: size
                    )
                    return place.set.escapeTime(
                        x: point.x, y: point.y, steps: explorer.steps(for: viewport)
                    )
                }
                #expect(Set(times).count > 20, "\(place.name)")
            }
        }
    }

    /// The gallery marks the place that is shown, until it is left.
    @Test func onlyTheShownPlaceIsMarked() {
        var explorer = FractalExplorer()
        func marked() -> [String] {
            (FractalPlace.mandelbrot + FractalPlace.julia)
                .filter { explorer.isShowing($0, in: size) }.map(\.name)
        }
        #expect(marked() == ["Whole Set"])
        explorer.visit(FractalPlace.mandelbrot[2], in: size)
        #expect(marked() == [FractalPlace.mandelbrot[2].name])
        // Still there after a look at the other set.
        explorer.swap()
        explorer.swap()
        #expect(marked() == [FractalPlace.mandelbrot[2].name])
        var viewport = explorer.viewport(in: size)
        viewport.zoom(by: 1.5)
        explorer.setViewport(viewport, in: size)
        #expect(marked().isEmpty)

        explorer.visit(FractalPlace.julia[1], in: size)
        #expect(marked() == [FractalPlace.julia[1].name])
        explorer.c.re += 0.01
        #expect(marked().isEmpty)
    }

    /// Otherwise there is no way back to them after moving the point.
    @Test func galleryHasWhatIsShownAtFirst() {
        var explorer = FractalExplorer()
        #expect(explorer.isShowing(FractalPlace.mandelbrot[0], in: size))
        explorer.swap()
        #expect(explorer.isShowing(FractalPlace.julia[0], in: size))
    }
}
