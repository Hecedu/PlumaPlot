//
//  CurveTracer.swift
//  PlumaPlot
//

import CoreGraphics

/// A curve held with the mouse.
struct CurveTrace {
    let functionID: PlottedFunction.ID
    /// The curve that is held.
    let curve: Curve
    /// From the pointer to where the curve was grabbed, along the axis of the function's input.
    /// Without it, the point would start somewhere else on a steep curve.
    let offset: Double
    var pointer: CGPoint

    enum Curve {
        /// The function itself, or one line of an equation.
        case expression(MathExpression)
        case relation(MathRelation)
        case parametric(any ParametricCurve)
        /// A single point, which stays where it is.
        case point(CGPoint)
    }
}

/// Finds the curve under the pointer, and follows it.
struct CurveTracer {
    let viewport: GraphViewport
    let size: CGSize

    /// How wide the area around a curve is that grabs it. Much wider than the line, so it is easy
    /// to hit.
    static let grabWidth = 20.0

    struct TracedPoint {
        let function: PlottedFunction
        var axis = MathExpression.Axis.horizontal
        /// The x of the point, or the y on a sideways curve, or the angle or t on a parametric one.
        let input: Double
        /// The variable of a parametric curve.
        var inputName: String?
        /// How far a polar curve is from the origin at that angle.
        var radius: Double?
        /// Missing where the function is undefined.
        let point: SearchPoint?
    }

    /// Grabs the curve closest to a location, if one is close enough. Of equally close ones it
    /// takes the one drawn on top.
    func grab(at location: CGPoint, in functions: [PlottedFunction]) -> CurveTrace? {
        let reach = Self.grabWidth / 2
        let sampler = CurveSampler(viewport: viewport, size: size)
        var closest: (distance: Double, trace: CurveTrace)?

        // In the order they are drawn, so the last one is on top.
        for function in functions.reversed() where function.isVisible {
            func offer(_ curve: CurveTrace.Curve, distance: Double, upTo limit: Double, offset: Double = 0) {
                guard distance <= closest?.distance ?? limit else { return }
                closest = (distance, CurveTrace(
                    functionID: function.id, curve: curve, offset: offset, pointer: location
                ))
            }
            if case .relation(let relation) = function.statement,
               let point = closestPoint(on: relation, to: location) {
                offer(.relation(relation), distance: point.distance(to: location), upTo: reach)
            }
            if let curve = function.statement?.curve,
               let sample = closestSample(on: curve, to: location) {
                offer(.parametric(curve), distance: sample.point.distance(to: location), upTo: reach)
            }
            for expression in curves(of: function) {
                let position = location.position(along: expression.inputAxis)
                // The rest of the curve is out of reach.
                let nearby = position - reach...position + reach
                for segment in sampler.segments(for: expression, between: nearby) {
                    for (start, end) in zip(segment, segment.dropFirst()) {
                        let point = location.closestPoint(onLineFrom: start, to: end)
                        let distance = point.distance(to: location)
                        // Most are too far away. Checked before the curve is copied, for speed.
                        guard distance <= closest?.distance ?? reach else { continue }
                        offer(
                            .expression(expression), distance: distance, upTo: reach,
                            offset: point.position(along: expression.inputAxis) - position
                        )
                    }
                }
            }
            // After the best-fit line, to win from it when the pointer is on the dot.
            for point in function.points {
                let place = viewport.screenPoint(x: point.x, y: point.y, in: size)
                let radius = function.thickness + 3
                let distance = max(0, place.distance(to: location) - radius)
                offer(.point(point), distance: distance, upTo: reach - 5)
            }
        }
        return closest?.trace
    }

    private func curves(of function: PlottedFunction) -> [MathExpression] {
        switch function.statement {
        case .function(let expression): [expression]
        case .equation(let equation):
            EquationSolver(viewport: viewport, size: size).lines(for: equation)
        case .polar, .parametric, .points, .slider, .relation, .inequality, .space, nil: []
        }
    }

    /// The place on a parametric curve closest to a location, of the part in view.
    private func closestSample(
        on curve: some ParametricCurve, to location: CGPoint
    ) -> ParametricSampler.Sample? {
        var closest: (distance: Double, start: Double, end: Double)?
        for line in ParametricCache.shared.lines(for: curve, viewport: viewport, size: size) {
            for (start, end) in zip(line, line.dropFirst()) {
                let distance = location.distance(toLineFrom: start.point, to: end.point)
                if distance < closest?.distance ?? .infinity {
                    closest = (distance, start.input, end.input)
                }
            }
        }
        guard let closest else { return nil }

        // The lines are straight, so the closest place may really be just past the end of one.
        let sampler = ParametricSampler(viewport: viewport, size: size)
        func distance(at input: Double) -> Double {
            let distance = sampler.sample(curve, at: input).point.distance(to: location)
            return distance.isFinite ? distance : .infinity
        }
        let length = closest.end - closest.start
        let lowest = lowestInput(
            of: distance, from: max(closest.start - length, curve.inputs.lowerBound),
            to: min(closest.end + length, curve.inputs.upperBound), steps: 60
        )
        let inputs = [lowest, closest.start, closest.end]
        return inputs.min { distance(at: $0) < distance(at: $1) }.map { sampler.sample(curve, at: $0) }
    }

    /// The point at a round input near this one.
    private func tracedPoint(
        on curve: some ParametricCurve, near start: Double, of function: PlottedFunction
    ) -> TracedPoint {
        let rounded = Self.rounded(start, scale: viewport.scale) {
            curve.point(at: $0).distance(to: curve.point(at: $1))
        }
        // Not past the end of the curve.
        let input = curve.inputs.contains(rounded) && curve.point(at: rounded).isFinite ? rounded : start
        let point = curve.point(at: input)
        return TracedPoint(
            function: function, input: input, inputName: curve.inputName,
            radius: (curve as? PolarFunction)?.radius(at: input), point: SearchPoint(point)
        )
    }

