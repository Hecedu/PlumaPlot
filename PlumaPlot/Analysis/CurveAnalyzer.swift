//
//  CurveAnalyzer.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation

/// A point found on a curve.
nonisolated struct SearchPoint: Equatable {
    var x: Double
    var y: Double
    /// Only on the 3D graph.
    var z: Double?
    var note: String?

    var distanceToOrigin: Double { hypot(hypot(x, y), z ?? 0) }

    func distance(to other: SearchPoint) -> Double {
        hypot(hypot(x - other.x, y - other.y), (z ?? 0) - (other.z ?? 0))
    }

    /// The coordinates as shown.
    func text(format: (Double) -> String) -> String {
        "(\([x, y, z].compactMap { $0.map(format) }.joined(separator: ", ")))"
    }

    /// With the hyphen other apps expect as a minus sign.
    func copyText(format: (Double) -> String) -> String { text(format: format).replacing("−", with: "-") }
}

/// The points a search found, and anything worth knowing about them.
nonisolated struct SearchOutcome: Equatable {
    var points: [SearchPoint] = []
    var message: String?
    /// Where two surfaces of the 3D graph meet.
    var lines: [[SpacePoint]] = []

    /// That of the first point, if several are equally close.
    var indexClosestToOrigin: Int? {
        guard let distance = points.map(\.distanceToOrigin).min() else { return nil }
        // Rounding errors shouldn't decide between two sides of a symmetric curve.
        return points.firstIndex { $0.distanceToOrigin <= distance * (1 + 1e-9) }
    }

    // MARK: Pages

    static let pointsPerPage = 6

    /// At least one, even if it is empty.
    var pageCount: Int { max(1, (points.count + Self.pointsPerPage - 1) / Self.pointsPerPage) }

    /// The points on a page, counting from 0, or on the last one if there are fewer pages.
    func indices(onPage page: Int) -> Range<Int> {
        let start = page.clamped(to: 0...pageCount - 1) * Self.pointsPerPage
        return start..<min(start + Self.pointsPerPage, points.count)
    }

    /// The point that was at `old`, which may have moved slightly by being calculated again.
    func point(near old: SearchPoint?, within distance: Double) -> SearchPoint? {
        guard let old else { return nil }
        return points.filter { $0.distance(to: old) <= distance }
            .min { $0.distance(to: old) < $1.distance(to: old) }
    }
}

nonisolated extension SearchPoint {
    init(_ point: CGPoint, note: String? = nil) {
        // Adding zero turns -0 into 0.
        self.init(x: point.x + 0, y: point.y + 0, note: note)
    }
}

/// The outcomes that searches on the 2D and the 3D graph have in common.
nonisolated extension SearchOutcome {
    static let undefined = SearchOutcome(message: "Undefined here")

    /// - Parameter message: Says that nothing in view makes the equation true.
    init(_ points: [SearchPoint], of solutions: EquationSolver.Solutions, ifNone message: String) {
        self.init(points: points)
        if points.isEmpty { self.message = solutions.isEmpty ? message : CurveAnalyzer.wholeRange }
    }

    static func intersections(at points: [SearchPoint]) -> Self {
        Self(points: points, message: points.isEmpty ? CurveAnalyzer.noIntersection : nil)
    }

    /// The highest or lowest points in view, for a function that goes further than them elsewhere.
    ///
    /// - Parameter isAtEdge: Whether it does so at the edge of the view, rather than at a break.
    static func extrema(
        _ extremum: Extremum, at points: [SearchPoint], butGoing direction: String, isAtEdge: Bool
    ) -> Self {
        Self(points: points, message: points.isEmpty
            ? "No \(extremum.rawValue) in view\(isAtEdge ? ". Goes \(direction) at the edge" : "")"
            : "Goes \(direction) at \(isAtEdge ? "the edge of the view" : "a break")")
    }
}

