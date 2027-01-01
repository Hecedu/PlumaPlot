import CoreGraphics
import Testing
@testable import PlumaPlot

/// Turning a fractal in the sheet for an export.
@MainActor struct ExportRotationTests {
    private static let size = CGSize(width: 800, height: 600)
    private let degree = Double.pi / 180
    private let pointer = CGPoint(x: 200, y: 150)

    private func model(angle: Double = 0, shape: PictureShape = .window) -> ExportModel {
        var viewport = GraphViewport(
            center: CGPoint(x: -0.7, y: 0.2), scale: 400, scaleRange: FractalSet.scaleRange
        )
        viewport.turn(to: angle)
        return ExportModel(
            scene: ExportScene(
                content: .fractal(
                    set: .mandelbrot, viewport: viewport, detail: 1, palette: FractalPalette.all[0]
                ), size: Self.size, isGridShown: false
            ), options: ExportOptions(shape: shape)
        )
    }

    /// Of the file.
    private func viewport(_ model: ExportModel) -> GraphViewport {
        guard case .fractal(_, let viewport, _, _) = model.framedScene.content else { return GraphViewport() }
        return viewport
    }

    private func twist(_ model: ExportModel, by degrees: Double) -> Int {
        (0..<Int(abs(degrees) * 2)).count { _ in
            model.twist(by: (degrees < 0 ? -0.5 : 0.5) * degree, around: pointer)
        }
    }

    /// Where the corners of the window are in the picture.
    private func windowCorners(_ model: ExportModel) -> [CGPoint] {
        guard case .fractal(_, let window, _, _) = model.scene.content else { return [] }
        return [(0, 0), (800, 0), (0, 600), (800, 600)].map { x, y in
            let point = window.mathPoint(at: CGPoint(x: x, y: y), in: Self.size)
            return viewport(model).screenPoint(x: point.x, y: point.y, in: model.framing.size)
        }
    }

    // MARK: Twisting

    @Test func twistSnapsAsInTheWindow() {
        let model = model()
        let start = viewport(model)
        #expect(twist(model, by: 5) == 0)
        // Nothing was let go of either.
        #expect(viewport(model) == start && model.fit == .whole && model.horizontal == .center)
        #expect(twist(model, by: 88) == 0)
        model.endTwist(around: pointer)
        #expect(viewport(model).angle == .pi / 2)
        #expect(twist(model, by: 45) == 0 && twist(model, by: -41) == 1)
        #expect(viewport(model).angle == .pi / 2)
    }

    /// Like zooming at the pointer.
    @Test func pointerKeepsItsPlaceAndSize() {
        let model = model(angle: 0.3)
        let start = viewport(model), place = start.mathPoint(at: pointer, in: Self.size)
        _ = twist(model, by: 40)
        let end = viewport(model)
        #expect(abs(end.angle - 0.3 - 40 * degree) < 1e-9 && end.scale == start.scale)
        #expect(end.screenPoint(x: place.x, y: place.y, in: Self.size).distance(to: pointer) < 1e-6)
        #expect(model.horizontal == nil && model.vertical == nil && model.fit == nil)
    }

    /// Aligned on purpose, all of the set stays in the picture at any angle.
    @Test func alignedSetStaysAligned() {
        let model = model(shape: .story)
        model.subjectKind = .wholeSet
        model.margin = 0
        for _ in 0..<12 {
            _ = twist(model, by: 17)
            #expect(model.horizontal == .center && model.vertical == .center && model.fit == .whole)
            let bounds = FractalSet.mandelbrot.bounds, size = model.framing.size
            let middle = viewport(model).screenPoint(x: bounds.midX, y: bounds.midY, in: size)
            #expect(middle.distance(to: model.framing.area.center) < 1e-6)
            for (x, y) in [(bounds.minX, bounds.minY), (bounds.maxX, bounds.maxY), (bounds.minX, bounds.maxY)] {
                let corner = viewport(model).screenPoint(x: x, y: y, in: size)
                #expect(CGRect(origin: .zero, size: size).insetBy(dx: -1e-6, dy: -1e-6).contains(corner))
            }
        }
    }

    /// Both can be done with the same fingers.
    @Test func draggingGoesOnAfterATwist() {
        let model = model()
        model.drag(by: CGSize(width: 50, height: 0), snappingWithin: 0)
        _ = twist(model, by: 35)
        let before = viewport(model), place = before.mathPoint(at: pointer, in: Self.size)
        model.drag(by: CGSize(width: 10, height: 20), snappingWithin: 0)
        let after = viewport(model).screenPoint(x: place.x, y: place.y, in: Self.size)
        #expect(after.distance(to: CGPoint(x: 210, y: 170)) < 1e-6)
        #expect(viewport(model).angle == before.angle)
    }

    // MARK: Buttons

    @Test func buttonsGoToTheNextQuarterTurn() {
        let model = model(angle: 0.3)
        model.rotate(.left)
        #expect(viewport(model).angle == .pi / 2)
        model.rotate(.right)
        #expect(viewport(model).angle == 0)
        model.rotate(.right)
        #expect(viewport(model).angle == -.pi / 2)
    }

    /// Everything that was in the window stays in the picture, as large as possible.
    @Test func turnedViewIsFitted() {
        let model = model(shape: .story)
        let upright = viewport(model).scale
        model.rotate(.left)
        #expect(model.fit == .whole && viewport(model).scale > 1.3 * upright)
        let frame = CGRect(origin: .zero, size: model.framing.size).insetBy(dx: -1e-6, dy: -1e-6)
        #expect(windowCorners(model).allSatisfy(frame.contains))
        // Also at odd angles, once it is asked for.
        _ = twist(model, by: 40)
        model.fit = .whole
        #expect(windowCorners(model).allSatisfy(frame.contains))
    }

    /// What was placed by hand turns around the middle of the picture.
    @Test func buttonsKeepTheMiddle() {
        let model = model()
        model.zoom(by: 2, around: pointer)
        let start = viewport(model)
        model.rotate(.left)
        let end = viewport(model)
        #expect(start.center.distance(to: end.center) < 1e-9 && end.scale == start.scale)
    }

    @Test func resetIsAsInTheWindow() {
        let model = model(angle: 0.3)
        let start = viewport(model)
        model.rotate(.left)
        model.zoom(by: 3)
        model.reset()
        #expect(viewport(model).angle == start.angle && viewport(model).scale == start.scale)
        #expect(viewport(model).center.distance(to: start.center) < 1e-9)
    }

    /// The angle is about the picture, whatever its sides are.
    @Test func otherShapesKeepTheAngle() {
        let model = model()
        _ = twist(model, by: 35)
        let angle = viewport(model).angle
        for shape in [PictureShape.phone, .banner, .square] {
            model.options.shape = shape
            #expect(viewport(model).angle == angle)
        }
    }

    @Test func onlyFractalsTurn() {
        let graph = ExportScene.Content.graph(functions: [], viewport: GraphViewport())
        let space = ExportScene.Content.space(
            functions: [], viewport: SpaceViewport(), isSurfaceGridShown: true
        )
        for content in [graph, space] {
            let model = ExportModel(scene: ExportScene(content: content, size: Self.size, isGridShown: true))
            let framing = model.framing
            #expect(model.angle == nil && twist(model, by: 40) == 0)
            model.rotate(.left)
            model.endTwist(around: pointer)
            #expect(model.framing == framing)
        }
    }
}
