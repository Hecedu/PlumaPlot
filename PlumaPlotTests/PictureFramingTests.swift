import CoreGraphics
import Testing
@testable import PlumaPlot

/// Only numbers, so it needs no windows.
@MainActor struct PictureFramingTests {
    private static let window = CGSize(width: 800, height: 600)

    private func layout(_ shape: PictureShape, areSidesSwapped: Bool = false) -> PictureLayout {
        PictureLayout(
            shape: shape, areSidesSwapped: areSidesSwapped, custom: CGSize(width: 1000, height: 500),
            window: Self.window
        )
    }

    /// The window shows x from −8 to 8 and y from −6 to 6, and there is a plot from (1, 1) to (3, 5).
    private func framing(_ shape: PictureShape) -> PictureFraming {
        PictureFraming(layout: layout(shape), subjects: [
            PictureSubject(kind: .view, size: CGSize(width: 16, height: 12)),
            PictureSubject(kind: .plots, center: CGPoint(x: 2, y: 3), size: CGSize(width: 2, height: 4)),
            PictureSubject(kind: .origin),
        ], viewport: GraphViewport(center: .zero, scale: 50))
    }

    private func isClose(_ first: Double, _ second: Double) -> Bool { abs(first - second) < 1e-6 }

    // MARK: Shapes

    @Test func shapesHaveTheirPixels() {
        for shape in PictureShape.allCases {
            guard let pixels = shape.pixels else { continue }
            #expect(ExportSize.medium.pixels(for: layout(shape)) == pixels, "\(shape)")
            let swapped = ExportSize.medium.pixels(for: layout(shape, areSidesSwapped: true))
            let expected = shape.canSwapSides ? CGSize(width: pixels.height, height: pixels.width) : pixels
            #expect(swapped == expected, "\(shape)")
        }
        #expect(ExportSize.medium.pixels(for: layout(.window)) == CGSize(width: 1600, height: 1200))
        #expect(ExportSize.medium.pixels(for: layout(.custom)) == CGSize(width: 1000, height: 500))
        #expect(ExportSize.large.pixels(for: layout(.square)) == CGSize(width: 2160, height: 2160))
        #expect(ExportSize.small.pixels(for: layout(.square)) == CGSize(width: 540, height: 540))
    }

    @Test func everyShapeIsInTheList() {
        let listed = PictureShape.groups.flatMap(\.shapes) + [.window, .custom]
        #expect(listed.count == PictureShape.allCases.count && Set(listed) == Set(PictureShape.allCases))
    }

    /// Large enough to read, wherever it is looked at.
    @Test func sizesArePlausibleInPoints() {
        for shape in PictureShape.allCases {
            let size = layout(shape).size
            #expect(min(size.width, size.height) >= 240 && max(size.width, size.height) <= 2000, "\(shape)")
        }
        #expect(layout(.phone).size == CGSize(width: 402, height: 874))
        #expect(layout(.phone).hasCoveredParts && !layout(.phone, areSidesSwapped: true).hasCoveredParts)
    }

    @Test func customSidesHaveLimits() {
        let layout = PictureLayout(
            shape: .custom, areSidesSwapped: false, custom: CGSize(width: 1, height: 1e6), window: Self.window
        )
        #expect(ExportSize.medium.pixels(for: layout) == CGSize(width: 16, height: 8192))
        #expect(ExportSize.large.pixels(for: layout).height == 8192)
    }

    // MARK: Aligning

    @Test func startsAsInWindow() {
        let framing = framing(.window)
        #expect(framing.viewport.center == .zero && isClose(framing.viewport.scale, 50))
    }

    /// Nothing that was in the window gets lost.
    @Test(arguments: PictureShape.allCases) func fittingShowsAllOfTheView(shape: PictureShape) {
        let framing = framing(shape), frame = framing.subjectFrame
        #expect(CGRect(origin: .zero, size: framing.size).insetBy(dx: -1e-6, dy: -1e-6).contains(frame))
        #expect(isClose(frame.width, framing.size.width) || isClose(frame.height, framing.size.height))
    }