    private func closestPoint(on relation: MathRelation, to location: CGPoint) -> CGPoint? {
        let contour = ContourCache.shared.contour(of: relation, viewport: viewport, size: size)
        let points = contour.segments.lazy.map { location.closestPoint(onLineFrom: $0.start, to: $0.end) }
        func isCloser(_ one: CGPoint, _ other: CGPoint) -> Bool {
            one.distance(to: location) < other.distance(to: location)
        }
        let closest = points.min(by: isCloser)
            .map { closestPoint(on: relation, to: location, near: $0) }
        return ([closest] + contour.dots).compactMap { $0 }.min(by: isCloser)
    }

    /// Makes up for the contour being made of straight pieces, which would make the point stick to
    /// their ends.
    private func closestPoint(
        on relation: MathRelation, to location: CGPoint, near start: CGPoint
    ) -> CGPoint {
        func difference(_ point: CGPoint) -> Double {
            relation.difference(at: viewport.mathPoint(at: point, in: size))
        }
        let slope = slope(of: difference, at: start, step: 0.01)
        let steepness = hypot(slope.dx, slope.dy)
        guard steepness.isFinite, steepness > 0 else { return start }
        let normal = CGVector(dx: slope.dx / steepness, dy: slope.dy / steepness)

        /// The point on the curve beside a place further along its direction at the start.
        func point(_ along: Double) -> CGPoint {
            var point = CGPoint(x: start.x - along * normal.dy, y: start.y + along * normal.dx)
            for _ in 0..<3 {
                let step = difference(point) / steepness
                point = CGPoint(x: point.x - step * normal.dx, y: point.y - step * normal.dy)
            }
            return point
        }
        // Pieces are up to six points long.
        let result = point(lowestInput(of: { point($0).distance(to: location) }, from: -6, to: 6, steps: 30))
        let error = abs(difference(result)) / steepness
        // Corners and ends of curves have no direction to follow.
        let isClose = result.distance(to: location) <= start.distance(to: location) + 0.05
        return error < 0.05 && isClose ? result : start
    }

    /// The point on the curve level with the pointer, or closest to it on a parametric curve and the
    /// curves of an equation in x and y. Nothing if the function is gone.
    func point(for trace: CurveTrace, in functions: [PlottedFunction]) -> TracedPoint? {
        guard let function = functions.first(where: { $0.id == trace.functionID }), function.isVisible
        else { return nil }
        switch trace.curve {
        case .expression(let expression):
            let axis = expression.inputAxis
            let position = (trace.pointer.position(along: axis) + trace.offset)
                .clamped(to: 0...size.length(along: axis))
            let place = viewport.mathPoint(at: CGPoint(x: position, y: position), in: size)
            let input = rounded(place.position(along: axis))
            let outcome = CurveAnalyzer(viewport: viewport, size: size).value(of: expression, at: input)
            return TracedPoint(function: function, axis: axis, input: input, point: outcome.points.first)
        case .relation(let relation):
            guard let closest = closestPoint(on: relation, to: trace.pointer) else { return nil }
            let point = exactPoint(on: relation, near: closest)
            return TracedPoint(function: function, input: point.x, point: point)
        case .parametric(let curve):
            guard let closest = closestSample(on: curve, to: trace.pointer) else { return nil }
            return tracedPoint(on: curve, near: closest.input, of: function)
        case .point(let point):
            return TracedPoint(function: function, input: point.x, point: SearchPoint(point))
        }
    }

    /// Rounds the coordinate that changes the most along the curve, and calculates the other one.
    private func exactPoint(on relation: MathRelation, near location: CGPoint) -> SearchPoint {
        let place = viewport.mathPoint(at: location, in: size)
        let unit = 1 / viewport.scale
        let slope = slope(of: relation.difference, at: place, step: unit)
        let axis = abs(slope.dx) <= abs(slope.dy) ? MathExpression.Axis.horizontal : .vertical
        let input = rounded(place.position(along: axis))
        let start = place.position(along: axis.other)
        func point(_ value: Double) -> CGPoint { CGPoint(input: input, value: value, along: axis) }
        // Rounding moves the point by a few screen points at most.
        let zero = closestZero(of: { relation.difference(at: point($0)) }, to: start, step: 0.25 * unit)
        return SearchPoint(zero.map(point) ?? place)
    }

    private func rounded(_ input: Double) -> Double { Self.rounded(input, unit: 1 / viewport.scale) }

    /// To the decimals that make a difference on screen, so it stops at 2 instead of 2.016667.
    ///
    /// - Parameter unit: The change of the input that moves the point by one screen point.
    static func rounded(_ input: Double, unit: Double) -> Double {
        input.rounded(toPowerOfTen: floor(log10(unit) + 1e-9))
    }

    /// Where a point moves along with its input, at a speed that differs. Unchanged if it doesn't move.
    ///
    /// - Parameters:
    ///   - scale: Screen points per math unit.
    ///   - distance: Between the points at two inputs.
    static func rounded(_ input: Double, scale: Double, distance: (Double, Double) -> Double) -> Double {
        let step = 1e-6 * max(1, abs(input))
        let speed = distance(input - step, input + step) / (2 * step)
        return speed.isFinite && speed > 0 ? rounded(input, unit: 1 / (speed * scale)) : input
    }
}
