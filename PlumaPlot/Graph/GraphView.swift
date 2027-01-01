//
//  GraphView.swift
//  PlumaPlot
//

import SwiftUI

/// A labeled point on the graph, in 2D or 3D.
struct GraphMarker {
    let point: SearchPoint
    /// Whether to make it stand out from the others.
    var isHighlighted = false
    /// Only called if there is room for it.
    let label: () -> String
}

extension SearchOutcome {
    /// The points, labeled with their coordinates.
    func markers(
        highlighting highlighted: SearchPoint?, format: @escaping (Double) -> String
    ) -> [GraphMarker] {
        points.map { point in
            GraphMarker(point: point, isHighlighted: point == highlighted) { point.text(format: format) }
        }
    }
}

/// The grid, axes, curves and markers, with the first function on top of the others. An equation in one
/// variable is a line at each of its solutions, and an inequality an area. Drag to pan, or drag a curve
/// to trace it; scroll or pinch to zoom.
struct GraphView: View {
    let functions: [PlottedFunction]
    var markers: [GraphMarker] = []
    var markerColor = Color.primary
    /// Shaded in the color of the markers.
    var range: GraphRange?
    /// That of all of the graph, with the covered part.
    @Binding var viewport: GraphViewport
    /// How much the sidebar covers on the right. Labels stay clear of it.
    var coveredWidth = 0.0
    /// With the axes, and the numbers and names on them.
    var isGridShown = true
    /// Finds those of equations in x and y and of inequalities.
    var contours = ContourUpdater()
    /// Not in a picture for a file.
    var isInteractive = true
    @State private var trace: CurveTrace?

    var body: some View {
        GeometryReader { geometry in
            let tracer = CurveTracer(viewport: viewport, size: geometry.size)
            let finders = finders(in: geometry.size)
            let contours = foundContours(by: finders)
            Canvas { context, size in
                if isGridShown { drawGrid(in: context, size: size) }
                drawRange(in: context, size: size)
                drawCurves(contours: contours, in: context, size: size)
                if isGridShown { drawLabels(in: context, size: size) }
                drawMarkers(in: context, size: size)
                drawTrace(in: context, size: size)
            }
            .accessibilityLabel("Graph")
            .onChange(of: finders, initial: true) { self.contours.update(to: finders) }
            .overlay { if isInteractive {
                GraphInput(
                    onPan: { viewport.pan(by: $0) },
                    onZoom: { viewport.zoom(by: $0, around: $1, in: geometry.size) },
                    isOnCurve: { tracer.grab(at: $0, in: functions) != nil },
                    onTraceStart: { location in
                        trace = tracer.grab(at: location, in: functions)
                        return trace != nil
                    },
                    onTrace: { trace?.pointer = $0 },
                    onTraceEnd: { trace = nil }
                )
                // The pointer would change over the sidebar.
                .padding(.trailing, coveredWidth)
            } }
        }
        .background(Color(nsColor: .textBackgroundColor))
    }

    /// Those of hidden functions are for their notes.
    private func finders(in size: CGSize) -> [PlottedFunction.ID: ContourFinder] {
        functions.reduce(into: [:]) { finders, function in
            finders[function.id] = ContourFinder(
                statement: function.statement, viewport: viewport, size: size
            )
        }
    }

    /// Only waits for the first one of a function, which would flash otherwise.
    private func foundContours(
        by finders: [PlottedFunction.ID: ContourFinder]
    ) -> [PlottedFunction.ID: ContourUpdater.Found] {
        var found = contours.found
        for function in functions where function.isVisible && found[function.id] == nil {
            guard let finder = finders[function.id] else { continue }
            found[function.id] = ContourUpdater.Found(
                request: finder, result: ContourCache.shared.contour(by: finder)
            )
        }
        return found
    }

    // MARK: Drawing

    private func visibleSize(of size: CGSize) -> CGSize {
        GraphArea(size: size, coveredWidth: coveredWidth).visibleSize
    }

    /// The grid lines across an axis: where they are on screen, and which multiples of `step` they are for.
    private func gridLines(
        across axis: MathExpression.Axis, step: Double, size: CGSize
    ) -> [(index: Int, position: Double)] {
        let range = viewport.visibleRange(along: axis, in: size)
        return (Int(floor(range.lowerBound / step))...Int(ceil(range.upperBound / step))).map { index in
            let value = Double(index) * step
            return (index, viewport.screenPoint(x: value, y: value, in: size).position(along: axis))
        }
    }

