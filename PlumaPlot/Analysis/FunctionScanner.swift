//
//  FunctionScanner.swift
//  PlumaPlot
//

import Foundation

/// Finds the peaks and zeros of a function by sampling it, then homing in between samples.
nonisolated struct FunctionScanner {
    typealias Function = (Double) -> Double

    struct Sample {
        var input: Double
        var value: Double
    }

    /// A stretch of samples where the function is defined.
    struct Run {
        var samples: [Sample] = []
        /// Whether the function stops being defined there, rather than the range ending.
        var startsAtDomainEdge = false
        var endsAtDomainEdge = false
    }

    struct Peak {
        var input: Double
        var value: Double
        /// The function has a gap in this very point, like `sin(x)/x` at 0.
        var isHole = false
        /// The neighboring points are just as high.
        var isFlat = false
        /// The function stops being defined here.
        var isAtDomainEdge = false
        /// Right next to a pole or jump, so the function gets this far without having a peak.
        var isAtBreak = false
        /// Holds the peak and its closest samples.
        var bracket: ClosedRange<Double>
    }

    struct Zero {
        var input: Double
        /// The function has a gap in this very point.
        var isHole = false
    }

    private static let flatSampleCount = 8
    private static let overlapSampleCount = 40

    let step: Double
    private let sampleCount: Int
    let runs: [Run]
    private let function: Function
    private let magnitude: Function
    /// Set if the function counts as undefined outside of it.
    private let closedRange: ClosedRange<Double>?
    /// How far values spread over the view. Tolerances are relative to it.
    private let span: Double

    /// - Parameters:
    ///   - isClosed: Whether the function ends with the range, so that its ends can be peaks.
    ///     Otherwise it is assumed to go on.
    ///   - magnitude: The size of the numbers behind a value, which limits its precision.
    ///     For a difference, that is the size of its operands.
    init(
        range: ClosedRange<Double>, isClosed: Bool = false, sampleCount: Int, span: Double,
        magnitude: Function? = nil, function original: @escaping Function
    ) {
        let function: Function = isClosed
            ? { range.contains($0) ? original($0) : .nan }
            : original
        closedRange = isClosed ? range : nil
        self.span = span
        self.function = function
        self.magnitude = magnitude ?? { abs(function($0)) }
        let step = (range.upperBound - range.lowerBound) / Double(sampleCount)
        self.step = step
        self.sampleCount = sampleCount

        var runs: [Run] = []
        var current = Run()
        var previous: Sample?
        // Starts and ends just outside the range. The odd offset avoids round numbers, where
        // functions tend to have their gaps and special values.
        var inputs = (-1...sampleCount + 1).map { range.lowerBound + (Double($0) + 0.3819) * step }
        if isClosed {
            // The ends themselves count, even if the function jumps right next to them.
            inputs = [range.lowerBound] + inputs.filter {
                $0 > range.lowerBound && $0 < range.upperBound
            } + [range.upperBound]
            current.startsAtDomainEdge = true
        }
        for input in inputs {
            let sample = Sample(input: input, value: function(input))
            defer { previous = sample }

            if sample.value.isFinite {
                if let previous, !previous.value.isFinite {
                    current.startsAtDomainEdge = true
                    current.samples = [Self.domainEdge(of: function, from: sample, to: previous.input)]
                }
                current.samples.append(sample)
            } else if let previous, previous.value.isFinite {
                current.samples.append(Self.domainEdge(of: function, from: previous, to: input))
                current.endsAtDomainEdge = true
                runs.append(current)
                current = Run()
            }
        }
        if !current.samples.isEmpty {
            current.endsAtDomainEdge = isClosed
            runs.append(current)
        }
        self.runs = runs
    }

    /// The last defined point on the way to an undefined one.
    private static func domainEdge(
        of function: Function, from defined: Sample, to undefined: Double
    ) -> Sample {
        var (inside, outside) = (defined, undefined)
        for _ in 0..<100 {
            let middle = (inside.input + outside) / 2
            let value = function(middle)
            if value.isFinite {
                inside = Sample(input: middle, value: value)
            } else {
                outside = middle
            }
        }
        return inside
    }

    /// Differences up to this size are rounding errors.
    private func noise(at input: Double) -> Double {
        let magnitude = magnitude(input)
        return 1e-15 * span + (magnitude.isFinite ? 1e-14 * magnitude : 0)
    }

    // MARK: Oscillation

    /// A pair of samples with a turn between them that the samples themselves don't show.
    struct HiddenTurn {
        /// The outermost points known between the samples, including those.
        var lowest: Sample
        var highest: Sample
        var isPeak: Bool
        var isValley: Bool
    }

    /// Looks between the samples for signs that the function oscillates too rapidly for them.
    ///
    /// Peaks that show up as a high sample don't count, since `peaks` homes in on those.
    func hiddenTurns() -> [HiddenTurn] {
        let probeCount = 3
        var turns: [HiddenTurn] = []
        var index = 0
        for run in runs {
            let samples = run.samples
            for (position, (left, right)) in zip(samples, samples.dropFirst()).enumerated() {
                index += 1
                // Uneven positions, so they can't fall into step with a periodic function.
                let shift = (Double(index) * 0.618034).truncatingRemainder(dividingBy: 1)
                var (lowest, highest) = left.value < right.value ? (left, right) : (right, left)
                let (low, high) = (lowest.value, highest.value)
                for probe in 0..<probeCount {
                    let fraction = (Double(probe) + shift) / Double(probeCount)
                    let input = left.input + fraction * (right.input - left.input)
                    let value = function(input)
                    guard value.isFinite else { continue }
                    if value > highest.value { highest = Sample(input: input, value: value) }
                    if value < lowest.value { lowest = Sample(input: input, value: value) }
                }
                let margin = 1e-6 * span + 100 * noise(at: left.input)
                let isPeak = highest.value > high + margin
                    && !isTurn(in: run, at: position, sign: 1)
                let isValley = lowest.value < low - margin
                    && !isTurn(in: run, at: position, sign: -1)
                if isPeak || isValley {
                    turns.append(HiddenTurn(
                        lowest: lowest, highest: highest, isPeak: isPeak, isValley: isValley
                    ))
                }
            }
        }
        return turns
    }

    /// Whether the samples at `position` and after it show a peak, or a valley for a negative sign.
    private func isTurn(in run: Run, at position: Int, sign: Double) -> Bool {
        let samples = run.samples
        let (left, right) = (sign * samples[position].value, sign * samples[position + 1].value)
        let before = position > 0 ? sign * samples[position - 1].value : -.infinity
        let after = position + 2 < samples.count ? sign * samples[position + 2].value : -.infinity
        return left >= right && before < left || right >= left && after < right
    }

    /// Homes in on the peak of a hidden turn, or on its valley for `.minimum`.
    func peak(_ extremum: Extremum, of turn: HiddenTurn) -> Peak {
        let sign = extremum == .maximum ? 1.0 : -1.0
        let input = (extremum == .maximum ? turn.highest : turn.lowest).input
        var peak = refinePeak(
            of: height(sign: sign), in: input - step / 3...input + step / 3, candidates: [input]
        )
        peak.value *= sign
        peak.isAtBreak = !isContinuous(at: peak.input, value: peak.value)
        return peak
    }

    // MARK: Peaks

    /// Whether the function has one value over the whole range.
    var isConstant: Bool {
        guard runs.count == 1, let run = runs.first, let first = run.samples.first,
              let last = run.samples.last,
              !run.startsAtDomainEdge || isRangeEnd(first.input),
              !run.endsAtDomainEdge || isRangeEnd(last.input)
        else { return false }
        return run.samples.allSatisfy { abs($0.value - first.value) <= noise(at: first.input) }
    }

    /// Points that are higher than their surroundings, or lower for `.minimum`.
    ///
    /// Includes points right next to a pole or jump, marked with `isAtBreak`.
    func peaks(_ extremum: Extremum) -> [Peak] {
        let sign = extremum == .maximum ? 1.0 : -1.0
        let height = height(sign: sign)
        var peaks: [Peak] = []
        for run in runs {
            let samples = run.samples
            var start = 0
            while start < samples.count {
                // Samples of the same height share one peak.
                var end = start
                let noise = noise(at: samples[start].input)
                while end + 1 < samples.count,
                      abs(samples[end + 1].value - samples[start].value) <= noise {
                    end += 1
                }
                defer { start = end + 1 }

                let risesBefore = start == 0
                    ? run.startsAtDomainEdge
                    : sign * samples[start - 1].value < sign * samples[start].value
                let fallsAfter = end == samples.count - 1
                    ? run.endsAtDomainEdge
                    : sign * samples[end + 1].value < sign * samples[end].value
                guard risesBefore, fallsAfter else { continue }

                let first = samples[max(start - 1, 0)].input
                let last = samples[min(end + 1, samples.count - 1)].input
                var peak = refinePeak(
                    of: height, in: first...last,
                    candidates: [samples[start].input, samples[end].input]
                )
                peak.value *= sign
                peak.isAtDomainEdge = (start == 0 || end == samples.count - 1)
                    && !isRangeEnd(peak.input)
                // Rounding makes the bottom of a curve like `x^8 + 1` flat as well, but not for long.
                let isWide = end - start >= max(Self.flatSampleCount, sampleCount / 20)
                if isWide || !isContinuous(at: peak.input, value: peak.value) {
                    let first = samples[start], last = samples[end]
                    if sign * peak.value <= sign * first.value + noise,
                       isWide || isLevel(at: (first.input + last.input) / 2, value: first.value) {
                        // A step. It doesn't matter whether the curve jumps next to it.
                        peak.input = roundNumber(from: first.input, to: last.input) {
                            abs(function($0) - first.value) <= noise
                        }
                        peak.isFlat = true
                    } else {
                        peak.isAtBreak = !isRangeEnd(peak.input)
                    }
                }
                // Both sides of a hole have the same peak.
                if let previous = peaks.last, abs(previous.input - peak.input) < step / 1000 {
                    continue
                }
                peaks.append(peak)
            }
        }
        return peaks
    }

    private func height(sign: Double) -> Function {
        { [function] in
            let value = function($0)
            return value.isFinite ? sign * value : -.infinity
        }
    }

    private func isRangeEnd(_ input: Double) -> Bool {
        input == closedRange?.lowerBound || input == closedRange?.upperBound
    }

    /// Whether the function has the same value right around a point.
    private func isLevel(at input: Double, value: Double) -> Bool {
        [-1e-3, 0, 1e-3].allSatisfy {
            abs(function(input + $0 * step) - value) <= noise(at: input)
        }
    }

    /// The roundest number on a flat step, given its first and last sample.
    private func roundNumber(
        from start: Double, to end: Double, where isOnStep: (Double) -> Bool
    ) -> Double {
        let middle = (start + end) / 2
        // The edge of the step can be up to a sample further out.
        let range = start - step...end + step
        for decimals in 0...16 {
            for input in [middle, start] {
                if let candidate = roundNumber(near: input, in: range, precision: decimals),
                   isOnStep(candidate) {
                    return candidate
                }
            }
        }
        return middle
    }

    /// Golden-section search around the highest candidate. It never lets go of the highest point it
    /// knows, so a jump nearby can't lead it astray.
    private func refinePeak(
        of height: Function, in bracket: ClosedRange<Double>, candidates: [Double]
    ) -> Peak {
        let ratio = (3 - sqrt(5)) / 2
        var (lower, upper) = (bracket.lowerBound, bracket.upperBound)
        let width = upper - lower
        var input = (candidates + [lower + ratio * width, upper - ratio * width])
            .max { height($0) < height($1) }!
        var best = height(input)
        for _ in 0..<80 {
            let isAbove = upper - input > input - lower
            let probe = input + ratio * ((isAbove ? upper : lower) - input)
            let probeHeight = height(probe)
            if probeHeight > best {
                if isAbove { lower = input } else { upper = input }
                (input, best) = (probe, probeHeight)
            } else {
                if isAbove { upper = probe } else { lower = probe }
            }
        }
        let noise = noise(at: input)

        // Close to a peak, rounding errors hide which point is the highest. Prefer a round one.
        for candidate in roundNumbers(near: input, in: bracket) {
            let candidateHeight = height(candidate)
            if candidateHeight.isFinite {
                if candidateHeight >= best - noise {
                    return Peak(input: candidate, value: candidateHeight, bracket: bracket)
                }
            } else if isHole(candidate, near: input) {
                return Peak(input: candidate, value: best, isHole: true, bracket: bracket)
            }
        }
        return Peak(input: input, value: best, bracket: bracket)
    }

    /// Whether an undefined point is a mere gap in the curve at `input`.
    private func isHole(_ candidate: Double, near input: Double) -> Bool {
        // An infinite value is a pole.
        guard function(candidate).isNaN, closedRange?.contains(candidate) != false else {
            return false
        }
        let distance = abs(candidate - input)
        if distance <= 1e-15 * max(abs(input), step) { return true }
        guard distance <= 1e-5 * step else { return false }
        return [-1e-5, 1e-5].allSatisfy { offset in
            let value = function(candidate + offset * step)
            return value.isFinite && abs(value - function(input)) <= 1e-6 * span
        }
    }

    /// Whether the function settles on its value from both sides, or on one at the edge of its
    /// domain. Next to a pole or jump, most of the change happens in the last tiny bit.
    ///
    /// Takes the value separately, since it can't be computed inside a hole.
    private func isContinuous(at input: Double, value: Double) -> Bool {
        return [-1.0, 1.0].allSatisfy { side in
            let near = function(input + side * max(step * 1e-6, 8 * input.ulp))
            guard near.isFinite else { return !near.isInfinite }
            // More than one, as some can be outside the domain, or at the same point of the next
            // wave.
            let change = [1, 0.38, 0.1, 0.01, 0.001]
                .map { abs(function(input + side * $0 * step) - near) }
                .filter(\.isFinite)
                .max()
            guard let change else { return true }
            return abs(near - value) <= change / 10 + 1e-12 * (span + abs(value))
        }
    }

    /// Numbers close to `input`, with ever more decimals. Reaches just past the range, because
    /// the computed edge of a domain falls slightly short of the real one.
    private func roundNumbers(near input: Double, in range: ClosedRange<Double>) -> [Double] {
        let margin = 1e-12 * step
        let range = range.lowerBound - margin...range.upperBound + margin
        return (0...16).compactMap { roundNumber(near: input, in: range, precision: $0) }
    }

    /// - Parameter precision: The number of digits to keep, roughly.
    private func roundNumber(
        near input: Double, in range: ClosedRange<Double>, precision: Int
    ) -> Double? {
        let size = max(abs(input), range.upperBound - range.lowerBound)
        guard size > 0, size.isFinite else { return nil }
        let decimals = precision - Int(ceil(log10(size)))
        let unit = pow(10, Double(abs(decimals)))
        let candidate = decimals >= 0
            ? (input * unit).rounded() / unit
            : (input / unit).rounded() * unit
        return range.contains(candidate) ? candidate : nil
    }

    // MARK: Zeros

    /// Whether the function is zero wherever it is defined.
    var isZeroEverywhere: Bool {
        !runs.isEmpty && runs.allSatisfy { run in
            run.samples.allSatisfy {
                abs($0.value) <= 1e-10 * span + 100 * noise(at: $0.input)
            }
        }
    }

    /// Stretches where the function stays zero.
    var zeroStretches: [ClosedRange<Double>] {
        runs.flatMap { run in
            run.samples
                .split { abs($0.value) > noise(at: $0.input) }
                .filter { $0.count >= Self.overlapSampleCount }
                .map { $0.first!.input - step...$0.last!.input + step }
        }
    }

    /// Where the function crosses or touches zero, in ascending order. Leaves out `zeroStretches`.
    func zeros() -> [Zero] {
        var zeros: [Zero] = []
        for run in runs {
            for (left, right) in zip(run.samples, run.samples.dropFirst())
            where left.value == 0 || (left.value < 0) != (right.value < 0) {
                zeros += crossing(between: left.input, and: right.input)
            }
        }
        // Between samples, the function may touch zero, or cross it and come back.
        for (extremum, sign) in [(Extremum.maximum, 1.0), (.minimum, -1.0)] {
            for peak in peaks(extremum) {
                let height = sign * peak.value
                let (start, end) = (peak.bracket.lowerBound, peak.bracket.upperBound)
                if height > noise(at: peak.input) {
                    if sign * function(start) < 0 { zeros += crossing(between: start, and: peak.input) }
                    if sign * function(end) < 0 { zeros += crossing(between: peak.input, and: end) }
                } else if height >= -tolerance(at: peak.input) {
                    zeros.append(Zero(input: peak.input, isHole: peak.isHole))
                }
            }
        }

        let stretches = zeroStretches
        return zeros.sorted { $0.input < $1.input }.reduce(into: []) { result, zero in
            if let last = result.last, zero.input - last.input < step / 1000 {
                result[result.count - 1].isHole = last.isHole || zero.isHole
            } else if !stretches.contains(where: { $0.contains(zero.input) }) {
                result.append(zero)
            }
        }
    }

    /// How far from zero a touching point may be. At the edge of the domain, functions like
    /// `sqrt(2 - x^2)` are too steep to come any closer.
    private func tolerance(at input: Double) -> Double {
        let isAtEdge = runs.contains {
            ($0.startsAtDomainEdge && $0.samples.first?.input == input)
                || ($0.endsAtDomainEdge && $0.samples.last?.input == input)
        }
        return isAtEdge ? 1e-7 * span : 1e-11 * span + noise(at: input)
    }

    /// Bisects a change of sign. Empty if that is a pole or a jump.
    private func crossing(between start: Double, and end: Double) -> [Zero] {
        var (left, right) = (start, end)
        let startsNegative = function(left) < 0
        for _ in 0..<100 {
            let middle = (left + right) / 2
            let value = function(middle)
            guard value.isFinite else { break }
            if (value < 0) == startsNegative { left = middle } else { right = middle }
        }
        let zero = abs(function(left)) <= abs(function(right)) ? left : right
        let error = abs(function(zero))
        guard error <= 1e-6 * span else { return [] }

        let limit = max(error, noise(at: zero))
        for candidate in roundNumbers(near: zero, in: start...end) {
            if abs(function(candidate)) <= limit { return [Zero(input: candidate)] }
            if isHole(candidate, near: zero) { return [Zero(input: candidate, isHole: true)] }
        }
        return [Zero(input: zero)]
    }
}

nonisolated enum Extremum {
    case minimum, maximum
}
