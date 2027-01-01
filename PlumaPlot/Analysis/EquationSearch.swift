//
//  EquationSearch.swift
//  PlumaPlot
//

import CoreGraphics

/// Searches the part of an equation's graph that is in view. In one variable, that is a line for
/// each solution.
struct EquationSearch {
    let viewport: GraphViewport
    let size: CGSize

    /// Not every intersection can be read off the solutions, and searching takes time.
    private static let maximumLineCount = 50
    private static let tooManyLines = "Some intersections may be missing. Try zooming in."

    private var solver: EquationSolver { EquationSolver(viewport: viewport, size: size) }
    private var analyzer: CurveAnalyzer { CurveAnalyzer(viewport: viewport, size: size) }

    /// The point on each line at a place along it.
    func points(on equation: MathEquation, at place: Double) -> SearchOutcome {
        guard place.isFinite else { return .undefined }
        let solutions = solver.solutions(of: equation)
        let points = solutions.values.map {
            SearchPoint(CGPoint(input: $0, value: place, along: equation.variableAxis))
        }
        return SearchOutcome(points, of: solutions, ifNone: "No solution in view")
    }

    /// All points with the same x.
    func points(on relation: MathRelation, atX x: Double) -> SearchOutcome {
        guard x.isFinite else { return .undefined }
        let solutions = solver.solutions(
            of: relation, on: MathExpression(lineAt: x, on: .horizontal)
        )
        return SearchOutcome(
            solutions.values.map { SearchPoint(CGPoint(x: x, y: $0)) }, of: solutions,
            ifNone: "No point in view at x = \(analyzer.formatted(x))"
        )
    }

    func yIntercepts(of equation: MathEquation) -> SearchOutcome {
        if equation.variableAxis == .vertical { return points(on: equation, at: 0) }
        return SearchOutcome(
            message: solver.solutions(of: equation).values.contains(0)
                ? "One of the lines runs along the Y axis" : "No Y intercept in view"
        )
    }

    /// The point at an angle, or at another input.
    func point(on curve: some ParametricCurve, at input: Double) -> SearchOutcome {
        let point = curve.point(at: input)
        guard input.isFinite, point.isFinite else { return .undefined }
        // Zero for the cosine of pi/2, which is only almost zero.
        let precision = 1e-12 * hypot(point.x, point.y)
        let radius = (curve as? PolarFunction)?.radius(at: input)
        return SearchOutcome(points: [SearchPoint(
            x: point.x.zeroed(below: precision), y: point.y.zeroed(below: precision),
            note: radius.map { "r = \(analyzer.formatted($0))" }
        )])
    }

    func intersections(of first: MathStatement, and second: MathStatement) -> SearchOutcome {
        switch (first, second) {
        case (.function(let first), .function(let second)):
            analyzer.intersections(of: first, and: second)
        case (.equation(let equation), .function(let expression)),
             (.function(let expression), .equation(let equation)):
            intersections(of: equation, and: expression)
        case (.equation(let first), .equation(let second)):
            intersections(of: first, and: second)
        case (.relation(let relation), .function(let expression)),
             (.function(let expression), .relation(let relation)):
            intersections(of: relation, and: [expression])
        case (.relation(let relation), .equation(let equation)),
             (.equation(let equation), .relation(let relation)):
            intersections(of: relation, and: solver.lines(for: equation))
        case (.relation(let first), .relation(let second)):
            intersections(of: first, and: second)
        case (.polar, _), (_, .polar), (.parametric, _), (_, .parametric):
            .onlyValue
        case (.points, _), (_, .points), (.slider, _), (_, .slider),
             (.inequality, _), (_, .inequality), (.space, _), (_, .space):
            SearchOutcome(message: CurveAnalyzer.noIntersection)
        }
    }

    private func intersections(
        of relation: MathRelation, and curves: [MathExpression]
    ) -> SearchOutcome {
        var points: [SearchPoint] = []
        var isOverlapping = false
        for curve in curves.prefix(Self.maximumLineCount) {
            let solutions = solver.solutions(of: relation, on: curve)
            isOverlapping = isOverlapping || !solutions.ranges.isEmpty
            points += solutions.values
                .flatMap { analyzer.value(of: curve, at: $0).points }
                .filter(analyzer.isInView)
        }
        let message: String? = if curves.count > Self.maximumLineCount {
            Self.tooManyLines
        } else if isOverlapping {
            CurveAnalyzer.partialOverlap
        } else {
            points.isEmpty ? CurveAnalyzer.noIntersection : nil
        }
        return SearchOutcome(points: points, message: message)
    }