    private func drawGrid(in context: GraphicsContext, size: CGSize) {
        let spacing = GridSpacing(scale: viewport.scale)
        let minorStep = spacing.major / Double(spacing.subdivisions)
        var minor = Path(), major = Path(), axes = Path()

        for axis in [MathExpression.Axis.horizontal, .vertical] {
            for (index, position) in gridLines(across: axis, step: minorStep, size: size) {
                let line = axis.line(at: position, across: size)
                if index == 0 {
                    axes.addLines(line)
                } else if index.isMultiple(of: spacing.subdivisions) {
                    major.addLines(line)
                } else {
                    minor.addLines(line)
                }
            }
        }

        context.stroke(minor, with: .color(.primary.opacity(0.05)), lineWidth: 1)
        context.stroke(major, with: .color(.primary.opacity(0.13)), lineWidth: 1)
        context.stroke(axes, with: .color(.primary.opacity(0.55)), lineWidth: 1)
    }

    private func drawRange(in context: GraphicsContext, size: CGSize) {
        guard let range else { return }
        if let frame = range.frame(in: viewport, size: size) {
            context.fill(Path(frame), with: .color(markerColor.opacity(0.12)))
        }
        for edge in range.edges(in: viewport, size: size) {
            context.strokeRange(Path { $0.addLines(edge) }, color: markerColor)
        }
    }

    private func drawCurves(
        contours: [PlottedFunction.ID: ContourUpdater.Found], in context: GraphicsContext, size: CGSize
    ) {
        let sampler = CurveSampler(viewport: viewport, size: size)
        // From back to front: lower numbers are on top.
        for function in functions.reversed() where function.isVisible {
            var path = Path()
            let width = function.thickness
            var ends: [(point: CGPoint, isIncluded: Bool)] = []
            switch function.statement {
            case .function(let expression):
                // Steep parts go so far out of view that they would take millions of dashes.
                let bounds = CGRect(origin: .zero, size: size).insetBy(dx: -20, dy: -20)
                for segment in sampler.segments(for: expression) {
                    let lines = function.lineStyle == .solid
                        ? [segment] : segment.clipped(to: bounds)
                    lines.forEach { path.addLines($0) }
                }
                ends = expression.ends.map { end in
                    let point = CGPoint(input: end.input, value: end.value, along: expression.inputAxis)
                    return (viewport.screenPoint(x: point.x, y: point.y, in: size), end.isIncluded)
                }
            case .polar, .parametric:
                guard let curve = function.statement?.curve else { continue }
                for line in ParametricCache.shared.lines(for: curve, viewport: viewport, size: size) {
                    path.addLines(line.map(\.point))
                }
                ends = curve.endPoints.map {
                    (viewport.screenPoint(x: $0.point.x, y: $0.point.y, in: size), $0.isIncluded)
                }
            case .equation(let equation):
                let shapes = EquationSolver(viewport: viewport, size: size).shapes(of: equation)
                shapes.lines.forEach { path.addLines($0) }
                for area in shapes.areas {
                    context.fill(Path(area), with: .color(function.color.opacity(0.2)))
                }
            case .relation, .inequality:
                guard let found = contours[function.id] else { continue }
                let transform = found.transform(to: viewport, size: size)
                fill(found.result, movedBy: transform, color: function.color, lineWidth: width, in: context)
                found.result.lines.forEach { path.addLines($0) }
                if !transform.isIdentity { path = path.applying(transform) }
            case .points, .slider, .space, nil:
                break
            }
            ends += function.points.map { (viewport.screenPoint(x: $0.x, y: $0.y, in: size), true) }
            context.stroke(
                path, with: .color(function.color), style: function.lineStyle.stroke(width: width)
            )
            // Filled ones last, as hollow ones of another part may be in the same place.
            for end in ends.filter({ !$0.isIncluded }) + ends.filter(\.isIncluded) {
                drawEnd(
                    at: end.point, isFilled: end.isIncluded, color: function.color, lineWidth: width,
                    in: context
                )
            }
        }
    }

    /// A point, or where a part of a function ends. Hollow if the point isn't part of it.
    private func drawEnd(
        at point: CGPoint, isFilled: Bool, color: Color, lineWidth: Double, in context: GraphicsContext
    ) {
        // Core Graphics misbehaves with astronomically distant points.
        guard context.clipBoundingRect.insetBy(dx: -9, dy: -9).contains(point) else { return }
        let dot = Path(ellipseIn: CGRect(center: point, radius: lineWidth + 2))
        let background = Color(nsColor: .textBackgroundColor)
        context.fill(dot, with: .color(isFilled ? color : background))
        context.stroke(dot, with: .color(color), lineWidth: lineWidth)
    }

    /// Draws everything but the curves.
    private func fill(
        _ contour: Contour, movedBy transform: CGAffineTransform, color: Color, lineWidth: Double,
        in context: GraphicsContext
    ) {
        for dot in contour.dots {
            let frame = CGRect(center: dot.applying(transform), radius: lineWidth + 1.5)
            context.fill(Path(ellipseIn: frame), with: .color(color))
        }
        var context = context
        context.concatenate(transform)
        context.fill(contour.shading, with: .color(color.opacity(0.2)))
    }

