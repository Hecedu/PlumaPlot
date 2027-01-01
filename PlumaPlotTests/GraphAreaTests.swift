import CoreGraphics
import Testing
@testable import PlumaPlot

/// The sidebar covers a part of the picture. Viewports are for the rest.
struct GraphAreaTests {
    private let open = GraphArea(size: CGSize(width: 1100, height: 700), coveredWidth: 300)
    private let closed = GraphArea(size: CGSize(width: 1100, height: 700))

    @Test func partInViewIsNextToTheSidebar() {
        #expect(open.visibleSize == CGSize(width: 800, height: 700))
        #expect(open.visibleFrame == CGRect(x: 0, y: 0, width: 800, height: 700))
        #expect(closed.visibleSize == closed.size)
    }

    @Test func widerViewKeepsPointsInPlace() {
        var viewport = GraphViewport()
        viewport.pan(by: CGSize(width: 37, height: -12))
        let wide = viewport.widened(by: 300)
        for x in [-3.0, 0, 5] {
            let before = viewport.screenPoint(x: x, y: 1, in: open.visibleSize)
            let after = wide.screenPoint(x: x, y: 1, in: open.size)
            #expect(abs(before.x - after.x) < 1e-9 && before.y == after.y)
        }
        #expect(viewport.widened(by: 0) == viewport)
    }

    /// The window can get narrower than the sidebar.
    @Test func partInViewIsNeverNegative() {
        let area = GraphArea(size: CGSize(width: 360, height: 320), coveredWidth: 480)
        #expect(area.visibleSize == CGSize(width: 0, height: 320))
    }

    /// The window starts out small and without the sidebar. A narrow one grows when it opens.
    @Test(arguments: [
        [(1100.0, 300.0), (1100, 120), (1100, 0), (1100, 480)], [(360, 0), (480, 120), (1100, 300)],
        [(400, 0), (402, 2), (550, 150), (700, 300)],
    ], [0.0, 0.7])
    func middleStaysInTheMiddle(steps: [(Double, Double)], angle: Double) {
        let viewport = GraphViewport(center: CGPoint(x: 3, y: -2), scale: 90, angle: angle)
        for (width, coveredWidth) in steps {
            let area = GraphArea(size: CGSize(width: width, height: 700), coveredWidth: coveredWidth)
            // As the whole picture is drawn.
            let middle = viewport.widened(by: area.coveredWidth).screenPoint(x: 3, y: -2, in: area.size)
            #expect(abs(middle.x - area.visibleFrame.midX) < 1e-9 && abs(middle.y - 350) < 1e-9)
        }
    }

    @Test(arguments: [("x = 9", true), ("x = 2", false), ("x^2 + y^2 = 4", false), ("x > 7.5", true)])
    func contoursUnderTheSidebarAreOutOfView(text: String, isEmpty: Bool) throws {
        // Not an equation in x alone, which has no contour.
        let text = text.replacing("x =", with: "x + 0y =").replacing("x >", with: "x + 0y >")
        // The right edge of the part in view is at 6.67, and that of the picture at 11.67.
        let viewport = GraphViewport().widened(by: 300)
        let finder = try contourFinder(text, viewport: viewport, size: open.size)
        let contour = ContourCache.shared.contour(by: finder)
        try #require(!contour.isEmpty)
        #expect(contour.isEmpty(in: open.visibleFrame) == isEmpty)
    }
}
