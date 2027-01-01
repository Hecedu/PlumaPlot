//
//  EquationSolver.swift
//  PlumaPlot
//

import CoreGraphics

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

    func solutions(of equation: MathEquation) -> Solutions {
        solutions(
            along: equation.variableAxis, difference: equation.difference, magnitude: equation.magnitude
        )
    }

    /// Where an equation in x and y is true along a curve.
    func solutions(of relation: MathRelation, on expression: MathExpression) -> Solutions {
        let axis = expression.inputAxis
        func point(_ input: Double) -> CGPoint {
            CGPoint(input: input, value: expression.value(at: input), along: axis)
        }
        return solutions(
            along: axis, difference: { relation.difference(at: point($0)) },
            magnitude: { relation.magnitude(at: point($0)) }
        )
    }

    private func solutions(
        along axis: MathExpression.Axis, difference: @escaping (Double) -> Double,
        magnitude: @escaping (Double) -> Double
    ) -> Solutions {
        guard size.length(along: axis) > 0 else { return Solutions() }
        return Self.zeros(
            of: difference, magnitude: magnitude, in: viewport.visibleRange(along: axis, in: size),
            sampleCount: CurveAnalyzer(viewport: viewport, size: size).sampleCount(along: axis)
        )
    }

    /// Where a difference is zero, also for the 3D graph.
    ///
    /// - Parameter magnitude: The size of the numbers that are compared, which limits the precision.
    static func zeros(
        of difference: @escaping (Double) -> Double, magnitude: @escaping (Double) -> Double,
        in range: ClosedRange<Double>, sampleCount: Int
    ) -> Solutions {
        /// Differences up to this size are rounding errors.
        func noise(at input: Double) -> Double {
            let magnitude = magnitude(input)
            return magnitude.isFinite ? 1e-14 * magnitude : 0
        }
        /// Whether the sides meet in this point, rather than just get close when seen from afar.
        func isSolution(_ input: Double) -> Bool {
            let error = abs(difference(input))
            if error <= noise(at: input) { return true }
            // An odd distance, so it isn't a whole number of waves.
            let distance = 0.00731 * max(1, abs(input))
            let nearby = [input - distance, input + distance].map { abs(difference($0)) }.filter(\.isFinite)
            guard let largest = nearby.max() else { return false }
            return error <= 1e-6 * largest
        }
        let scanner = FunctionScanner(
            range: range, sampleCount: sampleCount,
            span: CurveAnalyzer.typicalSpan(of: difference, in: range),
            magnitude: magnitude, function: difference
        )
        let ranges = scanner.runs.flatMap { run in
            run.samples
                .split { abs($0.value) > noise(at: $0.input) }
                .filter { $0.count >= 3 }
                .map { $0.first!.input...$0.last!.input }
        }
        // The samples stop short of where a range really ends.
        let margin = 1.5 * scanner.step
        let values = scanner.zeros()
            .filter { !$0.isHole && isSolution($0.input) }
            .map { $0.input + 0 }
            .filter { value in
                range.contains(value) && !ranges.contains { $0.expanded(by: margin).contains(value) }
            }
        return Solutions(values: values, ranges: ranges)
    }

    /// The lines that single solutions make on the graph, such as `x = 3`.
    func lines(for equation: MathEquation) -> [MathExpression] {
        solutions(of: equation).values.map { MathExpression(lineAt: $0, on: equation.variableAxis) }
    }
}
