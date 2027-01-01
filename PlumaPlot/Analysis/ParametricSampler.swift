//
//  ParametricSampler.swift
//  PlumaPlot
//

import CoreGraphics

/// A curve that moves through the plane as its input changes, such as a polar one with its angle.
nonisolated protocol ParametricCurve: Equatable, Sendable {
    /// Those that draw the curve.
    var inputs: ClosedRange<Double> { get }
    /// The variable, such as θ or t.
    var inputName: String { get }
    /// Where the curve starts and ends because of a condition.
    var endPoints: [CurveEnd] { get }

    /// Not finite where the curve is undefined.
    func point(at input: Double) -> CGPoint
}

nonisolated struct CurveEnd: Equatable {
    let point: CGPoint
    /// Whether the curve includes this point, rather than only getting there.
    let isIncluded: Bool
}

nonisolated extension ParametricCurve {
    func isSame(as other: any ParametricCurve) -> Bool {
        other as? Self == self
    }
}

nonisolated extension [CurveEnd] {
    /// Without those where the curve closes, like a circle that goes from 0 to 2π.
    var withoutClosedOnes: [CurveEnd] {
        filter { end in
            let others = filter {
                $0.point.distance(to: end.point) <= 1e-9 * Swift.max(1, end.point.distance(to: .zero))
            }
            return others.count == 1 || others.allSatisfy { !$0.isIncluded }
        }
    }
}

/// Turns a parametric curve into the screen-space polylines that draw it.
///
/// Splits the input until each piece is straight, looking closer only where the curve is in view.
nonisolated struct ParametricSampler: Equatable {
    let viewport: GraphViewport
    let size: CGSize

    struct Sample: Equatable {
        let input: Double
        let point: CGPoint
    }

    /// Fine enough to notice every petal of a rose, before looking closer.
    private static let piecesPerHalfTurn = 256.0
    private static let pieceCounts = 256.0...10_240
    /// Ends up at inputs too close to tell apart, where only a pole or jump is still not straight.
    private static let maximumDepth = 36
    /// How far a curve may be from its straight pieces, in points.
    private static let tolerance = 0.1
    /// Curves that need more are too dense to make out anyway.
    private static let maximumSampleCount = 150_000
    /// How far lines go on outside of the view, in points.
    private static let margin = 20.0

    private struct State {
        var lines: [[Sample]] = []
        var sampleCount = 0
    }

    private var bounds: CGRect {
        CGRect(origin: .zero, size: size).insetBy(dx: -Self.margin, dy: -Self.margin)
    }

    /// One polyline per continuous stretch in view, so poles and jumps aren't joined by a line.
    func lines(for curve: some ParametricCurve) -> [[Sample]] {
        guard size.width > 0, size.height > 0 else { return [] }
        var state = State()
        let (start, end) = (curve.inputs.lowerBound, curve.inputs.upperBound)
        let pieces = ((end - start) / .pi * Self.piecesPerHalfTurn).rounded(.up)
        let count = Int(pieces.clamped(to: Self.pieceCounts))
        var previous = sample(curve, at: start)
        for index in 1...count {
            let next = sample(curve, at: start + (end - start) * Double(index) / Double(count))
            add(curve, from: previous, to: next, depth: 0, state: &state)
            previous = next
        }
        return state.lines
    }

    /// Not finite where the curve is undefined.
    func sample(_ curve: some ParametricCurve, at input: Double) -> Sample {
        let point = curve.point(at: input)
        return Sample(input: input, point: viewport.screenPoint(x: point.x, y: point.y, in: size))
    }

    private func add(
        _ curve: some ParametricCurve, from start: Sample, to end: Sample, depth: Int, state: inout State
    ) {
        let between = [0.25, 0.5, 0.75].map { part in
            sample(curve, at: start.input + part * (end.input - start.input))
        }
        state.sampleCount += between.count
        let samples = [start] + between + [end]
        let definedCount = samples.count(where: \.point.isDefined)
        guard definedCount > 0 else { return }

        if definedCount == samples.count {
            let isStraight = between.allSatisfy {
                $0.point.distance(toLineFrom: start.point, to: end.point) <= Self.tolerance
            }
            // At a jump, all samples are at one end or the other.
            let gaps = zip(samples, samples.dropFirst()).map { $0.point.distance(to: $1.point) }
            if isStraight, gaps.max()! <= max(1, 0.75 * gaps.reduce(0, +)) {
                state.lines.append(from: start, to: end, clippedTo: bounds)
                return
            }
            // What is in between may go a little further than the samples.
            let xs = samples.map(\.point.x), ys = samples.map(\.point.y)
            let box = CGRect(
                x: xs.min()!, y: ys.min()!,
                width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!
            )
            guard box.insetBy(dx: -box.width, dy: -box.height).intersects(bounds) else { return }
        }

        let isTooDense = state.sampleCount > Self.maximumSampleCount
        guard depth < Self.maximumDepth, !isTooDense else {
            guard start.point.isDefined, end.point.isDefined else { return }
            if start.point.distance(to: end.point) <= 1 || isTooDense && depth == 0 {
                state.lines.append(from: start, to: end, clippedTo: bounds)
            }
            return
        }
        add(curve, from: start, to: between[1], depth: depth + 1, state: &state)
        add(curve, from: between[1], to: end, depth: depth + 1, state: &state)
    }
}

