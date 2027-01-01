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

    @Test func pointCanBeMoved() {
        var explorer = FractalExplorer()
        // Right from the start.
        let mark = explorer.home(in: size).screenPoint(of: explorer.c, in: size)
        #expect(explorer.isOnPoint(mark, in: size))

        explorer.dragPoint(to: CGPoint(x: 300, y: 200), in: size)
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
        let moved = explorer.home(in: size).screenPoint(of: explorer.c, in: size)
        #expect(abs(moved.x - 400) < 0.1 && abs(moved.y - 300) < 0.1)
    }

    @Test func pointCanBeMovedInTheSmallPicture() {
        var explorer = FractalExplorer()
        let small = CGSize(width: 200, height: 150)
        let home = FractalSet.mandelbrot.home(in: small)
        func mark() -> CGPoint { home.screenPoint(of: explorer.c, in: small) }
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
    @Test func movedPointIsRound() {
        var explorer = FractalExplorer()
        explorer.dragPoint(to: CGPoint(x: 123.4, y: 234.5), in: size)
        #expect(explorer.c.re == (explorer.c.re * 1e4).rounded() / 1e4)

        // Neighboring points differ, however far it is zoomed in.
        explorer.changeViewport(in: size) {
            $0.center(on: CGPoint(x: -0.75, y: 0.1))
            $0.zoom(by: 1e30)
        }
        explorer.dragPoint(to: CGPoint(x: 400, y: 300), in: size)
        let c = explorer.c
        explorer.dragPoint(to: CGPoint(x: 401, y: 301), in: size)
        #expect(explorer.c.re != c.re && explorer.c.im != c.im)
    }

    @Test func swappingKeepsPointAndPositions() {
        var explorer = FractalExplorer()
        explorer.dragPoint(to: CGPoint(x: 300, y: 200), in: size)
        let c = explorer.c
        let mandelbrot = explorer.changeViewport(in: size) { $0.zoom(by: 10) }

        explorer.swap()
        #expect(explorer.isJuliaLarge)
        #expect(explorer.largeSet == .julia(c: c) && explorer.smallSet == .mandelbrot)
        #expect(explorer.viewport(in: size) == explorer.home(in: size))
        // There is no point on the Julia set.
        explorer.dragPoint(to: CGPoint(x: 10, y: 10), in: size)
        #expect(explorer.c == c)
        let julia = explorer.changeViewport(in: size) { $0.zoom(by: 3) }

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
            let center = FractalThumbnail.frame(in: corner, of: size).center
            #expect(FractalCorner(nearest: center, in: size) == corner)
        }
    }

    @Test func untouchedViewFitsTheWindow() {
        var explorer = FractalExplorer()
        let small = CGSize(width: 300, height: 200)
        #expect(explorer.viewport(in: size) == explorer.home(in: size))
        #expect(explorer.viewport(in: small) == explorer.home(in: small))

        let zoomed = explorer.changeViewport(in: size) { $0.zoom(by: 2) }
        #expect(explorer.viewport(in: small) == zoomed)
        explorer.setViewport(explorer.home(in: size), in: size)
        #expect(explorer.viewport(in: small) == explorer.home(in: small))
    }

    // MARK: Sidebar

    private let window = CGSize(width: 1100, height: 600)

    /// The size is that of the part in view, which the sidebar changes.
    @Test func sidebarLeavesTheMiddleWhereItIs() {
        var explorer = FractalExplorer()
        // All of it is in view until it is moved.
        #expect(explorer.viewport(in: window) == FractalSet.mandelbrot.home(in: window))
        #expect(explorer.viewport(in: size) == FractalSet.mandelbrot.home(in: size))
        let viewport = explorer.changeViewport(in: size) {
            $0.zoom(by: 7, around: CGPoint(x: 100, y: 200), in: size)
        }
        #expect(explorer.viewport(in: window) == viewport)
        #expect(explorer.content == {
            var other = explorer
            other.setViewport(viewport, in: window)
            return other.content
        }())
        explorer.goHome(in: window)
        #expect(explorer.viewport(in: size) == FractalSet.mandelbrot.home(in: size))
    }

    @Test func placesStayInTheMiddle() {
        var explorer = FractalExplorer()
        let place = FractalPlace.mandelbrot[1]
        explorer.visit(place, in: window)
        #expect(explorer.viewport(in: window) == place.viewport(in: window))
        #expect(explorer.viewport(in: size).center == place.viewport(in: size).center)
        #expect(explorer.isShowing(place, in: size))
    }

    @Test func otherSetsStayWhereTheyWereLeft() {
        var explorer = FractalExplorer()
        let viewport = explorer.changeViewport(in: size) {
            $0.zoom(by: 5, around: CGPoint(x: 100, y: 100), in: size)
        }

        explorer.swap()
        #expect(explorer.viewport(in: window) == explorer.largeSet.home(in: window))
        explorer.swap()
        #expect(explorer.viewport(in: window) == viewport)
        explorer.choose(FractalFormula.famous[1].id)
        #expect(explorer.viewport(in: size) == explorer.home(in: size))
        explorer.choose(FractalFormula.mandelbrot.id)
        #expect(explorer.viewport(in: size) == viewport)
    }

    // MARK: Gliding

    /// Goes on until it stops by itself. Returns how long that took.
    private func finishGlide(of explorer: inout FractalExplorer) -> Double {
        var frames = 0
        while explorer.isGliding, frames < 1000 {
            explorer.advanceGlide(by: 1.0 / 120, in: size)
            frames += 1
        }
        return Double(frames) / 120
    }

    @Test(arguments: [1.1, 1.5, 1 / 1.5, 20]) func glideEndsAtItsGoal(factor: Double) {
        var explorer = FractalExplorer()
        let anchor = CGPoint(x: 200, y: 100)
        let start = explorer.viewport(in: size)
        let target = start.mathPoint(at: anchor, in: size)
        explorer.zoom(by: factor, around: anchor, in: size, glides: true)
        #expect(explorer.isGliding && explorer.viewport(in: size) == start)

        explorer.advanceGlide(by: 1.0 / 120, in: size)
        let next = explorer.viewport(in: size)
        #expect(abs(log(next.scale / start.scale)) < abs(log(factor)))
        #expect(next.scale != start.scale)
        let held = next.mathPoint(at: anchor, in: size)
        #expect(abs(held.x - target.x) < 1e-12 && abs(held.y - target.y) < 1e-12)

        #expect(finishGlide(of: &explorer) < 0.4)
        var goal = start
        goal.zoom(by: factor, around: anchor, in: size)
        let end = explorer.viewport(in: size)
        #expect(abs(end.scale / goal.scale - 1) < 1e-12)
        #expect(abs(end.center.x - goal.center.x) < 1e-12 && abs(end.center.y - goal.center.y) < 1e-12)
    }

    @Test func glidesAddUp() {
        var explorer = FractalExplorer()
        let start = explorer.viewport(in: size).scale
        for _ in 0..<5 {
            explorer.zoom(by: 1.5, around: .zero, in: size, glides: true)
            explorer.advanceGlide(by: 1.0 / 120, in: size)
        }
        _ = finishGlide(of: &explorer)
        #expect(abs(explorer.viewport(in: size).scale / start / pow(1.5, 5) - 1) < 1e-12)
    }

    @Test func glideStopsAtTheLimit() {
        var explorer = FractalExplorer()
        explorer.zoom(by: 1e30, around: .zero, in: size, glides: true)
        _ = finishGlide(of: &explorer)
        let limit = FractalSet.scaleRange.upperBound
        #expect(!explorer.isGliding && explorer.viewport(in: size).scale / limit > 1 - 1e-12)
        explorer.zoom(by: 2, around: .zero, in: size, glides: true)
        #expect(!explorer.isGliding)
    }

    @Test func movingTakesOverFromAGlide() {
        var explorer = FractalExplorer()
        explorer.zoom(by: 1.5, around: .zero, in: size, glides: true)
        explorer.advanceGlide(by: 1.0 / 120, in: size)
        let viewport = explorer.changeViewport(in: size) { $0.pan(by: CGSize(width: 10, height: 0)) }
        #expect(!explorer.isGliding && explorer.viewport(in: size) == viewport)
    }

    @Test func leavingEndsAGlide() {
        for leave in [
            { $0.swap() }, { $0.visit(FractalPlace.mandelbrot[1], in: size) },
            { $0.goHome(in: size) },
        ] as [(inout FractalExplorer) -> Void] {
            var explorer = FractalExplorer()
            explorer.zoom(by: 1.5, around: .zero, in: size, glides: true)
            explorer.advanceGlide(by: 1.0 / 120, in: size)
            leave(&explorer)
            #expect(!explorer.isGliding)
        }
    }

    @Test func zoomsAtOnceWithoutGliding() {
        var explorer = FractalExplorer()
        let anchor = CGPoint(x: 200, y: 100)
        var goal = explorer.viewport(in: size)
        goal.zoom(by: 1.5, around: anchor, in: size)
        explorer.zoom(by: 1.5, around: anchor, in: size, glides: false)
        #expect(!explorer.isGliding && explorer.viewport(in: size) == goal)
    }

    @Test func onlyPlacesAndHomeAreJumps() {
        var explorer = FractalExplorer()
        explorer.visit(FractalPlace.mandelbrot[1], in: size)
        #expect(explorer.jumpCount == 1)
        explorer.zoom(by: 1.5, around: .zero, in: size, glides: false)
        #expect(explorer.jumpCount == 1)
        explorer.goHome(in: size)
        #expect(explorer.jumpCount == 2)
        #expect(explorer.viewport(in: size) == explorer.home(in: size))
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
                #expect(viewport.center == part.center.point)
                #expect(abs(size.width / viewport.scale - part.width) < 1e-9 * part.width)
            } else {
                #expect(viewport == explorer.home(in: size))
            }
            // Something to see: points inside and outside, also at the size of a thumbnail.
            for size in [size, CGSize(width: 86, height: 64)] {
                #expect(Set(place.escapeTimes(in: size)).count > 20, "\(place.name)")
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
        explorer.changeViewport(in: size) { $0.zoom(by: 1.5) }
        #expect(marked().isEmpty)

        explorer.visit(FractalPlace.julia[1], in: size)
        #expect(marked() == [FractalPlace.julia[1].name])
        explorer.c.re += 0.01
        #expect(marked().isEmpty)
    }

    /// The set stays marked while looking around in it or at the other one, and the place until it is left.
    @Test func placesInJuliaSetsAreMarked() {
        var explorer = FractalExplorer()
        let rabbit = FractalPlace.julia[1], whole = FractalPlace.whole(rabbit.set)
        let places = [(0.1, 0.2), (0.3, 0.4)].enumerated().map { index, center in
            FractalPlace(name: "\(index)", set: rabbit.set, part: FractalPlace.Part(
                center: Complex(re: center.0, im: center.1), width: 0.2
            ))
        }
        func marked() -> [String] {
            ([whole] + places).filter { explorer.isShowing($0, in: size) }.map(\.name)
        }
        #expect(!explorer.isUsingJuliaSet(of: rabbit))
        explorer.visit(rabbit, in: size)
        #expect(explorer.isUsingJuliaSet(of: rabbit) && marked() == ["Whole Set"])
        explorer.visit(places[1], in: size)
        #expect(explorer.isUsingJuliaSet(of: rabbit) && marked() == ["1"])
        #expect(explorer.viewport(in: size).center == CGPoint(x: 0.3, y: 0.4))
        // Still there after a look at the other set, which has marks of its own.
        explorer.swap()
        #expect(marked().isEmpty && explorer.isUsingJuliaSet(of: rabbit))
        explorer.visit(FractalPlace.mandelbrot[2], in: size)
        #expect(explorer.isUsingJuliaSet(of: rabbit))
        explorer.swap()
        #expect(marked() == ["1"])
        explorer.swap()
        #expect(explorer.isShowing(FractalPlace.mandelbrot[2], in: size))
        explorer.swap()

        explorer.changeViewport(in: size) { $0.zoom(by: 1.5) }
        #expect(explorer.isUsingJuliaSet(of: rabbit) && marked().isEmpty)

        explorer.visit(places[0], in: size)
        explorer.c.re += 0.01
        #expect(!explorer.isUsingJuliaSet(of: rabbit) && marked().isEmpty)
    }

    /// Otherwise there is no way back to them after moving the point.
    @Test func galleryHasWhatIsShownAtFirst() {
        var explorer = FractalExplorer()
        #expect(explorer.isShowing(FractalPlace.mandelbrot[0], in: size))
        explorer.swap()
        #expect(explorer.isShowing(FractalPlace.julia[0], in: size))
    }

    // MARK: Grid

    /// It is about how to look at sets, not about one of them.
    @Test func gridStaysWithOtherSets() {
        var explorer = FractalExplorer()
        #expect(!explorer.isGridShown)
        explorer.isGridShown = true
        explorer.swap()
        #expect(explorer.isGridShown)
        explorer.choose(.tricorn)
        #expect(explorer.isGridShown)
        explorer.visit(FractalPlace.mandelbrot[1], in: size)
        #expect(explorer.isGridShown)
    }
}
