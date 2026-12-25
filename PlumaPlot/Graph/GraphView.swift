//
//  GraphView.swift
//  PlumaPlot
//

import SwiftUI

/// A labeled point on the graph.
struct GraphMarker {
    let x: Double
    let y: Double
    /// Whether to make it stand out from the others.
    var isHighlighted = false
    /// Only called if there is room for it.
    let label: () -> String
}

/// The grid, axes, curves and markers. An equation in one variable is a line at each of its
/// solutions, and an inequality an area. Drag to pan, or drag a curve to trace it; scroll or pinch to
/// zoom.
struct GraphView: View {
    let functions: [PlottedFunction]
    var markers: [GraphMarker] = []
    var markerColor = Color.primary
    /// Shaded in the color of the markers.
    var range: GraphRange?
    @Binding var viewport: GraphViewport
    @State private var trace: CurveTrace?

    var body: some View {
        GeometryReader { geometry in
            let tracer = CurveTracer(viewport: viewport, size: geometry.size)
            Canvas { context, size in
                drawGrid(in: context, size: size)
                drawRange(in: context, size: size)
                drawCurves(in: context, size: size)
                drawLabels(in: context, size: size)
                drawMarkers(in: context, size: size)
                drawTrace(in: context, size: size)
            }
            .accessibilityLabel("Graph")
            .overlay {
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
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
    }

    // MARK: Drawing

    private func drawGrid(in context: GraphicsContext, size: CGSize) {
        let spacing = GridSpacing(scale: viewport.scale)
        let minorStep = spacing.major / Double(spacing.subdivisions)
        var minor = Path(), major = Path(), axes = Path()

        for index in columnIndices(step: minorStep, size: size) {
            let x = viewport.screenPoint(x: Double(index) * minorStep, y: 0, in: size).x
            let line = Path { $0.addLines([CGPoint(x: x, y: 0), CGPoint(x: x, y: size.height)]) }
            if index == 0 {
                axes.addPath(line)
            } else if index.isMultiple(of: spacing.subdivisions) {
                major.addPath(line)
            } else {
                minor.addPath(line)
            }
        }
        for index in rowIndices(step: minorStep, size: size) {
            let y = viewport.screenPoint(x: 0, y: Double(index) * minorStep, in: size).y
            let line = Path { $0.addLines([CGPoint(x: 0, y: y), CGPoint(x: size.width, y: y)]) }
            if index == 0 {
                axes.addPath(line)
            } else if index.isMultiple(of: spacing.subdivisions) {
                major.addPath(line)
            } else {
                minor.addPath(line)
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
            context.stroke(
                Path { $0.addLines(edge) },
                with: .color(markerColor.opacity(0.8)),
                style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])
            )
        }
    }

    private func drawCurves(in context: GraphicsContext, size: CGSize) {
        let sampler = CurveSampler(viewport: viewport, size: size)
        for function in functions where function.isVisible {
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
                    let isLevel = expression.inputAxis == .horizontal
                    let (x, y) = isLevel ? (end.input, end.value) : (end.value, end.input)
                    return (viewport.screenPoint(x: x, y: y, in: size), end.isIncluded)
                }
            case .polar, .parametric:
                guard let curve = function.statement?.curve else { continue }
                let cache = ParametricCache.shared
                for line in cache.lines(for: curve, viewport: viewport, size: size) {
                    path.addLines(line.map(\.point))
                }
                ends = curve.endPoints.map {
                    (viewport.screenPoint(x: $0.point.x, y: $0.point.y, in: size), $0.isIncluded)
                }
            case .equation(let equation):
                let solutions = EquationSolver(viewport: viewport, size: size)
                    .solutions(of: equation)
                for value in solutions.values {
                    let line = GraphRange(axis: equation.variableAxis, start: value, end: nil)
                    line.edges(in: viewport, size: size).forEach { path.addLines($0) }
                }
                for range in solutions.ranges {
                    let area = GraphRange(
                        axis: equation.variableAxis, start: range.lowerBound, end: range.upperBound
                    )
                    guard let frame = area.frame(in: viewport, size: size) else { continue }
                    context.fill(Path(frame), with: .color(function.color.opacity(0.2)))
                }
            case .relation(let relation):
                let contour = ContourCache.shared.contour(of: relation, viewport: viewport, size: size)
                fill(contour, color: function.color, lineWidth: width, in: context)
                contour.outlines.forEach { path.addLines($0) }
            case .inequality(let inequality):
                let contour = ContourCache.shared
                    .contour(of: inequality, viewport: viewport, size: size)
                fill(contour, color: function.color, lineWidth: width, in: context)
                contour.outlines.forEach { path.addLines($0) }
            case .points, .slider, nil:
                break
            }
            ends += function.points.map { (viewport.screenPoint(x: $0.x, y: $0.y, in: size), true) }
            context.stroke(
                path, with: .color(function.color), style: function.lineStyle.stroke(width: width)
            )
            // Filled ones last, as hollow ones of another part may be in the same place.
            for end in ends.filter({ !$0.isIncluded }) + ends.filter(\.isIncluded) {
                draw(
                    end: end.point, isFilled: end.isIncluded, color: function.color,
                    lineWidth: width, in: context
                )
            }
        }
    }

    /// A point, or where a part of a function ends. Hollow if the point isn't part of it.
    private func draw(
        end point: CGPoint, isFilled: Bool, color: Color, lineWidth: Double,
        in context: GraphicsContext
    ) {
        // Core Graphics misbehaves with astronomically distant points.
        guard context.clipBoundingRect.insetBy(dx: -9, dy: -9).contains(point) else { return }
        let radius = lineWidth + 2
        let dot = Path(ellipseIn: CGRect(
            x: point.x - radius, y: point.y - radius, width: 2 * radius, height: 2 * radius
        ))
        let background = Color(nsColor: .textBackgroundColor)
        context.fill(dot, with: .color(isFilled ? color : background))
        context.stroke(dot, with: .color(color), lineWidth: lineWidth)
    }

    /// Draws everything but the curves.
    private func fill(
        _ contour: Contour, color: Color, lineWidth: Double, in context: GraphicsContext
    ) {
        let radius = lineWidth + 1.5
        for dot in contour.dots {
            let frame = CGRect(
                x: dot.x - radius, y: dot.y - radius, width: 2 * radius, height: 2 * radius
            )
            context.fill(Path(ellipseIn: frame), with: .color(color))
        }
        // In one go, so no seams show between them.
        let areas = Path { path in
            path.addRects(contour.areas)
            for shape in contour.shapes {
                path.addLines(shape)
                path.closeSubpath()
            }
        }
        context.fill(areas, with: .color(color.opacity(0.2)))
    }

    /// Numbers and axis names follow their axis, and stop at the edge of the view when the axis is
    /// off screen.
    private func drawLabels(in context: GraphicsContext, size: CGSize) {
        let spacing = GridSpacing(scale: viewport.scale)
        let origin = viewport.screenPoint(x: 0, y: 0, in: size)
        let margin = 5.0

        func resolve(_ value: Double) -> (text: GraphicsContext.ResolvedText, size: CGSize) {
            let text = context.resolve(
                Text(spacing.label(for: value))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            )
            return (text, text.measure(in: size))
        }
        // A backing in the background color keeps numbers legible over curves and grid lines.
        func draw(_ text: GraphicsContext.ResolvedText, in frame: CGRect) {
            context.fill(
                Path(roundedRect: frame.insetBy(dx: -2, dy: 0), cornerRadius: 3),
                with: .color(Color(nsColor: .textBackgroundColor).opacity(0.8))
            )
            context.draw(text, in: frame)
        }

        // On the other side of the axis than the numbers.
        func name(_ text: String) -> (text: GraphicsContext.ResolvedText, size: CGSize) {
            let text = context.resolve(
                Text(text).font(.system(.title3, design: .serif).italic()).foregroundStyle(.primary)
            )
            return (text, text.measure(in: size))
        }
        let xName = name("x"), yName = name("y")
        let xFrame = CGRect(
            origin: CGPoint(
                x: size.width - xName.size.width - 2 * margin,
                y: (origin.y - xName.size.height - margin)
                    .clamped(to: margin...max(margin, size.height - xName.size.height - margin))
            ),
            size: xName.size
        )
        var yFrame = CGRect(
            origin: CGPoint(
                x: (origin.x + 2 * margin)
                    .clamped(to: margin...max(margin, size.width - yName.size.width - margin)),
                y: margin
            ),
            size: yName.size
        )
        // Both are in the top right corner if the axes are.
        if yFrame.insetBy(dx: -margin, dy: 0).intersects(xFrame) { yFrame.origin.y = xFrame.maxY }

        /// Names go first where they meet, which is when an axis is at the edge.
        func drawNumber(_ text: GraphicsContext.ResolvedText, in frame: CGRect) {
            let area = frame.insetBy(dx: -4, dy: -2)
            guard !area.intersects(xFrame), !area.intersects(yFrame) else { return }
            draw(text, in: frame)
        }

        for index in columnIndices(step: spacing.major, size: size) where index != 0 {
            let value = Double(index) * spacing.major
            let label = resolve(value)
            let x = viewport.screenPoint(x: value, y: 0, in: size).x - label.size.width / 2
            let lowest = max(margin, size.height - label.size.height - margin)
            let y = (origin.y + margin).clamped(to: margin...lowest)
            drawNumber(label.text, in: CGRect(origin: CGPoint(x: x, y: y), size: label.size))
        }
        for index in rowIndices(step: spacing.major, size: size) where index != 0 {
            let value = Double(index) * spacing.major
            let label = resolve(value)
            let y = viewport.screenPoint(x: 0, y: value, in: size).y - label.size.height / 2
            let rightmost = max(margin, size.width - label.size.width - margin)
            let x = (origin.x - label.size.width - margin).clamped(to: margin...rightmost)
            drawNumber(label.text, in: CGRect(origin: CGPoint(x: x, y: y), size: label.size))
        }
        draw(xName.text, in: xFrame)
        draw(yName.text, in: yFrame)
    }

    /// Labels that would cover another label or point are left out; the search panel lists them all.
    /// With hundreds of points there is no room for labels, so it only tries the first ones.
    private func drawMarkers(in context: GraphicsContext, size: CGSize) {
        let background = Color(nsColor: .textBackgroundColor)
        let bounds = CGRect(origin: .zero, size: size)
        let points = markers
            .map { (marker: $0, center: viewport.screenPoint(x: $0.x, y: $0.y, in: size)) }
            .filter { bounds.insetBy(dx: -6, dy: -6).contains($0.center) }
        // The highlighted one gets its label first.
        let byPriority = points.filter(\.marker.isHighlighted)
            + points.filter { !$0.marker.isHighlighted }

        let dots = points.prefix(100).map {
            CGRect(x: $0.center.x - 6, y: $0.center.y - 6, width: 12, height: 12)
        }
        var labelFrames: [CGRect] = []
        var highlightedLabel: (() -> Void)?
        for (marker, center) in byPriority.prefix(100) {
            let text = context.resolve(
                Text(marker.label()).font(.callout.monospacedDigit()).foregroundStyle(.primary)
            )
            let textSize = text.measure(in: size)
            let width = textSize.width + 12, height = textSize.height + 4
            let gap = marker.isHighlighted ? 12.0 : 9
            // Above the point, or else below it.
            let frames = [center.y - height - gap, center.y + gap].map { y in
                CGRect(
                    x: (center.x - width / 2).clamped(to: 4...max(4, size.width - width - 4)), y: y,
                    width: width, height: height
                )
            }.filter { $0.minY >= 4 }
            let free = frames.first { frame in
                !labelFrames.contains { $0.intersects(frame) } && !dots.contains { $0.intersects(frame) }
            }
            guard let frame = free ?? (marker.isHighlighted ? frames.first : nil) else { continue }
            labelFrames.append(frame)
            let drawLabel = {
                let shape = Path(roundedRect: frame, cornerRadius: height / 2)
                context.fill(shape, with: .color(background.opacity(0.9)))
                context.stroke(shape, with: .color(.primary.opacity(0.15)), lineWidth: 1)
                context.draw(text, in: frame.insetBy(dx: 6, dy: 2))
            }
            if marker.isHighlighted { highlightedLabel = drawLabel } else { drawLabel() }
        }
        for (marker, center) in byPriority.reversed() {
            let radius = marker.isHighlighted ? 8.0 : 5
            let dot = CGRect(
                x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius
            )
            context.fill(Path(ellipseIn: dot.insetBy(dx: -2, dy: -2)), with: .color(background))
            context.fill(Path(ellipseIn: dot), with: .color(markerColor))
        }
        // It may have had no free place, so nothing may cover it.
        highlightedLabel?()
    }

    /// The point held with the mouse, and a popup with its value. The popup stays in view when the
    /// point leaves it.
    private func drawTrace(in context: GraphicsContext, size: CGSize) {
        let tracer = CurveTracer(viewport: viewport, size: size)
        guard let trace, let traced = tracer.point(for: trace, in: functions) else { return }
        let background = Color(nsColor: .textBackgroundColor)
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
            // Core Graphics misbehaves with astronomically distant points.
            if CGRect(origin: .zero, size: size).insetBy(dx: -9, dy: -9).contains(center) {
                let dot = CGRect(x: center.x - 6, y: center.y - 6, width: 12, height: 12)
                context.fill(Path(ellipseIn: dot.insetBy(dx: -2, dy: -2)), with: .color(background))
                context.fill(Path(ellipseIn: dot), with: .color(traced.function.color))
            }
        } else {
            center = trace.pointer
            let name = traced.axis == .horizontal ? "x" : "y"
            label = "\(name) = \(format(traced.input))\nUndefined"
        }

        let text = context.resolve(
            Text(label).font(.body.monospacedDigit()).foregroundStyle(.primary)
        )
        let textSize = text.measure(in: size)
        // Wide enough for most values, so it doesn't change size all the time.
        let width = max(textSize.width, 104) + 20, height = textSize.height + 12, gap = 14.0
        let anchor = CGPoint(
            x: center.x.clamped(to: 0...size.width), y: center.y.clamped(to: 0...size.height)
        )
        let isAbove = anchor.y - gap - height >= 4
        let frame = CGRect(
            x: (anchor.x - width / 2).clamped(to: 4...max(4, size.width - width - 4)),
            y: isAbove ? anchor.y - gap - height : anchor.y + gap,
            width: width, height: height
        )
        let shape = Path(roundedRect: frame, cornerRadius: 8)
        context.fill(shape, with: .color(background.opacity(0.95)))
        context.stroke(shape, with: .color(traced.function.color), lineWidth: 1.5)
        context.draw(text, in: frame.insetBy(dx: 10, dy: 6))
    }

    // MARK: Visible grid lines, as multiples of `step`

    private func columnIndices(step: Double, size: CGSize) -> ClosedRange<Int> {
        let left = viewport.mathPoint(at: .zero, in: size).x
        let right = viewport.mathPoint(at: CGPoint(x: size.width, y: 0), in: size).x
        return Int(floor(left / step))...Int(ceil(right / step))
    }

    private func rowIndices(step: Double, size: CGSize) -> ClosedRange<Int> {
        let top = viewport.mathPoint(at: .zero, in: size).y
        let bottom = viewport.mathPoint(at: CGPoint(x: 0, y: size.height), in: size).y
        return Int(floor(bottom / step))...Int(ceil(top / step))
    }
}

#Preview {
    @Previewable @State var viewport = GraphViewport()
    GraphView(functions: [], viewport: $viewport)
}