/// Answers questions about curves, mostly about the part of them that is in view.
///
/// Works on the functions themselves, so the zoom level doesn't limit the precision.
nonisolated struct CurveAnalyzer {
    let viewport: GraphViewport
    let size: CGSize

    private static let samplesPerPoint = 2.0
    private static let samplesPerRange = 100_000
    static let holeNote = "Not defined exactly here"
    static let flatNote = "One point of a flat stretch"
    static let rapidInRange = "The function oscillates too rapidly to search this range "
        + "reliably. Some extrema may be missing. Try a narrower range."
    static let rapidInView = "The function oscillates too rapidly to search this view "
        + "reliably. Some extrema may be missing. Try zooming in."
    private static let rapidCrossings = "These curves oscillate too rapidly to search this view "
        + "reliably. Some intersections may be missing. Try zooming in."

    static let sameCurves = "These curves are the same in view"
    static let partialOverlap = "These curves overlap for part of the view"
    static let noIntersection = "No intersection in view"
    static let wholeRange = "This equation is true for a whole range"

    // MARK: Searches

    func value(of expression: MathExpression, at input: Double) -> SearchOutcome {
        let value = expression.value(at: input)
        guard value.isFinite else { return .undefined }
        let point = CGPoint(input: input, value: value, along: expression.inputAxis)
        return SearchOutcome(points: [SearchPoint(point)])
    }

    /// The highest peaks or lowest valleys in view. For a sideways curve, the ones furthest right
    /// or left.
    func extrema(_ extremum: Extremum, of expression: MathExpression) -> SearchOutcome {
        let axis = expression.inputAxis
        let range = visibleRange(along: axis)
        let span = visibleSpan(along: axis.other)
        let scanner = FunctionScanner(
            range: range, sampleCount: sampleCount(along: axis), span: span,
            function: expression.value(at:)
        )
        let samples = scanner.runs.flatMap(\.samples).filter { range.contains($0.input) }
        guard samples.contains(where: { isInView($0.value, along: axis.other) }) else {
            return SearchOutcome(message: "This curve isn’t in view")
        }
        let sign = extremum.sign
        let visibleValues = visibleRange(along: axis.other)
        let hidden = hiddenPeaks(
            extremum, in: scanner, span: span,
            limit: sign > 0 ? visibleValues.upperBound : -visibleValues.lowerBound
        )
        if hidden.turnCount == 0, scanner.isConstant {
            return SearchOutcome(message: "Flat at \(axis.other.name) = \(formatted(samples[0].value))")
        }

        let candidates = scanner.peaks(extremum) + hidden.peaks
        let peaks = distinct(candidates, within: scanner.step / 1000).filter {
            !$0.isAtBreak && isInView($0.input, along: axis)
                && isInView($0.value, along: axis.other)
        }
        let best = peaks.map { sign * $0.value }.max()
        let points = highest(peaks, sign: sign, span: span, on: expression)
        if hidden.isRapid { return SearchOutcome(points: points, message: Self.rapidInView) }

        // The curve may still go further, by leaving the view or at a jump.
        let furthest = samples.max { sign * $0.value < sign * $1.value }!
        let isFurther = best.map { sign * furthest.value > $0 + 1e-6 * span } ?? true
        guard isFurther else { return SearchOutcome(points: points) }
        let isAtEdge = !isInView(furthest.value, along: axis.other)
            || min(furthest.input - range.lowerBound, range.upperBound - furthest.input)
                < 1.5 * scanner.step
        let direction = direction(of: extremum, along: axis)
        return .extrema(extremum, at: points, butGoing: direction, isAtEdge: isAtEdge)
    }

    /// The highest or lowest points between two inputs, whether they are in view or not. The ends
    /// of the range count.
    func extrema(
        _ extremum: Extremum, of expression: MathExpression, in range: ClosedRange<Double>
    ) -> SearchOutcome {
        let axis = expression.inputAxis
        let span = Self.typicalSpan(of: expression.value(at:), in: range)
        let scanner = FunctionScanner(
            range: range, isClosed: true, sampleCount: Self.samplesPerRange, span: span,
            function: expression.value(at:)
        )
        let samples = scanner.runs.flatMap(\.samples)
        guard let first = samples.first else {
            return SearchOutcome(message: "Undefined in this range")
        }
        let sign = extremum.sign
        let hidden = hiddenPeaks(extremum, in: scanner, span: span)
        if hidden.turnCount == 0, scanner.isConstant {
            return SearchOutcome(message: "Flat at \(axis.other.name) = \(formatted(first.value))")
        }

        let candidates = scanner.peaks(extremum) + hidden.peaks
        let peaks = distinct(candidates.filter { !$0.isAtBreak }, within: scanner.step / 1000)
        let best = peaks.map { sign * $0.value }.max() ?? -.infinity
        // Next to a pole or jump, the curve can get higher than any peak.
        let furthest = max(hidden.furthest, candidates.map { sign * $0.value }.max() ?? -.infinity)
        let isFurther = furthest > best + 1e-6 * span
        let points = isFurther ? [] : highest(peaks, sign: sign, span: span, on: expression)
        if hidden.isRapid { return SearchOutcome(points: points, message: Self.rapidInRange) }
        if isFurther {
            let direction = direction(of: extremum, along: axis)
            return SearchOutcome(message: "No \(extremum.rawValue) found. Goes \(direction) at a break")
        }
        return SearchOutcome(points: points)
    }

    /// What the function does between the samples.
    ///
    /// - Parameter limit: How high it can go and still be of interest, or how low for `.minimum`,
    ///   with the sign flipped.
    /// - Returns: The peaks the samples miss, how far the function goes, and whether it oscillates
    ///   too rapidly to find all of them.
    private func hiddenPeaks(
        _ extremum: Extremum, in scanner: FunctionScanner, span: Double, limit: Double = .infinity
    ) -> (peaks: [FunctionScanner.Peak], furthest: Double, turnCount: Int, isRapid: Bool) {
        let sign = extremum.sign
        let turns = scanner.hiddenTurns()
        func height(of turn: FunctionScanner.HiddenTurn) -> Double {
            sign * (sign > 0 ? turn.highest.value : turn.lowest.value)
        }
        let samples = scanner.runs.flatMap(\.samples)
        let heights = (samples.map { sign * $0.value } + turns.map(height)).filter { $0 <= limit }
        let furthest = heights.max() ?? -.infinity
        // Turns far below the maximum don't matter, unless they are everywhere.
        let reach = 0.1 * min(span, furthest - (heights.min() ?? 0))
        let relevantTurns = turns.filter { height(of: $0) >= furthest - reach }
        // There may be too many to look at each of them.
        let peaks = relevantTurns
            .filter { sign > 0 ? $0.isPeak : $0.isValley }
            .sorted { height(of: $0) > height(of: $1) }
            .prefix(1000)
            .map { scanner.peak(extremum, of: $0) }
        let isRapid = relevantTurns.count >= 3 || turns.count * 5 > samples.count
        return (peaks, furthest, turns.count, isRapid)
    }

    /// In ascending order, without those that are the same but for rounding.
    private func distinct(
        _ peaks: [FunctionScanner.Peak], within tolerance: Double
    ) -> [FunctionScanner.Peak] {
        peaks.sorted { $0.input < $1.input }.reduce(into: []) { result, peak in
            if let last = result.last, peak.input - last.input < tolerance { return }
            result.append(peak)
        }
    }

    /// The highest peaks, or the lowest for a negative `sign`.
    private func highest(
        _ peaks: [FunctionScanner.Peak], sign: Double, span: Double, on expression: MathExpression
    ) -> [SearchPoint] {
        guard let best = peaks.map({ sign * $0.value }).max() else { return [] }
        return peaks
            .filter { sign * $0.value >= best - 1e-9 * span }
            .map { peak in
                // A steep curve's end can't be computed any closer to the axis than this.
                let precision = (peak.isAtDomainEdge ? 1e-7 : 1e-12) * span
                let value = peak.value.zeroed(below: precision)
                return SearchPoint(
                    CGPoint(input: peak.input, value: value, along: expression.inputAxis),
                    note: peak.isHole ? Self.holeNote : peak.isFlat ? Self.flatNote : nil
                )
            }
    }

    private func direction(of extremum: Extremum, along axis: MathExpression.Axis) -> String {
        switch (axis, extremum) {
        case (.horizontal, .maximum): "higher"
        case (.horizontal, .minimum): "lower"
        case (.vertical, .maximum): "further right"
        case (.vertical, .minimum): "further left"
        }
    }

    /// How far most values in a range are apart. Leaves out the outer ones, as poles would make
    /// the span meaningless.
    static func typicalSpan(
        of function: (Double) -> Double, in range: ClosedRange<Double>
    ) -> Double {
        let count = 500
        let step = (range.upperBound - range.lowerBound) / Double(count)
        let values = (0..<count)
            .map { function(range.lowerBound + (Double($0) + 0.3819) * step) }
            .filter(\.isFinite)
            .sorted()
        guard !values.isEmpty else { return 1 }
        let span = values[values.count * 9 / 10] - values[values.count / 10]
        let size = abs(values[values.count / 2])
        return span > 1e-9 * size ? span : max(size, 1e-9)
    }

    /// Looks beyond the view as well. A sideways curve can have several.
    func yIntercepts(of expression: MathExpression) -> SearchOutcome {
        guard expression.inputAxis == .vertical else {
            let value = expression.value(at: 0)
            guard value.isFinite else {
                return SearchOutcome(message: "No Y intercept. Undefined at x = 0")
            }
            return SearchOutcome(points: [SearchPoint(x: 0, y: value)])
        }

        let visible = visibleRange(along: .vertical)
        for factor in [10.0, 1000] {
            let margin = visibleSpan(along: .vertical) * (factor - 1) / 2
            let scanner = FunctionScanner(
                range: visible.expanded(by: margin),
                sampleCount: 10 * sampleCount(along: .vertical),
                span: visibleSpan(along: .horizontal),
                function: expression.value(at:)
            )
            if scanner.isZeroEverywhere {
                return SearchOutcome(message: "This curve runs along the Y axis")
            }
            let zeros = scanner.zeros()
            if !zeros.isEmpty {
                return SearchOutcome(points: zeros.map {
                    SearchPoint(x: 0, y: $0.input, note: $0.isHole ? Self.holeNote : nil)
                })
            }
        }
        return SearchOutcome(message: "No Y intercept found")
    }

    /// Where two curves cross or touch in view, from left to right.
    func intersections(of first: MathExpression, and second: MathExpression) -> SearchOutcome {
        var scanners: [FunctionScanner] = []
        var points: [SearchPoint] = []
        var visibleCounts: [Int] = []
        /// Scans along the input of `curve` for zeros of `difference`.
        func scan(
            _ curve: MathExpression, magnitude: @escaping (Double) -> Double,
            spanAxis: MathExpression.Axis, difference: @escaping (Double) -> Double
        ) {
            let scanner = FunctionScanner(
                range: visibleRange(along: curve.inputAxis),
                sampleCount: sampleCount(along: curve.inputAxis),
                span: visibleSpan(along: spanAxis),
                magnitude: magnitude, function: difference
            )
            scanners.append(scanner)
            let found = scanner.zeros().map { zero in
                // Next to a hole, the value is as good as in it.
                let value = curve.value(at: zero.input)
                let nearby = curve.value(at: zero.input + 1e-6 * scanner.step)
                let place = (value.isFinite ? value : nearby)
                    .zeroed(below: 1e-12 * visibleSpan(along: curve.inputAxis.other))
                return SearchPoint(
                    CGPoint(input: zero.input, value: place, along: curve.inputAxis),
                    note: zero.isHole ? Self.holeNote : nil
                )
            }.filter(isInView)
            points += found
            visibleCounts.append(found.count)
        }

        let isSame: Bool
        if first.inputAxis == second.inputAxis {
            scan(
                first, magnitude: { max(abs(first.value(at: $0)), abs(second.value(at: $0))) },
                spanAxis: first.inputAxis.other,
                difference: { first.value(at: $0) - second.value(at: $0) }
            )
            let isDefinedAlike = scanners[0].runs.count == 1
                && !scanners[0].runs[0].startsAtDomainEdge && !scanners[0].runs[0].endsAtDomainEdge
                || definedInputsMatch(first, second)
            isSame = scanners[0].isZeroEverywhere && isDefinedAlike
        } else {
            // Following one curve, the other leads back to the same input where they meet.
            // Either direction can miss crossings where the curve it follows is steep.
            for (curve, other) in [(first, second), (second, first)] {
                scan(
                    curve, magnitude: { max(abs($0), abs(curve.value(at: $0))) },
                    spanAxis: curve.inputAxis,
                    difference: { other.value(at: curve.value(at: $0)) - $0 }
                )
            }
            isSame = scanners.allSatisfy(\.isZeroEverywhere)
        }
        if isSame { return SearchOutcome(message: Self.sameCurves) }

        let tolerance = 0.01 / viewport.scale
        let distinct = points
            .sorted { ($0.x, $0.y) < ($1.x, $1.y) }
            .reduce(into: [SearchPoint]()) { result, point in
                // Only the last few can be that close.
                let isKnown = scanners.count > 1 && result.reversed()
                    .prefix { point.x - $0.x < tolerance }
                    .contains { abs($0.y - point.y) < tolerance }
                if !isKnown { result.append(point) }
            }
        // Following either curve is enough, if that finds everything.
        let isRapid = zip(scanners, visibleCounts).allSatisfy { scanner, count in
            count < visibleCounts.max()! || missesZeros(scanner, foundAny: count > 0)
        }
        if isRapid { return SearchOutcome(points: distinct, message: Self.rapidCrossings) }
        if scanners.contains(where: { !$0.zeroStretches.isEmpty }) {
            return SearchOutcome(points: distinct, message: Self.partialOverlap)
        }
        return .intersections(at: distinct)
    }

    /// Whether a function oscillates too rapidly to find all of its zeros.
    private func missesZeros(_ scanner: FunctionScanner, foundAny: Bool) -> Bool {
        let turns = scanner.hiddenTurns()
        let crossingCount = turns.count { $0.lowest.value <= 0 && $0.highest.value >= 0 }
        // Zeros next to a pole are hard to spot. It takes a wave that never comes close to zero to
        // rule them out.
        let isRapidEverywhere = turns.count * 5 > scanner.runs.map(\.samples.count).reduce(0, +)
        return crossingCount >= 3 || isRapidEverywhere && (foundAny || crossingCount > 0)
    }

    // MARK: Helpers

    private func definedInputsMatch(_ first: MathExpression, _ second: MathExpression) -> Bool {
        let range = visibleRange(along: first.inputAxis)
        let count = sampleCount(along: first.inputAxis)
        return (0..<count).allSatisfy { index in
            let input = range.value(at: (Double(index) + 0.3819) / Double(count))
            return first.value(at: input).isFinite == second.value(at: input).isFinite
        }
    }

    func isInView(_ point: SearchPoint) -> Bool {
        isInView(point.x, along: .horizontal) && isInView(point.y, along: .vertical)
    }

    private func visibleSpan(along axis: MathExpression.Axis) -> Double {
        size.length(along: axis) / viewport.scale
    }

    private func visibleRange(along axis: MathExpression.Axis) -> ClosedRange<Double> {
        viewport.visibleRange(along: axis, in: size)
    }

    func sampleCount(along axis: MathExpression.Axis) -> Int {
        max(1, Int((size.length(along: axis) * Self.samplesPerPoint).rounded(.up)))
    }

    /// Allows for half a screen point, so results on the very edge aren't lost to rounding.
    private func isInView(_ coordinate: Double, along axis: MathExpression.Axis) -> Bool {
        visibleRange(along: axis).expanded(by: 0.5 / viewport.scale).contains(coordinate)
    }

    /// With as many decimals as the zoom level makes meaningful, and at least six.
    func formatted(_ value: Double) -> String { Self.formatted(value, scale: viewport.scale) }

    /// - Parameter scale: Screen points per math unit.
    static func formatted(_ value: Double, scale: Double) -> String {
        let decimals = max(6, Int(ceil(log10(scale))) + 4)
        let size = abs(value)
        if size >= 1e12 || (size > 1e-12 && size < 0.5 * pow(10, -Double(decimals))) {
            return String(format: "%.6g", value).replacing("-", with: "−")
        }
        let text = String(size, maximumDecimals: decimals)
        return value < 0 && text != "0" ? "−" + text : text
    }
}