    /// Follows the first one's curves to where the second is true as well, or almost.
    private func intersections(of first: MathRelation, and second: MathRelation) -> SearchOutcome {
        guard first != second else {
            return SearchOutcome(message: CurveAnalyzer.sameCurves)
        }
        let contour = ContourCache.shared.contour(of: first, viewport: viewport, size: size)
        let pieces = contour.segments.map { segment in
            [segment.start, segment.end].map { viewport.mathPoint(at: $0, in: size) }
        } + contour.dots.map { [viewport.mathPoint(at: $0, in: size)] }
        let unit = 1 / viewport.scale
        /// The distance to the second one's curves, roughly.
        func distance(_ point: CGPoint) -> Double {
            let slope = slope(of: second.difference, at: point, step: 1e-3 * unit)
            return abs(second.difference(at: point)) / max(hypot(slope.dx, slope.dy), .leastNormalMagnitude)
        }
        var points: [SearchPoint] = []
        var overlapCount = 0
        for piece in pieces {
            let distances = piece.map(distance)
            // Pieces are up to six points long, so nothing further away can meet them.
            guard distances.contains(where: { $0 < 8 * unit }) else { continue }
            let differences = piece.map(second.difference)
            let isCrossed = (differences.min() ?? 0) < 0 && (differences.max() ?? 0) >= 0
            if distances.allSatisfy({ $0 < 0.01 * unit }) { overlapCount += 1 }
            guard isCrossed || distances.contains(where: { $0 < unit }) else { continue }
            let middle = CGPoint(
                x: piece.map(\.x).reduce(0, +) / Double(piece.count),
                y: piece.map(\.y).reduce(0, +) / Double(piece.count)
            )
            guard let point = meetingPoint(of: first, and: second, near: middle),
                  analyzer.isInView(point),
                  !points.contains(where: { $0.distance(to: point) < 0.05 * unit })
            else { continue }
            points.append(point)
            // Curves that run together would meet everywhere.
            if overlapCount > 20 { break }
        }
        if overlapCount > 20 {
            return SearchOutcome(message: CurveAnalyzer.partialOverlap)
        }
        points.sort { ($0.x, $0.y) < ($1.x, $1.y) }
        return .intersections(at: points)
    }

    /// Newton's method in two dimensions. Also finds where curves only touch, if less quickly.
    private func meetingPoint(
        of first: MathRelation, and second: MathRelation, near start: CGPoint
    ) -> SearchPoint? {
        let unit = 1 / viewport.scale
        var point = start
        for _ in 0..<60 {
            let (f, g) = (first.difference(at: point), second.difference(at: point))
            let step = 1e-4 * unit
            let a = slope(of: first.difference, at: point, step: step)
            let b = slope(of: second.difference, at: point, step: step)
            let determinant = a.dx * b.dy - a.dy * b.dx
            guard f.isFinite, g.isFinite, determinant.isFinite, determinant != 0 else { break }
            let dx = (f * b.dy - g * a.dy) / determinant
            let dy = (g * a.dx - f * b.dx) / determinant
            // Overshoots where the curves are almost parallel.
            let length = hypot(dx, dy)
            let part = min(1, 4 * unit / max(length, .leastNormalMagnitude))
            point = CGPoint(x: point.x - part * dx, y: point.y - part * dy)
            if length < 1e-13 * max(unit, abs(point.x), abs(point.y)) { break }
        }
        guard point.distance(to: start) < 12 * unit else { return nil }
        for relation in [first, second] {
            let slope = slope(of: relation.difference, at: point, step: 1e-3 * unit)
            let error = abs(relation.difference(at: point))
            guard error <= 1e-6 * unit * hypot(slope.dx, slope.dy) else { return nil }
        }
        return SearchPoint(x: point.x.zeroed(below: 1e-9 * unit), y: point.y.zeroed(below: 1e-9 * unit))
    }

    private func intersections(
        of equation: MathEquation, and expression: MathExpression
    ) -> SearchOutcome {
        let solutions = solver.solutions(of: equation)
        var points: [SearchPoint] = []
        var message: String?
        if expression.inputAxis == equation.variableAxis {
            points = solutions.values
                .flatMap { analyzer.value(of: expression, at: $0).points }
                .filter(analyzer.isInView)
        } else {
            for value in solutions.values.prefix(Self.maximumLineCount) {
                let line = MathExpression(lineAt: value, on: equation.variableAxis)
                let outcome = analyzer.intersections(of: line, and: expression)
                points += outcome.points
                if let text = outcome.message, text != CurveAnalyzer.noIntersection { message = text }
            }
            if solutions.values.count > Self.maximumLineCount {
                message = Self.tooManyLines
            }
        }
        if points.isEmpty, message == nil {
            message = solutions.ranges.isEmpty ? CurveAnalyzer.noIntersection : CurveAnalyzer.wholeRange
        }
        return SearchOutcome(points: points, message: message)
    }

    private func intersections(of first: MathEquation, and second: MathEquation) -> SearchOutcome {
        let values = solver.solutions(of: first).values
        let others = solver.solutions(of: second).values
        guard first.variableAxis != second.variableAxis else {
            // Their lines are parallel.
            let tolerance = 1e-9 / viewport.scale
            let isShared = values.contains { value in others.contains { abs($0 - value) <= tolerance } }
            return SearchOutcome(
                message: isShared ? "These equations share a line" : CurveAnalyzer.noIntersection
            )
        }
        let points = values.flatMap { value in
            others.map { SearchPoint(CGPoint(input: value, value: $0, along: first.variableAxis)) }
        }
        return .intersections(at: points)
    }
}

extension SearchOutcome {
    static let onlyValue = SearchOutcome(
        message: "Polar and parametric curves can only be searched with Value"
    )
}
