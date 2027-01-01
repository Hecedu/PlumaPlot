//
//  PictureSubjects.swift
//  PlumaPlot
//

import SwiftUI

extension ExportScene {
    /// What there is to align, starting with what the window shows.
    var subjects: [PictureSubject] {
        switch content {
        case .graph(let functions, let viewport):
            let plots = PlotBounds.bounds(of: functions, in: viewport, size: size).map { bounds in
                PictureSubject(kind: .plots, center: bounds.center, size: bounds.size)
            }
            return [view(of: viewport), plots, PictureSubject(kind: .origin)].compactMap(\.self)
        case .space(_, let viewport, _, _):
            // In every direction, so that the cube doesn't change size while turning.
            let reach = 2 * SpaceProjection.reach
            return [
                PictureSubject(
                    kind: .view, size: CGSize(width: reach, height: reach), padding: SpaceProjection.margin
                ),
                PictureSubject(kind: .cube, size: Self.cubeSize(in: viewport), padding: SpaceProjection.margin),
            ]
        case .fractal(let set, let viewport, _, _):
            let bounds = set.bounds
            let wholeSet = PictureSubject(kind: .wholeSet, center: bounds.center, size: bounds.size)
            return [turned(view(of: viewport), uprightAt: viewport.angle), turned(wholeSet, uprightAt: 0)]
        }
    }

    private func view(of viewport: GraphViewport) -> PictureSubject {
        PictureSubject(kind: .view, center: viewport.center, size: size / viewport.scale)
    }

    /// On the plane of the picture, which turns along with a fractal: with the box around it.
    private func turned(_ subject: PictureSubject, uprightAt angle: Double) -> PictureSubject {
        let pictureAngle = pictureAngle ?? 0, size = subject.size
        let cosine = abs(cos(pictureAngle - angle)), sine = abs(sin(pictureAngle - angle))
        var turned = subject
        turned.center = GraphViewport(
            center: subject.center, scale: 1, angle: pictureAngle, scaleRange: FractalSet.scaleRange
        ).upright.center
        turned.size = CGSize(
            width: size.width * cosine + size.height * sine, height: size.width * sine + size.height * cosine
        )
        return turned
    }

    /// As it is seen, in units of the cube, with its middle in the middle.
    private static func cubeSize(in viewport: SpaceViewport) -> CGSize {
        let projection = SpaceProjection(viewport: viewport, size: CGSize(width: 1000, height: 1000))
        var size = CGSize.zero
        for corner in 0..<8 {
            // One bit for each axis.
            let place = SpacePoint { corner >> $0.rawValue & 1 == 0 ? -1 : 1 }
            let point = projection.project(unit: place).point
            size.width = max(size.width, 2 * abs(point.x - projection.middle.x) / projection.scale)
            size.height = max(size.height, 2 * abs(point.y - projection.middle.y) / projection.scale)
        }
        return size
    }

    /// The plane that a picture of it shows at first, for its limits.
    private var plane: GraphViewport {
        switch content {
        case .graph(_, let viewport): viewport
        // Its sides are those of the picture, however the fractal is turned.
        case .fractal(_, let viewport, _, _): viewport.upright
        case .space: GraphViewport(center: .zero, scale: 100, scaleRange: 1...20_000)
        }
    }

    func framing(for layout: PictureLayout) -> PictureFraming {
        PictureFraming(layout: layout, subjects: subjects, viewport: plane)
    }

    /// The same with the sides and the place of a picture.
    func framed(by framing: PictureFraming) -> ExportScene {
        let content: Content = switch content {
        case .graph(let functions, _): .graph(functions: functions, viewport: framing.viewport)
        case .space(let functions, let viewport, let isSurfaceGridShown, _):
            .space(
                functions: functions, viewport: viewport, isSurfaceGridShown: isSurfaceGridShown,
                placement: framing.viewport
            )
        case .fractal(let set, _, let detail, let palette):
            .fractal(
                set: set, viewport: framing.viewport.turnedBack(to: pictureAngle ?? 0), detail: detail,
                palette: palette
            )
        }
        return ExportScene(content: content, size: framing.size, isGridShown: isGridShown)
    }

    /// How a fractal is turned in the picture. Missing in the other modes.
    var pictureAngle: Double? {
        guard case .fractal(_, let viewport, _, _) = content else { return nil }
        return turnedAngle ?? viewport.angle
    }

    /// What the cube has in it, and where it is seen from. Missing in the other modes.
    var spaceViewport: SpaceViewport? {
        get {
            guard case .space(_, let viewport, _, _) = content else { return nil }
            return viewport
        }
        set {
            guard let newValue, case .space(let functions, _, let isSurfaceGridShown, let placement) = content
            else { return }
            content = .space(
                functions: functions, viewport: newValue, isSurfaceGridShown: isSurfaceGridShown,
                placement: placement
            )
        }
    }
}

/// The box around the plots of a graph.
enum PlotBounds {
    /// Around the parts of the curves and areas that are in view, and all single points. In math units, and
    /// missing if there are none.
    static func bounds(of functions: [PlottedFunction], in viewport: GraphViewport, size: CGSize) -> CGRect? {
        let view = CGRect(origin: .zero, size: size)
        guard !view.isEmpty else { return nil }
        var box = CGRect.null
        func add(_ point: CGPoint) {
            guard point.isFinite else { return }
            box = box.union(CGRect(origin: point, size: .zero))
        }
        func add(_ line: [CGPoint]) { line.clipped(to: view).joined().forEach { add($0) } }
        func add(_ area: CGRect) { box = box.union(area.intersection(view)) }

        for function in functions where function.isVisible {
            switch function.statement {
            case .function(let expression):
                CurveSampler(viewport: viewport, size: size).segments(for: expression).forEach { add($0) }
            case .polar, .parametric:
                guard let curve = function.statement?.curve else { continue }
                ParametricCache.shared.lines(for: curve, viewport: viewport, size: size)
                    .forEach { add($0.map(\.point)) }
            case .equation(let equation):
                let shapes = EquationSolver(viewport: viewport, size: size).shapes(of: equation)
                shapes.lines.forEach { add($0) }
                shapes.areas.forEach { add($0) }
            case .relation, .inequality:
                guard let finder = ContourFinder(statement: function.statement, viewport: viewport, size: size)
                else { continue }
                let contour = ContourCache.shared.contour(by: finder)
                contour.segments.forEach { add([$0.start, $0.end]) }
                contour.dots.filter(view.contains).forEach { add($0) }
                contour.areas.forEach { add($0) }
                contour.shapes.joined().filter(view.contains).forEach { add($0) }
            case .points, .slider, .space, nil:
                break
            }
            for point in function.points { add(viewport.screenPoint(x: point.x, y: point.y, in: size)) }
        }
        guard !box.isNull else { return nil }
        let corner = viewport.mathPoint(at: CGPoint(x: box.minX, y: box.maxY), in: size)
        return CGRect(origin: corner, size: box.size / viewport.scale)
    }
}
