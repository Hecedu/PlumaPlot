//
//  CurveSampler.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation

/// Turns a function into the screen-space polylines that draw it.
nonisolated struct CurveSampler {
    let viewport: GraphViewport
    let size: CGSize

    private static let samplesPerPoint = 2.0
    private static let maximumBisections = 30

    private struct Sample {
        /// Screen position along the axis of the function's input.
        var position: Double
        /// Screen position along the other axis; not finite where the function is undefined.
        var height: Double

        var isDefined: Bool { height.isFinite }
    }

    /// One polyline per continuous stretch, so poles and jumps aren't joined by a line.
    ///
    /// Covers the whole view, or just the part between two screen positions along the input's axis.
    func segments(
        for expression: MathExpression, between positions: ClosedRange<Double>? = nil
    ) -> [[CGPoint]] {
        var segments: [[CGPoint]] = []
        var current: [CGPoint] = []

        func append(_ sample: Sample) {
            // Core Graphics misbehaves with astronomically distant points.
            let height = sample.height.clamped(to: -1e5...1e5)
            current.append(
                expression.inputAxis == .horizontal
                    ? CGPoint(x: sample.position, y: height)
                    : CGPoint(x: height, y: sample.position)
            )
        }
        func finishSegment() {
            if current.count > 1 { segments.append(current) }
            current = []
        }

        let length = expression.inputAxis == .horizontal ? size.width : size.height
        let positions = positions ?? 0...length
        let first = Int((positions.lowerBound * Self.samplesPerPoint).rounded(.down))
        let last = Int((positions.upperBound * Self.samplesPerPoint).rounded(.up))
        var previous: Sample?
        for index in first...last {
            let sample = sample(expression, at: Double(index) / Self.samplesPerPoint)
            defer { previous = sample }

            guard let previous else {
                if sample.isDefined { append(sample) }
                continue
            }
            switch (previous.isDefined, sample.isDefined) {
            case (true, true):
                if let (left, right) = findBreak(in: expression, from: previous, to: sample) {
                    append(left)
                    finishSegment()
                    append(right)
                }
                append(sample)
            case (true, false):
                append(findDomainEdge(of: expression, defined: previous, undefined: sample))
                finishSegment()
            case (false, true):
                append(findDomainEdge(of: expression, defined: sample, undefined: previous))
                append(sample)
            case (false, false):
                break
            }
        }
        finishSegment()
        return segments
    }

    private func sample(_ expression: MathExpression, at position: Double) -> Sample {
        let input = viewport.mathPoint(at: CGPoint(x: position, y: position), in: size)
        let height = switch expression.inputAxis {
        case .horizontal: viewport.screenPoint(x: 0, y: expression.value(at: input.x), in: size).y
        case .vertical: viewport.screenPoint(x: expression.value(at: input.y), y: 0, in: size).x
        }
        return Sample(position: position, height: height)
    }

    /// Looks for a pole or jump between two neighboring samples, returning the points on either side.
    ///
    /// Homing in on the steepest part shrinks the gap for a continuous curve, however steep,
    /// but not for a broken one.
    private func findBreak(
        in expression: MathExpression, from start: Sample, to end: Sample
    ) -> (Sample, Sample)? {
        let gap = abs(end.height - start.height)
        let limit = expression.inputAxis == .horizontal ? size.height : size.width
        let isOffScreen = max(start.height, end.height) < 0 || min(start.height, end.height) > limit
        guard gap > 2, !isOffScreen else { return nil }

        var (left, right) = (start, end)
        for _ in 0..<Self.maximumBisections {
            let middle = sample(expression, at: (left.position + right.position) / 2)
            guard middle.isDefined else { break }
            if abs(middle.height - left.height) > abs(right.height - middle.height) {
                right = middle
            } else {
                left = middle
            }
            if abs(right.height - left.height) < gap / 4 { return nil }
        }
        return (left, right)
    }

    /// The last defined point before the function stops, so `sqrt(x)` starts at the axis
    /// instead of at the first sample past it.
    private func findDomainEdge(
        of expression: MathExpression, defined: Sample, undefined: Sample
    ) -> Sample {
        var (inside, outside) = (defined, undefined)
        for _ in 0..<Self.maximumBisections {
            let middle = sample(expression, at: (inside.position + outside.position) / 2)
            if middle.isDefined {
                inside = middle
            } else {
                outside = middle
            }
        }
        return inside
    }
}
