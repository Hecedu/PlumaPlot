import CoreGraphics
import Foundation
import Testing
@testable import PlumaPlot

struct TurnedViewportTests {
    private let size = CGSize(width: 800, height: 600)
    private static let angles = [0, 0.3, .pi / 2, 2.5, .pi, -.pi / 2, -1]

    private func viewport(_ angle: Double, scale: Double = 200) -> GraphViewport {
        GraphViewport(
            center: CGPoint(x: -0.7, y: 0.2), scale: scale, angle: angle, scaleRange: FractalSet.scaleRange
        )
    }

    @Test(arguments: angles) func pointsGoThereAndBack(angle: Double) {
        let viewport = viewport(angle)
        #expect(viewport.screenPoint(x: -0.7, y: 0.2, in: size) == CGPoint(x: 400, y: 300))
        for point in [CGPoint.zero, CGPoint(x: 700, y: 30), CGPoint(x: -50, y: 900)] {
            let place = viewport.mathPoint(at: point, in: size)
            #expect(viewport.screenPoint(x: place.x, y: place.y, in: size).distance(to: point) < 1e-9)
        }
    }

    /// Counterclockwise, as fingers turn it.
    @Test func realAxisTurnsUp() {
        let point = viewport(.pi / 2).screenPoint(x: 0.3, y: 0.2, in: size)
        #expect(point == CGPoint(x: 400, y: 100))
        #expect(viewport(.pi).screenPoint(x: 0.3, y: 0.2, in: size) == CGPoint(x: 200, y: 300))
    }

    @Test func anglesAreInOneTurn() {
        var viewport = viewport(0)
        for (angle, expected) in [(2 * .pi, 0), (1.5 * .pi, -.pi / 2), (-.pi, .pi), (-0.5, -0.5)] as [(Double, Double)] {
            viewport.turn(to: angle)
            #expect(abs(viewport.angle - expected) < 1e-12)
        }
        viewport.turn(to: 0.1 + 0.2 - 0.3)
        #expect(viewport == self.viewport(0))
        viewport.turn(to: .nan)
        #expect(viewport.angle == 0)
    }

    @Test(arguments: angles, [200, 2e14]) func pointerKeepsItsPlace(angle: Double, scale: Double) {
        let anchor = CGPoint(x: 650, y: 80), start = viewport(0.7, scale: scale)
        let place = start.mathPoint(at: anchor, in: size)
        var turned = start
        turned.turn(to: angle, around: anchor, in: size)
        #expect(turned.scale == start.scale && abs(turned.angle - angle) < 1e-12)
        // A pixel or two is as precise as numbers are at the last zoom.
        let limit = scale > 1e6 ? 0.2 : 1e-6
        #expect(turned.screenPoint(x: place.x, y: place.y, in: size).distance(to: anchor) < limit)
        turned.zoom(by: 0.5, around: anchor, in: size)
        #expect(turned.screenPoint(x: place.x, y: place.y, in: size).distance(to: anchor) < limit)
    }

    @Test(arguments: angles) func contentFollowsTheMouseAndTheSidebar(angle: Double) {
        let start = viewport(angle)
        var moved = start
        moved.pan(by: CGSize(width: 30, height: -20))
        let point = moved.screenPoint(x: -0.7, y: 0.2, in: size)
        #expect(point.distance(to: CGPoint(x: 430, y: 280)) < 1e-9)

        let wide = start.widened(by: 100), wideSize = CGSize(width: 900, height: 600)
        for (x, y) in [(0.0, 0.0), (-1.5, 1)] {
            let point = start.screenPoint(x: x, y: y, in: size)
            #expect(wide.screenPoint(x: x, y: y, in: wideSize).distance(to: point) < 1e-9)
        }
    }

    /// Where the plane is turned along, to align along the sides of a picture.
    @Test(arguments: angles) func uprightShowsTheSame(angle: Double) {
        let start = viewport(angle), upright = start.upright
        #expect(upright.angle == 0 && upright.scale == start.scale)
        let back = upright.turnedBack(to: start.angle)
        #expect(back.center.distance(to: start.center) < 1e-12 && back.angle == start.angle)
        // Moving one is the same as moving the other.
        var one = start, other = upright
        one.pan(by: CGSize(width: 70, height: 50))
        other.pan(by: CGSize(width: 70, height: 50))
        #expect(other.turnedBack(to: start.angle).center.distance(to: one.center) < 1e-12)
        if angle == 0 { #expect(upright == start && back == start) }
    }
}
