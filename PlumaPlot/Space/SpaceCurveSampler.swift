//
//  SpaceCurveSampler.swift
//  PlumaPlot
//

import Foundation
import simd

/// Turns a curve in space into short straight lines, as far as they are in the cube.
nonisolated struct SpaceCurveSampler {
    let curve: SpaceCurve
    let region: SpaceRegion

    /// In units of the cube, like that of surfaces, but lines are easier to look at closely.
    private static let tolerance = 0.0005
    private static let deepestLevel = 16
    private static let breakLevel = 6

    func lines() -> [[SpaceCurveSample]] {
        let point = curve.compiled(), region = region
        func sample(_ input: Double) -> SpaceCurveSample {
            SpaceCurveSample(input: input, point: region.unit(point(input)))
        }
        let length = curve.inputs.upperBound - curve.inputs.lowerBound
        let count = Int((16 * length).rounded(.up)).clamped(to: 200...4000)
        var last = sample(curve.inputs.lowerBound)
        var samples = [last.point.isFinite ? last : nil]
        for index in 1...count {
            let next = sample(curve.inputs.value(at: Double(index) / Double(count)))
            append(from: last, to: next, level: 0, sample, to: &samples)
            last = next
        }
        return Self.clipped(samples)
    }

    /// Adds everything after the first sample. Missing ones are gaps.
    private func append(
        from start: SpaceCurveSample, to end: SpaceCurveSample, level: Int,
        _ sample: (Double) -> SpaceCurveSample, to samples: inout [SpaceCurveSample?]
    ) {
        let middle = sample((start.input + end.input) / 2)
        let defined = [start, end, middle].map(\.point).filter(\.isFinite)
        guard let (low, high) = defined.bounds else { return }
        let isDefined = defined.count == 3
        let error = isDefined ? distance(middle.point, (start.point + end.point) / 2) : 0
        let margin = 1 + 2 * error
        let isOutside = low.max() > margin || high.min() < -margin
        if isDefined, isOutside || error <= Self.tolerance {
            samples.append(end)
            return
        }
        if level >= Self.breakLevel || isOutside {
            if let (last, next) = Self.gap(from: start, to: end, sample) {
                if level >= Self.deepestLevel - 4 || isOutside {
                    if let last { samples.append(last) }
                    samples.append(nil)
                    if let next { samples += [next, end] }
                    return
                }
            } else if level >= Self.deepestLevel {
                samples.append(end)
                return
            }
        }
        append(from: start, to: middle, level: level + 1, sample, to: &samples)
        append(from: middle, to: end, level: level + 1, sample, to: &samples)
    }

    /// The last places before and after a jump, or where the curve isn't defined.
    private static func gap(
        from start: SpaceCurveSample, to end: SpaceCurveSample, _ sample: (Double) -> SpaceCurveSample
    ) -> (SpaceCurveSample?, SpaceCurveSample?)? {
        func last(from inside: SpaceCurveSample, to outside: SpaceCurveSample) -> SpaceCurveSample {
            lastInside(
                from: inside, to: outside, steps: 60, middle: { sample(($0.input + $1.input) / 2) },
                isInside: \.point.isFinite
            )
        }
        guard start.point.isFinite else {
            return end.point.isFinite ? (nil, last(from: end, to: start)) : (nil, nil)
        }
        guard end.point.isFinite else { return (last(from: start, to: end), nil) }
        var (low, high) = (start, end)
        for _ in 0..<50 {
            let middle = sample((low.input + high.input) / 2)
            if middle.input == low.input || middle.input == high.input { break }
            guard middle.point.isFinite else {
                let ends = (last(from: low, to: middle), last(from: high, to: middle))
                return distance(ends.0.point, ends.1.point) < 1e-3 ? nil : ends
            }
            if distance(low.point, middle.point) > distance(middle.point, high.point) {
                high = middle
            } else {
                low = middle
            }
        }
        return distance(low.point, high.point) < 1e-3 ? nil : (low, high)
    }

    /// The parts in the cube.
    static func clipped(_ samples: [SpaceCurveSample?]) -> [[SpaceCurveSample]] {
        var lines: [[SpaceCurveSample]] = []
        for (start, end) in zip(samples, samples.dropFirst()) {
            guard let start, let end, start.point.isFinite, end.point.isFinite,
                  let part = cubePart(from: start.point, to: end.point)
            else { continue }
            func sample(at part: Double) -> SpaceCurveSample {
                part == 0 ? start : part == 1 ? end : SpaceCurveSample(
                    input: start.input + part * (end.input - start.input),
                    point: start.point + part * (end.point - start.point)
                )
            }
            let (first, last) = (sample(at: part.lowerBound), sample(at: part.upperBound))
            if lines.last?.last == first {
                lines[lines.count - 1].append(last)
            } else {
                lines.append([first, last])
            }
        }
        return lines
    }

    /// The part of a line in the cube, from 0 at its start to 1 at its end.
    static func cubePart(from start: SpacePoint, to end: SpacePoint) -> ClosedRange<Double>? {
        let part = (0.0...1).part(from: start, changingBy: end - start)
        // Not if it only touches the cube.
        return part.flatMap { $0.lowerBound < $0.upperBound ? $0 : nil }
    }
}
