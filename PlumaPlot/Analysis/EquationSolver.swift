//
//  EquationSolver.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation

/// Finds the numbers in view that make an equation true.
nonisolated struct EquationSolver {
    let viewport: GraphViewport
    let size: CGSize

    struct Solutions {
        /// Single numbers, in ascending order.
        var values: [Double] = []
        /// Where every number is a solution, as in `abs(x) = x`.
        var ranges: [ClosedRange<Double>] = []

        var isEmpty: Bool { values.isEmpty && ranges.isEmpty }
    }

    private static let samplesPerPoint = 2.0

    func solutions(of equation: MathEquation) -> Solutions {
        solutions(Condition(
            axis: equation.variableAxis, difference: equation.difference,
            magnitude: equation.magnitude
        ))
    }

    /// Where an equation in x and y is true along a curve.
    func solutions(of relation: MathRelation, on expression: MathExpression) -> Solutions {
        func point(_ input: Double) -> CGPoint {
            let value = expression.value(at: input)
            return expression.inputAxis == .horizontal
                ? CGPoint(x: input, y: value) : CGPoint(x: value, y: input)
        }
        return solutions(Condition(
            axis: expression.inputAxis, difference: { relation.difference(at: point($0)) },
            magnitude: { relation.magnitude(at: point($0)) }
        ))
    }

    /// Something that is true where the difference is zero.
    private struct Condition {
        let axis: MathExpression.Axis
        let difference: (Double) -> Double
        let magnitude: (Double) -> Double
    }

    private func solutions(_ condition: Condition) -> Solutions {
        let range = visibleRange(along: condition.axis)
        let length = condition.axis == .horizontal ? size.width : size.height
        guard length > 0 else { return Solutions() }
        let scanner = FunctionScanner(
            range: range,
            sampleCount: max(1, Int((length * Self.samplesPerPoint).rounded(.up))),
            span: CurveAnalyzer.typicalSpan(of: condition.difference, in: range),
            magnitude: condition.magnitude, function: condition.difference
        )
        let ranges = scanner.runs.flatMap { run in
            run.samples
                .split { abs($0.value) > Self.noise(of: condition, at: $0.input) }
                .filter { $0.count >= 3 }
                .map { $0.first!.input...$0.last!.input }
        }
        // The samples stop short of where a range really ends.
        let margin = 1.5 * scanner.step
        let values = scanner.zeros()
            .filter { !$0.isHole && isSolution($0.input, of: condition) }
            .map { $0.input + 0 }
            .filter { value in
                value >= range.lowerBound && value <= range.upperBound && !ranges.contains {
                    value >= $0.lowerBound - margin && value <= $0.upperBound + margin
                }
            }
        return Solutions(values: values, ranges: ranges)
    }

    /// The lines that single solutions make on the graph, such as `x = 3`.
    func lines(for equation: MathEquation) -> [MathExpression] {
        solutions(of: equation).values.map { MathExpression(lineAt: $0, on: equation.variableAxis) }
    }

    /// Whether the sides meet in this point, rather than just get close when seen from afar.
    private func isSolution(_ value: Double, of condition: Condition) -> Bool {
        let error = abs(condition.difference(value))
        if error <= Self.noise(of: condition, at: value) { return true }
        // An odd distance, so it isn't a whole number of waves.
        let distance = 0.00731 * max(1, abs(value))
        let nearby = [value - distance, value + distance]
            .map { abs(condition.difference($0)) }
            .filter(\.isFinite)
        guard let largest = nearby.max() else { return false }
        return error <= 1e-6 * largest
    }

    /// Differences up to this size are rounding errors.
    private static func noise(of condition: Condition, at value: Double) -> Double {
        let magnitude = condition.magnitude(value)
        return magnitude.isFinite ? 1e-14 * magnitude : 0
    }

    private func visibleRange(along axis: MathExpression.Axis) -> ClosedRange<Double> {
        let start = viewport.mathPoint(at: CGPoint(x: 0, y: size.height), in: size)
        let end = viewport.mathPoint(at: CGPoint(x: size.width, y: 0), in: size)
        return axis == .horizontal ? start.x...end.x : start.y...end.y
    }
}
