//
//  CurveSampler.swift
//  PlumaPlot
//

import CoreGraphics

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
            current.append(CGPoint(input: sample.position, value: height, along: expression.inputAxis))
        }
        func finishSegment() {
            if current.count > 1 { segments.append(current) }
            current = []
        }

        let positions = positions ?? 0...size.length(along: expression.inputAxis)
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
        let axis = expression.inputAxis
        let place = viewport.mathPoint(at: CGPoint(x: position, y: position), in: size)
        let value = expression.value(at: place.position(along: axis))
        let end = viewport.screenPoint(x: value, y: value, in: size)
        return Sample(position: position, height: end.position(along: axis.other))
    }

    /// Looks for a pole or jump between two neighboring samples, returning the points on either side.
    ///
    /// Homing in on the steepest part shrinks the gap for a continuous curve, however steep,
    /// but not for a broken one.
    private func findBreak(
        in expression: MathExpression, from start: Sample, to end: Sample
    ) -> (Sample, Sample)? {
        let gap = abs(end.height - start.height)
        let limit = size.length(along: expression.inputAxis.other)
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
        lastInside(from: defined, to: undefined, steps: Self.maximumBisections, middle: {
            sample(expression, at: ($0.position + $1.position) / 2)
        }, isInside: \.isDefined)
    }
}
