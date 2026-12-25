//
//  CurveTracer.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation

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
        let axis: MathExpression.Axis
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

        for function in functions where function.isVisible {
            if case .relation(let relation) = function.statement {
                guard let point = closestPoint(on: relation, to: location) else { continue }
                let distance = hypot(point.x - location.x, point.y - location.y)
                guard distance <= closest?.distance ?? reach else { continue }
                closest = (distance, CurveTrace(
                    functionID: function.id, curve: .relation(relation), offset: 0,
                    pointer: location
                ))
            }
            if let curve = function.statement?.curve,
               let sample = closestSample(on: curve, to: location) {
                let distance = hypot(sample.point.x - location.x, sample.point.y - location.y)
                guard distance <= closest?.distance ?? reach else { continue }
                closest = (distance, CurveTrace(
                    functionID: function.id, curve: .parametric(curve), offset: 0, pointer: location
                ))
            }
            for expression in curves(of: function) {
                let position = location.position(along: expression.inputAxis)
                // The rest of the curve is out of reach.
                let nearby = position - reach...position + reach
                for segment in sampler.segments(for: expression, between: nearby) {
                    for (start, end) in zip(segment, segment.dropFirst()) {
                        let point = location.closestPoint(from: start, to: end)
                        let distance = hypot(point.x - location.x, point.y - location.y)
                        guard distance <= closest?.distance ?? reach else { continue }
                        let offset = point.position(along: expression.inputAxis) - position
                        closest = (distance, CurveTrace(
                            functionID: function.id, curve: .expression(expression),
                            offset: offset, pointer: location
                        ))
                    }
                }
            }
            // After the best-fit line, to win from it when the pointer is on the dot.
            for point in function.points {
                let place = viewport.screenPoint(x: point.x, y: point.y, in: size)
                let radius = function.thickness + 3
                let distance = max(0, hypot(place.x - location.x, place.y - location.y) - radius)
                guard distance <= closest?.distance ?? (reach - 5) else { continue }
                closest = (distance, CurveTrace(
                    functionID: function.id, curve: .point(point), offset: 0, pointer: location
                ))
            }
        }
        return closest?.trace
    }

    private func curves(of function: PlottedFunction) -> [MathExpression] {
        switch function.statement {
        case .function(let expression): [expression]
        case .equation(let equation):
            EquationSolver(viewport: viewport, size: size).lines(for: equation)
        case .polar, .parametric, .points, .slider, .relation, .inequality, nil: []
        }
    }

    /// The place on a parametric curve closest to a location, of the part in view.
    private func closestSample(
        on curve: some ParametricCurve, to location: CGPoint
    ) -> ParametricSampler.Sample? {
        func distance(_ point: CGPoint) -> Double {
            hypot(point.x - location.x, point.y - location.y)
        }
        var closest: (distance: Double, start: Double, end: Double)?
        for line in ParametricCache.shared.lines(for: curve, viewport: viewport, size: size) {
            for (start, end) in zip(line, line.dropFirst()) {
                let distance = distance(location.closestPoint(from: start.point, to: end.point))
                if distance < closest?.distance ?? .infinity {
                    closest = (distance, start.input, end.input)
                }
            }
        }
        guard let closest else { return nil }

        // The lines are straight, so the closest place may really be just past the end of one.
        let sampler = ParametricSampler(viewport: viewport, size: size)
        func offset(at input: Double) -> Double {
            let distance = distance(sampler.sample(curve, at: input).point)
            return distance.isFinite ? distance : .infinity
        }
        let length = closest.end - closest.start
        var low = max(closest.start - length, curve.inputs.lowerBound)
        var high = min(closest.end + length, curve.inputs.upperBound)
        for _ in 0..<60 {
            let (first, second) = (low + (high - low) / 3, high - (high - low) / 3)
            if offset(at: first) <= offset(at: second) { high = second } else { low = first }
        }
        let inputs = [(low + high) / 2, closest.start, closest.end]
        return inputs.min { offset(at: $0) < offset(at: $1) }.map { sampler.sample(curve, at: $0) }
    }

    /// The point at a round input near this one.
    private func tracedPoint(
        on curve: some ParametricCurve, near start: Double, of function: PlottedFunction
    ) -> TracedPoint {
        let step = 1e-6 * max(1, abs(start))
        let (before, after) = (curve.point(at: start - step), curve.point(at: start + step))
        let speed = hypot(after.x - before.x, after.y - before.y) / (2 * step)
        var input = start
        if speed.isFinite, speed > 0 {
            let rounded = rounded(start, unit: 1 / (speed * viewport.scale))
            let point = curve.point(at: rounded)
            // Not past the end of the curve.
            if curve.inputs.contains(rounded), point.x.isFinite, point.y.isFinite {
                input = rounded
            }
        }
        let point = curve.point(at: input)
        return TracedPoint(
            function: function, axis: .horizontal, input: input, inputName: curve.inputName,
            radius: (curve as? PolarFunction)?.radius(at: input),
            point: SearchPoint(x: point.x + 0, y: point.y + 0)
        )
    }

    private func closestPoint(on relation: MathRelation, to location: CGPoint) -> CGPoint? {
        let contour = ContourCache.shared.contour(of: relation, viewport: viewport, size: size)
        let points = contour.segments.lazy.map { location.closestPoint(from: $0.start, to: $0.end) }
        func distance(_ point: CGPoint) -> Double {
            hypot(point.x - location.x, point.y - location.y)
        }
        let closest = points.min { distance($0) < distance($1) }
            .map { closestPoint(on: relation, to: location, near: $0) }
        return ([closest] + contour.dots).compactMap { $0 }.min { distance($0) < distance($1) }
    }

    /// Makes up for the contour being made of straight pieces, which would make the point stick to
    /// their ends.
    private func closestPoint(
        on relation: MathRelation, to location: CGPoint, near start: CGPoint
    ) -> CGPoint {
        func difference(_ point: CGPoint) -> Double {
            relation.difference(at: viewport.mathPoint(at: point, in: size))
        }
        func slope(at point: CGPoint) -> CGVector {
            let step = 0.01
            return CGVector(
                dx: (difference(CGPoint(x: point.x + step, y: point.y))
                    - difference(CGPoint(x: point.x - step, y: point.y))) / (2 * step),
                dy: (difference(CGPoint(x: point.x, y: point.y + step))
                    - difference(CGPoint(x: point.x, y: point.y - step))) / (2 * step)
            )
        }
        let slope = slope(at: start)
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
        func distance(_ point: CGPoint) -> Double {
            hypot(point.x - location.x, point.y - location.y)
        }
        // Pieces are up to six points long.
        var (low, high) = (-6.0, 6.0)
        for _ in 0..<30 {
            let (first, second) = (low + (high - low) / 3, high - (high - low) / 3)
            if distance(point(first)) <= distance(point(second)) { high = second } else { low = first }
        }
        let result = point((low + high) / 2)
        let error = abs(difference(result)) / steepness
        // Corners and ends of curves have no direction to follow.
        return error < 0.05 && distance(result) <= distance(start) + 0.05 ? result : start
    }

    /// The point on the curve level with the pointer, or closest to it on a parametric curve and the
    /// curves of an equation in x and y. Nothing if the function is gone.
    func point(for trace: CurveTrace, in functions: [PlottedFunction]) -> TracedPoint? {
        guard let function = functions.first(where: { $0.id == trace.functionID }),
              function.isVisible
        else { return nil }
        let expression: MathExpression
        switch trace.curve {
        case .expression(let held):
            expression = held
        case .relation(let relation):
            guard let closest = closestPoint(on: relation, to: trace.pointer) else { return nil }
            let point = exactPoint(on: relation, near: closest)
            return TracedPoint(function: function, axis: .horizontal, input: point.x, point: point)
        case .parametric(let curve):
            guard let closest = closestSample(on: curve, to: trace.pointer) else { return nil }
            return tracedPoint(on: curve, near: closest.input, of: function)
        case .point(let point):
            return TracedPoint(
                function: function, axis: .horizontal, input: point.x,
                point: SearchPoint(x: point.x + 0, y: point.y + 0)
            )
        }
        let axis = expression.inputAxis
        let length = axis == .horizontal ? size.width : size.height
        let position = (trace.pointer.position(along: axis) + trace.offset).clamped(to: 0...length)
        let place = viewport.mathPoint(at: CGPoint(x: position, y: position), in: size)
        let input = rounded(axis == .horizontal ? place.x : place.y)
        let outcome = CurveAnalyzer(viewport: viewport, size: size).value(of: expression, at: input)
        return TracedPoint(
            function: function, axis: axis, input: input, point: outcome.points.first
        )
    }

    /// Rounds the coordinate that changes the most along the curve, and calculates the other one.
    private func exactPoint(on relation: MathRelation, near location: CGPoint) -> SearchPoint {
        let place = viewport.mathPoint(at: location, in: size)
        let unit = 1 / viewport.scale
        func change(_ dx: Double, _ dy: Double) -> Double {
            abs(relation.difference(at: CGPoint(x: place.x + dx, y: place.y + dy))
                - relation.difference(at: CGPoint(x: place.x - dx, y: place.y - dy)))
        }
        let isLevel = change(unit, 0) <= change(0, unit)
        let input = rounded(isLevel ? place.x : place.y)
        let start = isLevel ? place.y : place.x
        func point(_ value: Double) -> CGPoint {
            isLevel ? CGPoint(x: input, y: value) : CGPoint(x: value, y: input)
        }
        func isNegative(_ value: Double) -> Bool { relation.difference(at: point(value)) < 0 }

        // Rounding moves the point by a few screen points at most.
        let step = 0.25 * unit
        for index in 0..<40 {
            for side in [1.0, -1] {
                var near = start + side * Double(index) * step
                var far = near + side * step
                guard isNegative(near) != isNegative(far) else { continue }
                for _ in 0..<60 {
                    let middle = (near + far) / 2
                    if isNegative(middle) == isNegative(near) { near = middle } else { far = middle }
                }
                let errors = [near, far].map { abs(relation.difference(at: point($0))) }
                let result = point(errors[0] < errors[1] ? near : far)
                return SearchPoint(x: result.x + 0, y: result.y + 0)
            }
        }
        return SearchPoint(x: place.x + 0, y: place.y + 0)
    }

    /// To the decimals that make a difference on screen, so it stops at 2 instead of 2.016667.
    ///
    /// - Parameter unit: The change of the input that moves the point by one screen point.
    private func rounded(_ input: Double, unit: Double? = nil) -> Double {
        let exponent = floor(log10(unit ?? 1 / viewport.scale) + 1e-9)
        // Dividing by a whole number gives 0.1 where multiplying by 0.1 may not.
        let factor = pow(10, abs(exponent))
        return exponent < 0
            ? (input * factor).rounded() / factor
            : (input / factor).rounded() * factor
    }
}

private extension CGPoint {
    func position(along axis: MathExpression.Axis) -> Double {
        axis == .horizontal ? x : y
    }
}