private nonisolated extension CGPoint {
    /// Points further away than this are as good as infinite, and too large to calculate with.
    var isDefined: Bool { abs(x) < 1e100 && abs(y) < 1e100 }
}

nonisolated extension [CGPoint] {
    /// The parts of a polyline that are inside.
    func clipped(to rect: CGRect) -> [[CGPoint]] {
        let samples = map { ParametricSampler.Sample(input: 0, point: $0) }
        var lines: [[ParametricSampler.Sample]] = []
        for (start, end) in zip(samples, samples.dropFirst()) {
            lines.append(from: start, to: end, clippedTo: rect)
        }
        return lines.map { $0.map(\.point) }
    }
}

private nonisolated extension [[ParametricSampler.Sample]] {
    /// Adds the part of a straight piece that is inside, continuing the last line if it can.
    mutating func append(
        from start: ParametricSampler.Sample, to end: ParametricSampler.Sample, clippedTo rect: CGRect
    ) {
        let (from, to) = (start.point, end.point)
        guard let part = (0...1).part(from: from.x, changingBy: to.x - from.x, within: rect.minX...rect.maxX)?
            .part(from: from.y, changingBy: to.y - from.y, within: rect.minY...rect.maxY) else { return }
        func sample(at part: Double) -> ParametricSampler.Sample {
            part == 0 ? start : part == 1 ? end : ParametricSampler.Sample(
                input: start.input + part * (end.input - start.input),
                point: from.moved(towards: to, by: part)
            )
        }
        let (first, last) = (sample(at: part.lowerBound), sample(at: part.upperBound))
        if self.last?.last == first {
            self[count - 1].append(last)
        } else {
            append([first, last])
        }
    }
}

/// Keeps the latest lines, as moving the pointer over the graph needs them each time.
final class ParametricCache {
    static let shared = ParametricCache()

    private static let maximumCount = 20
    private var entries: [(
        curve: any ParametricCurve, sampler: ParametricSampler, lines: [[ParametricSampler.Sample]]
    )] = []

    func lines(
        for curve: any ParametricCurve, viewport: GraphViewport, size: CGSize
    ) -> [[ParametricSampler.Sample]] {
        let sampler = ParametricSampler(viewport: viewport, size: size)
        if let entry = entries.last(where: { $0.sampler == sampler && $0.curve.isSame(as: curve) }) {
            return entry.lines
        }
        let lines = sampler.lines(for: curve)
        if entries.count == Self.maximumCount { entries.removeFirst() }
        entries.append((curve, sampler, lines))
        return lines
    }
}