    /// Numbers and axis names follow their axis, and stop at the edge of the view when the axis is
    /// off screen.
    private func drawLabels(in context: GraphicsContext, size: CGSize) {
        let spacing = GridSpacing(scale: viewport.scale)
        let origin = viewport.screenPoint(x: 0, y: 0, in: size)
        let visibleWidth = visibleSize(of: size).width
        let margin = 5.0

        // A backing in the background color keeps numbers legible over curves and grid lines. Looking up
        // the color takes time, so it is only done once.
        let backing = context.resolve(.color(Color(nsColor: .textBackgroundColor).opacity(0.8)))
        func draw(_ text: GraphicsContext.ResolvedText, in frame: CGRect) {
            context.fill(
                Path(roundedRect: frame.insetBy(dx: -2, dy: 0), cornerRadius: 3),
                with: backing
            )
            context.draw(text, in: frame)
        }

        // On the other side of the axis than the numbers.
        let xName = context.measured(.axisName("x"), in: size)
        let yName = context.measured(.axisName("y"), in: size)
        let xFrame = CGRect(
            origin: CGPoint(
                x: visibleWidth - xName.size.width - 2 * margin,
                y: (origin.y - xName.size.height - margin)
                    .clamped(fitting: xName.size.height, in: size.height, margin: margin)
            ),
            size: xName.size
        )
        var yFrame = CGRect(
            origin: CGPoint(
                x: (origin.x + 2 * margin)
                    .clamped(fitting: yName.size.width, in: visibleWidth, margin: margin),
                y: margin
            ),
            size: yName.size
        )
        // Both are in the top right corner if the axes are.
        if yFrame.insetBy(dx: -margin, dy: 0).intersects(xFrame) { yFrame.origin.y = xFrame.maxY }

        for axis in [MathExpression.Axis.horizontal, .vertical] {
            for (index, position) in gridLines(across: axis, step: spacing.major, size: size)
            where index != 0 {
                let (text, textSize) = context.measured(
                    Text(spacing.label(for: Double(index) * spacing.major))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary),
                    in: size
                )
                let place = axis == .horizontal
                    ? CGPoint(
                        x: position - textSize.width / 2,
                        y: (origin.y + margin)
                            .clamped(fitting: textSize.height, in: size.height, margin: margin)
                    )
                    : CGPoint(
                        x: (origin.x - textSize.width - margin)
                            .clamped(fitting: textSize.width, in: visibleWidth, margin: margin),
                        y: position - textSize.height / 2
                    )
                let frame = CGRect(origin: place, size: textSize), area = frame.insetBy(dx: -4, dy: -2)
                // Names go first where they meet, which is when an axis is at the edge.
                guard !area.intersects(xFrame), !area.intersects(yFrame) else { continue }
                draw(text, in: frame)
            }
        }
        draw(xName.text, in: xFrame)
        draw(yName.text, in: yFrame)
    }

    private func drawMarkers(in context: GraphicsContext, size: CGSize) {
        context.drawMarkers(
            markers.map { marker in
                let center = viewport.screenPoint(x: marker.point.x, y: marker.point.y, in: size)
                return (center, marker.isHighlighted, marker.label)
            },
            color: markerColor, visibleSize: visibleSize(of: size)
        )
    }

    /// The point held with the mouse, and a popup with its value. The popup stays in view when the
    /// point leaves it.
    private func drawTrace(in context: GraphicsContext, size: CGSize) {
        let tracer = CurveTracer(viewport: viewport, size: size)
        guard let trace, let traced = tracer.point(for: trace, in: functions) else { return }
        let format = CurveAnalyzer(viewport: viewport, size: size).formatted

        let center: CGPoint
        let label: String
        if let point = traced.point {
            center = viewport.screenPoint(x: point.x, y: point.y, in: size)
            var lines = ["x = \(format(point.x))", "y = \(format(point.y))"]
            if let name = traced.inputName {
                lines.insert("\(name) = \(format(traced.input))", at: 0)
            }
            if let radius = traced.radius { lines.insert("r = \(format(radius))", at: 0) }
            label = lines.joined(separator: "\n")
            context.drawDot(at: center, radius: 6, color: traced.function.color)
        } else {
            center = trace.pointer
            label = "\(traced.axis.name) = \(format(traced.input))\nUndefined"
        }

        context.drawPopup(
            label, at: center, color: traced.function.color, visibleSize: visibleSize(of: size)
        )
    }
}

#Preview {
    @Previewable @State var viewport = GraphViewport()
    GraphView(functions: [], viewport: $viewport)
}
