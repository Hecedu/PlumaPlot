import CoreGraphics
import simd
import SwiftUI
import Testing
@testable import PlumaPlot

struct ViewCubeTests {
    private static let parts = (-1...1).flatMap { x in
        (-1...1).flatMap { y in (-1...1).map { ViewCubePart(x: x, y: y, z: $0) } }
    }.filter { $0.place != .zero }

    private func layout(_ direction: SpaceDirection, isOrthographic: Bool = false) -> ViewCubeLayout {
        var viewport = SpaceViewport(direction: direction, isOrthographic: isOrthographic)
        // Where the graph is makes no difference.
        viewport.center(on: SpacePoint(100, 20, 3))
        viewport.zoom(by: 7)
        return ViewCubeLayout(viewport: viewport)
    }

    @Test func sidesAreTheDirectionsOfTheMenu() {
        #expect(ViewCubePart.top.direction == .above)
        #expect(ViewCubePart.front.direction == .front)
        #expect(ViewCubePart.right.direction == .side)
        #expect(Self.parts.count == 26 && Set(Self.parts.map(\.name)).count == 26)
        #expect(ViewCubePart(x: 1, y: -1, z: 1).name == "Top Front Right")
    }

    /// Looking at a part puts it in the middle, where it can be clicked again.
    @Test(arguments: [false, true]) func partsAreInTheMiddleWhenLookedAt(isOrthographic: Bool) {
        for part in Self.parts {
            #expect(length(part.direction.towardsViewer - normalize(part.place)) < 1e-9)
            #expect(ViewCubePart(facing: part.direction) == part)
            let layout = layout(part.direction, isOrthographic: isOrthographic)
            let middle = CGPoint(x: ViewCubeLayout.size.width / 2, y: ViewCubeLayout.size.height / 2)
            // Not exactly at the edge between two sides.
            #expect(layout.part(at: CGPoint(x: middle.x + 0.1, y: middle.y + 0.1)) == part)
            #expect(layout.highlight(of: part).contains(CGPoint(x: middle.x + 0.3, y: middle.y + 0.4)))
        }
    }

    @Test(arguments: [SpaceDirection.angled, SpaceDirection(yaw: 2, pitch: -0.7)], [false, true])
    func highlightIsWhatIsClicked(direction: SpaceDirection, isOrthographic: Bool) {
        let layout = layout(direction, isOrthographic: isOrthographic)
        #expect(ViewCubePart.sides.count(where: layout.isVisible) == 3)
        var found = Set<ViewCubePart>()
        for x in stride(from: 0.5, to: ViewCubeLayout.size.width, by: 1.7) {
            for y in stride(from: 0.5, to: ViewCubeLayout.size.height, by: 1.7) {
                let point = CGPoint(x: x, y: y), part = layout.part(at: point)
                if let part {
                    found.insert(part)
                    #expect(layout.highlight(of: part).contains(point))
                }
                #expect(layout.outline.contains(point) == (part != nil))
            }
        }
        // Three sides, nine edges and seven corners.
        #expect(found.count == 19)
    }

    /// Names are never mirrored, and upright when seen from the front.
    @Test func namesCanBeRead() {
        for side in ViewCubePart.sides {
            let straight = layout(side.direction).transform(onto: side)
            #expect(straight.a > 0.9 && straight.d > 0.9 && abs(straight.b) < 1e-9 && abs(straight.c) < 1e-9)
            let angled = layout(.angled)
            guard angled.isVisible(side) else { continue }
            let transform = angled.transform(onto: side)
            #expect(transform.a * transform.d - transform.b * transform.c > 0)
        }
    }

    @Test func axesStayInTheFrame() {
        for yaw in stride(from: 0, to: 6.3, by: 0.35) {
            for pitch in stride(from: -1.5, through: 1.5, by: 0.3) {
                for axis in layout(SpaceDirection(yaw: yaw, pitch: pitch)).axes {
                    let frame = CGRect(origin: .zero, size: ViewCubeLayout.size)
                    guard let name = axis.name else {
                        #expect(axis.isHidden)
                        continue
                    }
                    #expect(frame.insetBy(dx: 5, dy: 5).contains(name), "\(name) \(yaw) \(pitch)")
                }
            }
        }
        #expect(layout(.above).axes.map(\.axis) == [.x, .y])
        // The one going back is behind the cube.
        #expect(layout(.angled).axes.map(\.isHidden) == [false, true, false])
        for side in ViewCubePart.sides {
            for isOrthographic in [false, true] {
                let axes = layout(side.direction, isOrthographic: isOrthographic).axes
                #expect(axes.count == 2 && axes.allSatisfy { $0.name != nil }, "\(side.name)")
            }
        }
    }
}