    @Test(arguments: PictureShape.allCases) func fillingLeavesNoSpace(shape: PictureShape) {
        var framing = framing(shape)
        framing.zoom(to: .filled)
        #expect(framing.subjectFrame.insetBy(dx: -1e-6, dy: -1e-6)
            .contains(CGRect(origin: .zero, size: framing.size)))
    }

    @Test func subjectTouchesTheMargins() {
        var framing = framing(.square)
        framing.select(.plots)
        framing.setMargin(0.1)
        // 540 points wide, so the margin is 54.
        #expect(isClose(framing.subjectFrame.height, 432) && isClose(framing.subjectFrame.midX, 270))
        framing.align(.left)
        #expect(isClose(framing.subjectFrame.minX, 54))
        framing.align(.right)
        #expect(isClose(framing.subjectFrame.maxX, 486))
        framing.zoom(by: 0.5)
        #expect(framing.fit == nil && isClose(framing.subjectFrame.maxX, 486))
        framing.align(PictureFraming.Vertical.top)
        #expect(isClose(framing.subjectFrame.minY, 54))
        framing.align(PictureFraming.Vertical.bottom)
        #expect(isClose(framing.subjectFrame.maxY, 486))
    }

    @Test func fittingStaysClearOfCoveredParts() {
        var framing = framing(.story)
        framing.select(.plots)
        framing.setMargin(0)
        let layout = framing.layout
        #expect(isClose(layout.coveredTop, 125))
        #expect(framing.subjectFrame.minY >= layout.coveredTop - 1e-6)
        #expect(framing.subjectFrame.maxY <= framing.size.height - layout.coveredBottom + 1e-6)
    }

    @Test func originGoesIntoACorner() {
        var framing = framing(.square)
        framing.select(.origin)
        let scale = framing.viewport.scale
        framing.setMargin(0.1)
        framing.align(.left)
        framing.align(.bottom)
        let origin = framing.viewport.screenPoint(x: 0, y: 0, in: framing.size)
        #expect(isClose(origin.x, 54) && isClose(origin.y, 486))
        // There is nothing to fit.
        #expect(framing.viewport.scale == scale && framing.fit == nil)
        framing.zoom(to: .whole)
        #expect(framing.fit == nil)
        framing.select(.plots)
        #expect(framing.fit == .whole)
    }

    /// A line across the window has no height, and a single point nothing at all.
    @Test func flatPlotsAreFitted() {
        for size in [CGSize(width: 16, height: 0), CGSize(width: 0, height: 12), .zero] {
            var framing = PictureFraming(
                layout: layout(.square), subjects: [PictureSubject(kind: .plots, size: size)],
                viewport: GraphViewport()
            )
            framing.select(.plots)
            framing.zoom(to: .filled)
            framing.zoom(to: .whole)
            #expect(framing.viewport.scale.isFinite && framing.viewport.scale > 0)
            if size != .zero {
                let frame = framing.subjectFrame
                #expect(isClose(max(frame.width, frame.height), framing.area.width))
            }
        }
    }

    // MARK: Other sides

    @Test func alignmentHoldsInOtherShapes() {
        var framing = framing(.square)
        framing.select(.plots)
        framing.align(.left)
        for shape in PictureShape.allCases {
            framing.change(to: layout(shape))
            #expect(isClose(framing.subjectFrame.minX, framing.area.minX), "\(shape)")
            #expect(framing.area.insetBy(dx: -1e-6, dy: -1e-6).contains(framing.subjectFrame), "\(shape)")
        }
    }

    /// Trying other shapes and coming back doesn't zoom out more and more.
    @Test func handPlacementSurvivesOtherShapes() {
        var framing = framing(.square)
        framing.zoom(by: 3, around: CGPoint(x: 100, y: 100))
        framing.nudge(by: CGSize(width: 20, height: 5))
        let viewport = framing.viewport
        for shape in PictureShape.allCases {
            framing.change(to: layout(shape))
            // Still shows what it showed.
            #expect(framing.size.width / framing.viewport.scale >= 540 / viewport.scale - 1e-9)
            #expect(framing.size.height / framing.viewport.scale >= 540 / viewport.scale - 1e-9)
        }
        framing.change(to: layout(.square))
        #expect(isClose(framing.viewport.scale, viewport.scale) && framing.viewport.center == viewport.center)
    }

    // MARK: By hand

    @Test func zoomingStaysAtThePointer() {
        var framing = framing(.square)
        let pointer = CGPoint(x: 100, y: 400), before = framing.viewport.mathPoint(at: pointer, in: framing.size)
        framing.zoom(by: 2, around: pointer)
        let after = framing.viewport.mathPoint(at: pointer, in: framing.size)
        #expect(isClose(before.x, after.x) && isClose(before.y, after.y))
        #expect(framing.horizontal == nil && framing.vertical == nil && framing.fit == nil)
        framing.reset()
        #expect(framing == self.framing(.square))
    }

    @Test func zoomingKeepsWhatWasAligned() {
        var framing = framing(.square)
        framing.select(.plots)
        framing.align(.left)
        framing.zoom(by: 0.7, around: CGPoint(x: 500, y: 20))
        #expect(framing.horizontal == .left && isClose(framing.subjectFrame.minX, framing.area.minX))
    }

    @Test func draggingSnapsAndLetsGo() {
        var framing = framing(.square)
        framing.select(.plots)
        framing.zoom(by: 0.5)
        let start = framing
        func drag(x: Double, y: Double, within distance: Double = 8) -> PictureFraming.Snap {
            framing.drag(from: start, by: CGSize(width: x, height: y), snappingWithin: distance)
        }
        #expect(drag(x: 5, y: -3) == PictureFraming.Snap(x: 270, y: 270))
        #expect(framing.viewport == start.viewport && framing.horizontal == .center)
        #expect(drag(x: 30, y: 0) == PictureFraming.Snap(x: nil, y: 270))
        #expect(framing.horizontal == nil && framing.vertical == .center)
        #expect(isClose(framing.subjectFrame.midX, 300))
        // To the left margin.
        let distance = start.area.minX - start.subjectFrame.minX
        #expect(drag(x: distance + 4, y: 0).x == start.area.minX && framing.horizontal == .left)
        #expect(isClose(framing.subjectFrame.minX, start.area.minX))
        // Onto a third.
        #expect(drag(x: 94, y: 0).x == 360 && framing.horizontal == nil)
        #expect(isClose(framing.subjectFrame.midX, 360))
        // Without snapping.
        #expect(drag(x: 5, y: 3, within: 0) == PictureFraming.Snap())
        #expect(isClose(framing.subjectFrame.midX, 275) && isClose(framing.subjectFrame.midY, 273))
    }

    @Test func nudgingKeepsTheOtherAxis() {
        var framing = framing(.square)
        framing.select(.plots)
        let frame = framing.subjectFrame
        framing.nudge(by: CGSize(width: 1, height: 0))
        #expect(isClose(framing.subjectFrame.minX, frame.minX + 1) && isClose(framing.subjectFrame.minY, frame.minY))
        #expect(framing.horizontal == nil && framing.vertical == .center)
    }

    // MARK: Plots

    private func bounds(_ texts: String...) -> CGRect? {
        PlotBounds.bounds(
            of: functions(texts), in: GraphViewport(center: .zero, scale: 50), size: Self.window
        )
    }

    private func expect(_ box: CGRect?, x: ClosedRange<Double>, y: ClosedRange<Double>) throws {
        let box = try #require(box)
        let isRight = abs(box.minX - x.lowerBound) < 0.05 && abs(box.maxX - x.upperBound) < 0.05
            && abs(box.minY - y.lowerBound) < 0.05 && abs(box.maxY - y.upperBound) < 0.05
        #expect(isRight, "\(box)")
    }

    @Test func plotsHaveABox() throws {
        try expect(bounds("x^2 + y^2 = 4"), x: -2...2, y: -2...2)
        try expect(bounds("(x - 3)^2 + (y - 1)^2 < 4"), x: 1...5, y: -1...3)
        try expect(bounds("sin(x)"), x: -8...8, y: -1...1)
        // Up to where it leaves the window.
        try expect(bounds("x^2 - 3"), x: -3...3, y: -3...6)
        try expect(bounds("x = 2"), x: 2...2, y: -6...6)
        try expect(bounds("(1, 2)"), x: 1...1, y: 2...2)
        // Points count wherever they are.
        try expect(bounds("x^2 + y^2 = 4", "(20, 0)"), x: -2...20, y: -2...2)
        #expect(bounds() == nil && bounds("y = 100") == nil)
        var hidden = PlottedFunction("x")
        hidden.isVisible = false
        #expect(PlotBounds.bounds(of: [hidden], in: GraphViewport(), size: Self.window) == nil)
    }
}

private extension PictureFraming {
    /// The subject on the picture.
    var subjectFrame: CGRect {
        CGRect(
            center: viewport.screenPoint(x: subject.center.x, y: subject.center.y, in: size), size: CGSize(
                width: subject.size.width * viewport.scale, height: subject.size.height * viewport.scale
            )
        )
    }
}
