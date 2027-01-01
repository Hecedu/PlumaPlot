//
//  GraphRange.swift
//  PlumaPlot
//

import CoreGraphics

/// A part of an axis to shade. An end is missing while it is still being typed.
struct GraphRange: Equatable {
    let axis: MathExpression.Axis
    let start: Double?
    let end: Double?

    /// The shaded area, if both ends are there and in order. It ends just outside the view when the
    /// range is longer.
    func frame(in viewport: GraphViewport, size: CGSize) -> CGRect? {
        guard let start, let end, start < end else { return nil }
        let first = position(of: start, in: viewport, size: size)
        let last = position(of: end, in: viewport, size: size)
        return switch axis {
        case .horizontal: CGRect(x: first, y: 0, width: last - first, height: size.height)
        // Up is towards smaller positions on screen.
        case .vertical: CGRect(x: 0, y: last, width: size.width, height: first - last)
        }
    }

    /// The lines across the view where the range starts and ends.
    func edges(in viewport: GraphViewport, size: CGSize) -> [[CGPoint]] {
        [start, end].compactMap(\.self).map {
            axis.line(at: position(of: $0, in: viewport, size: size), across: size)
        }
    }

    private func position(of value: Double, in viewport: GraphViewport, size: CGSize) -> Double {
        viewport.screenPoint(x: value, y: value, in: size).position(along: axis)
            .clamped(to: -10...size.length(along: axis) + 10)
    }
}

extension MathExpression.Axis {
    /// From one edge of a view to the other, through a position on this axis on screen.
    func line(at position: Double, across size: CGSize) -> [CGPoint] {
        [0, size.length(along: other)].map { CGPoint(input: position, value: $0, along: self) }
    }
}

extension EquationSolver {
    /// What solves the equation on screen: lines for single solutions, and areas for ranges of them.
    func shapes(of equation: MathEquation) -> (lines: [[CGPoint]], areas: [CGRect]) {
        let solutions = solutions(of: equation), axis = equation.variableAxis
        return (
            solutions.values.flatMap {
                GraphRange(axis: axis, start: $0, end: nil).edges(in: viewport, size: size)
            },
            solutions.ranges.compactMap {
                GraphRange(axis: axis, start: $0.lowerBound, end: $0.upperBound)
                    .frame(in: viewport, size: size)
            }
        )
    }
}
