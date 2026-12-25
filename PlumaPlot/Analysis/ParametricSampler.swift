//
//  ParametricSampler.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation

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
                hypot($0.point.x - end.point.x, $0.point.y - end.point.y)
                    <= 1e-9 * Swift.max(1, hypot(end.point.x, end.point.y))
            }
            return others.count == 1 || others.allSatisfy { !$0.isIncluded }
        }
    }
}

/// Turns a parametric curve into the screen-space polylines that draw it.
///
/// Splits the input until each piece is straight, looking closer only where the curve is in view.
nonisolated struct ParametricSampler {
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
            let gaps = zip(samples, samples.dropFirst())
                .map { hypot($1.point.x - $0.point.x, $1.point.y - $0.point.y) }
            if isStraight, gaps.max()! <= max(1, 0.75 * gaps.reduce(0, +)) {
                append(from: start, to: end, state: &state)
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
            let gap = hypot(end.point.x - start.point.x, end.point.y - start.point.y)
            if gap <= 1 || isTooDense && depth == 0 { append(from: start, to: end, state: &state) }
            return
        }
        add(curve, from: start, to: between[1], depth: depth + 1, state: &state)
        add(curve, from: between[1], to: end, depth: depth + 1, state: &state)
    }

    /// Adds the part of a straight piece that is in view, continuing the last line if it can.
    private func append(from start: Sample, to end: Sample, state: inout State) {
        guard let parts = bounds.parts(ofLineFrom: start.point, to: end.point) else { return }
        func sample(_ part: Double) -> Sample {
            if part == 0 { return start }
            if part == 1 { return end }
            return Sample(
                input: start.input + part * (end.input - start.input),
                point: CGPoint(
                    x: start.point.x + part * (end.point.x - start.point.x),
                    y: start.point.y + part * (end.point.y - start.point.y)
                )
            )
        }
        let (first, last) = (sample(parts.lowerBound), sample(parts.upperBound))
        if state.lines.last?.last == first {
            state.lines[state.lines.count - 1].append(last)
        } else {
            state.lines.append([first, last])
        }
    }
}

private nonisolated extension CGPoint {
    /// Points further away than this are as good as infinite, and too large to calculate with.
    var isDefined: Bool { abs(x) < 1e100 && abs(y) < 1e100 }

    func distance(toLineFrom start: CGPoint, to end: CGPoint) -> Double {
        let point = closestPoint(from: start, to: end)
        return hypot(point.x - x, point.y - y)
    }
}

nonisolated extension [CGPoint] {
    /// The parts of a polyline that are inside.
    func clipped(to rect: CGRect) -> [[CGPoint]] {
        var lines: [[CGPoint]] = []
        for (start, end) in zip(self, dropFirst()) {
            guard let parts = rect.parts(ofLineFrom: start, to: end) else { continue }
            func point(_ part: Double) -> CGPoint {
                if part == 0 { return start }
                if part == 1 { return end }
                return CGPoint(
                    x: start.x + part * (end.x - start.x), y: start.y + part * (end.y - start.y)
                )
            }
            let (first, last) = (point(parts.lowerBound), point(parts.upperBound))
            if lines.last?.last == first {
                lines[lines.count - 1].append(last)
            } else {
                lines.append([first, last])
            }
        }
        return lines
    }
}

private nonisolated extension CGRect {
    /// Which part of a line is inside, from 0 at its start to 1 at its end.
    func parts(ofLineFrom start: CGPoint, to end: CGPoint) -> ClosedRange<Double>? {
        var (first, last) = (0.0, 1.0)
        for (from, to, low, high) in [
            (start.x, end.x, minX, maxX), (start.y, end.y, minY, maxY),
        ] {
            let change = to - from
            guard change != 0 else {
                if from < low || from > high { return nil }
                continue
            }
            let ends = [(low - from) / change, (high - from) / change]
            first = max(first, ends.min()!)
            last = min(last, ends.max()!)
        }
        return first <= last ? first...last : nil
    }
}

/// Keeps the latest lines, as moving the pointer over the graph needs them each time.
final class ParametricCache {
    static let shared = ParametricCache()

    private struct Entry {
        let curve: any ParametricCurve
        let viewport: GraphViewport
        let size: CGSize
        let lines: [[ParametricSampler.Sample]]
    }

    private static let maximumCount = 20
    private var entries: [Entry] = []

    func lines(
        for curve: any ParametricCurve, viewport: GraphViewport, size: CGSize
    ) -> [[ParametricSampler.Sample]] {
        if let entry = entries.last(where: {
            $0.viewport == viewport && $0.size == size && $0.curve.isSame(as: curve)
        }) {
            return entry.lines
        }
        let lines = ParametricSampler(viewport: viewport, size: size).lines(for: curve)
        if entries.count == Self.maximumCount { entries.removeFirst() }
        entries.append(Entry(curve: curve, viewport: viewport, size: size, lines: lines))
        return lines
    }
}
