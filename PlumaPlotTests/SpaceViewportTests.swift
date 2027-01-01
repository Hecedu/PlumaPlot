import CoreGraphics
import Foundation
import simd
import Testing
@testable import PlumaPlot

struct SpaceViewportTests {
    private let size = CGSize(width: 800, height: 600)
    private let places = [
        SpacePoint(1, 1, 1), SpacePoint(-1, 0.3, 0.7), SpacePoint(0.2, -0.9, -1), SpacePoint.zero,
    ]

    private func projection(_ direction: SpaceDirection, isOrthographic: Bool = false) -> SpaceProjection {
        let viewport = SpaceViewport(direction: direction, isOrthographic: isOrthographic)
        return SpaceProjection(viewport: viewport, size: size)
    }

    @Test func directionsShowTheAxes() {
        func shift(_ direction: SpaceDirection, _ axis: SpaceAxis) -> CGVector {
            let point = projection(direction).project(unit: axis.direction).point
            return CGVector(dx: (point.x - 400).rounded(), dy: (point.y - 300).rounded())
        }
        // Like the 2D graph.
        #expect(shift(.above, .x).dx > 100 && shift(.above, .x).dy == 0)
        #expect(shift(.above, .y).dx == 0 && shift(.above, .y).dy < -100)
        #expect(shift(.front, .x).dx > 100 && shift(.front, .z).dy < -100)
        #expect(shift(.side, .y).dx > 100 && shift(.side, .z).dy < -100)
        #expect(shift(.angled, .x).dx > 100 && shift(.angled, .z).dy < -100)
    }

    /// The labels and the shader have to agree.
    @Test(arguments: SpaceDirection.choices.map(\.direction) + [SpaceDirection(yaw: 2, pitch: -1)], [false, true])
    func matrixMatchesProjection(direction: SpaceDirection, isOrthographic: Bool) {
        let projection = projection(direction, isOrthographic: isOrthographic)
        // The picture goes on behind the sidebar.
        let whole = CGSize(width: 1100, height: 600)
        let matrix = projection.matrix(for: whole)
        var depths: [(closeness: Double, depth: Float)] = []
        for place in places {
            let clip = matrix * SIMD4<Float>(SIMD4(place, 1))
            let (point, closeness) = projection.project(unit: place)
            #expect(abs(Double(clip.x / clip.w + 1) / 2 * whole.width - point.x) < 0.01)
            #expect(abs(Double(1 - clip.y / clip.w) / 2 * whole.height - point.y) < 0.01)
            #expect((0...1).contains(clip.z / clip.w))
            depths.append((closeness, clip.z / clip.w))
        }
        for (one, other) in zip(depths, depths.dropFirst()) where abs(one.closeness - other.closeness) > 0.01 {
            #expect((one.closeness > other.closeness) == (one.depth < other.depth))
        }
    }

    @Test(arguments: [false, true]) func raysGoThroughWhatIsOnScreen(isOrthographic: Bool) {
        let projection = projection(.angled, isOrthographic: isOrthographic)
        for place in places {
            for ray in [projection.ray(at: projection.project(unit: place).point), projection.ray(through: place)] {
                #expect(length(cross(place - ray.start, ray.direction)) < 1e-9)
                #expect(dot(place - ray.start, ray.direction) > 0)
                #expect(abs(length(ray.direction) - 1) < 1e-12)
            }
        }
    }

    /// Without perspective, an edge is as long at the back as at the front.
    @Test func orthographicKeepsLengthsAndDirections() {
        for (isOrthographic, isEqual) in [(false, false), (true, true)] {
            let projection = projection(.angled, isOrthographic: isOrthographic)
            func edge(_ y: Double) -> CGVector {
                let start = projection.project(unit: SpacePoint(-1, y, -1)).point
                let end = projection.project(unit: SpacePoint(1, y, -1)).point
                return CGVector(dx: end.x - start.x, dy: end.y - start.y)
            }
            let front = edge(-1), back = edge(1)
            #expect((hypot(front.dx - back.dx, front.dy - back.dy) < 1e-9) == isEqual)
        }
        // Only the perspective changes, not the size.
        let scales = [false, true].map { projection(.angled, isOrthographic: $0).scale }
        #expect(scales[0] == scales[1])
    }

    @Test func cubeAlwaysFits() {
        for yaw in stride(from: 0, to: 6.3, by: 0.3) {
            for pitch in stride(from: -1.5, through: 1.5, by: 0.3) {
                let direction = SpaceDirection(yaw: yaw, pitch: pitch)
                for index in 0..<16 {
                    let corner = SpacePoint { index >> $0.rawValue & 1 == 0 ? -1 : 1 }
                    let point = projection(direction, isOrthographic: index >= 8).project(unit: corner).point
                    #expect(CGRect(origin: .zero, size: size).insetBy(dx: 20, dy: 20).contains(point))
                }
            }
        }
    }

    @Test func draggingTurnsAndStopsAtTheTop() {
        var viewport = SpaceViewport(direction: .front)
        viewport.turn(by: CGSize(width: 0, height: 100))
        // The front goes down with the mouse, so more of the top shows.
        #expect(viewport.direction.pitch > 0)
        viewport.turn(by: CGSize(width: 0, height: 10_000))
        #expect(viewport.direction.pitch == .pi / 2)
        let front = SpacePoint(0, -1, 0)
        viewport.direction = .front
        let before = SpaceProjection(viewport: viewport, size: size).project(unit: front).point
        viewport.turn(by: CGSize(width: 10, height: 0))
        let after = SpaceProjection(viewport: viewport, size: size).project(unit: front).point
        #expect(after.x > before.x)
    }

    @Test func movingFollowsTheMouse() {
        for direction in SpaceDirection.choices.map(\.direction) {
            var viewport = SpaceViewport(direction: direction)
            viewport.move(by: CGSize(width: 30, height: -20), in: size)
            // What was in the middle.
            let point = SpaceProjection(viewport: viewport, size: size).screenPoint(.zero)
            #expect(abs(point.x - 430) < 0.5 && abs(point.y - 280) < 0.5)
        }
    }

    @Test func zoomingHasLimits() {
        var viewport = SpaceViewport()
        viewport.zoom(by: 2)
        #expect(viewport.region.radius == 2.5)
        viewport.zoom(by: 1e30)
        #expect(viewport.region.radius == SpaceViewport.radiusRange.lowerBound)
        viewport.zoom(by: 1e-30)
        #expect(viewport.region.radius == SpaceViewport.radiusRange.upperBound)
        viewport.zoom(by: 0)
        #expect(viewport.region.radius == SpaceViewport.radiusRange.upperBound)
    }

    @Test func showsPoints() {
        var viewport = SpaceViewport()
        viewport.show([SpacePoint(1, 2, 3)])
        #expect(viewport.region == SpaceRegion(center: SpacePoint(1, 2, 3), radius: 5))
        viewport.show([SpacePoint(0, 0, 0), SpacePoint(10, 100, -20)])
        #expect(viewport.region.center == SpacePoint(5, 50, -10))
        #expect(viewport.region.radius == 60)
        viewport.show([])
        #expect(viewport.region.radius == 60)
    }
}
