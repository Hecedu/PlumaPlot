//
//  SurfacePeakFinder.swift
//  PlumaPlot
//

import Foundation
import simd

/// Finds the highest places of a function of two variables, by sampling it on a grid and then climbing
/// from there. Like `FunctionScanner` for one variable.
nonisolated struct SurfacePeakFinder {
    typealias Place = SIMD2<Double>
    typealias Height = @Sendable (Place) -> Double

    struct Peak {
        var place: Place
        var height: Double
        /// The function has a gap in this very place.
        var isHole = false
        /// Others next to it are just as high, such as along a ridge.
        var isFlat = false
        /// The function stops being defined here.
        var isAtDomainEdge = false
        /// Right next to a pole or jump, so the function gets this far without having a peak.
        var isAtBreak = false
    }

    struct Sample {
        let place: Place
        /// Not a number where it is undefined.
        let height: Double
    }

    private static let cellCount = 160
    /// The most places to climb from.
    private static let maximumClimbCount = 300
    /// How far apart two places on the same ridge can be, in cells.
    private static let ridgeGap = 20.0

    private let low: Place
    private let high: Place
    private let isClosed: Bool
    /// The size of a cell.
    private let step: Place
    /// How far values spread. Tolerances are relative to it.
    private let span: Double
    private let height: Height
    /// How many samples there are in each direction.
    private let count: Int
    /// Row by row.
    let samples: [Sample]

    /// - Parameters:
    ///   - isClosed: Whether the function ends with the ranges, so that their ends can be peaks.
    ///     Otherwise it is assumed to go on.
    ///   - heights: The same function for each core to use, see `concurrentMap`.
    init(
        first: ClosedRange<Double>, second: ClosedRange<Double>, isClosed: Bool, span: Double,
        heights: [Height]
    ) {
        let low = Place(first.lowerBound, second.lowerBound)
        let high = Place(first.upperBound, second.upperBound)
        let cellCount = Self.cellCount, step = (high - low) / Double(cellCount)
        // The odd offset avoids round numbers, where functions tend to have their gaps. Starts and ends
        // outside of the ranges, or right at their ends if those count.
        let count = isClosed ? cellCount + 1 : cellCount + 3
        func coordinate(_ index: Int, _ axis: Int) -> Double {
            guard isClosed else { return low[axis] + (Double(index) - 0.6181) * step[axis] }
            return index == cellCount ? high[axis] : low[axis] + Double(index) * step[axis]
        }
        let columns = (0..<count).map { coordinate($0, 0) }, rows = (0..<count).map { coordinate($0, 1) }
        samples = concurrentMap(count: count, workers: heights) { height, row in
            columns.map { column in
                let place = Place(column, rows[row]), height = height(place)
                return Sample(place: place, height: height.isFinite ? height : .nan)
            }
        }.flatMap(\.self)
        self.low = low
        self.high = high
        self.isClosed = isClosed
        self.step = step
        self.span = span
        self.count = count
        let original = heights[0]
        height = { place in
            if isClosed, place.x < low.x || place.y < low.y || place.x > high.x || place.y > high.y {
                return .nan
            }
            let height = original(place)
            return height.isFinite ? height : .nan
        }
    }

    // MARK: All of it

    /// How far most values are apart.
    var typicalSpread: Double {
        let heights = samples.map(\.height).filter { !$0.isNaN }.sorted()
        guard !heights.isEmpty else { return 0 }
        return heights[heights.count * 9 / 10] - heights[heights.count / 10]
    }

    /// Whether it has the same value everywhere.
    var isConstant: Bool {
        guard let first = samples.first?.height, !first.isNaN else { return false }
        let noise = noise(at: first)
        return samples.allSatisfy { abs($0.height - first) <= noise } && probes().allSatisfy {
            abs($0.height - first) <= noise
        }
    }

    /// Whether it goes up and down between the samples, so that peaks may be missing.
    func isRapid() -> Bool {
        let margin = 0.1 * typicalSpread
        guard margin > 0 else { return false }
        let probes = probes()
        let surprises = probes.count { $0.height > $0.highest + margin || $0.height < $0.lowest - margin }
        return surprises * 20 > probes.count
    }

    /// Heights inside of some cells, and those at their corners.
    private func probes() -> [(height: Double, lowest: Double, highest: Double)] {
        // A prime number, so they are all over the place.
        stride(from: 0, to: (count - 1) * (count - 1), by: 13).compactMap { index in
            let (row, column) = (index / (count - 1), index % (count - 1))
            let shift = (Double(index) * 0.618034).truncatingRemainder(dividingBy: 1)
            let corner = row * count + column
            let corners = [corner, corner + 1, corner + count, corner + count + 1].map { samples[$0].height }
            let height = self.height(samples[corner].place + step * Place(0.2 + 0.6 * shift, 0.8 - 0.6 * shift))
            guard !height.isNaN, !corners.contains(where: \.isNaN) else { return nil }
            return (height, corners.min()!, corners.max()!)
        }
    }

    // MARK: Peaks

    /// Those that could be the highest, in no particular order.
    ///
    /// - Parameter limit: Higher ones are of no interest.
    func peaks(upTo limit: Double) -> [Peak] {
        let candidates = candidates(upTo: limit)
        guard let best = candidates.map(\.height).max() else { return [] }
        return candidates.filter { $0.height + $0.reach >= best }
            .sorted { $0.height > $1.height }
            .prefix(Self.maximumClimbCount)
            .compactMap { climb(from: $0.place, height: $0.height) }
    }

    private struct Candidate {
        let place: Place
        let height: Double
        /// How much higher it may get before the next sample.
        let reach: Double
    }

    /// Samples without a higher one next to them. Of several with the same height, the one closest to the
    /// origin.
    private func candidates(upTo limit: Double) -> [Candidate] {
        var isKnown = [Bool](repeating: false, count: samples.count)
        var candidates: [Candidate] = []
        func neighbors(of index: Int) -> [Int] {
            let (row, column) = (index / count, index % count)
            var result: [Int] = []
            for y in max(row - 1, 0)...min(row + 1, count - 1) {
                for x in max(column - 1, 0)...min(column + 1, count - 1) where y != row || x != column {
                    result.append(y * count + x)
                }
            }
            return result
        }
        for start in samples.indices where !isKnown[start] {
            let height = samples[start].height
            guard !height.isNaN, height <= limit else { continue }
            let noise = noise(at: height)
            var members = [start], next = 0, isPeak = true, isInside = isClosed, lowest = height
            isKnown[start] = true
            while next < members.count {
                let index = members[next]
                next += 1
                let (row, column) = (index / count, index % count)
                if (1..<count - 1).contains(row), (1..<count - 1).contains(column) { isInside = true }
                for neighbor in neighbors(of: index) {
                    let other = samples[neighbor].height
                    if other.isNaN {
                        lowest = -.infinity
                    } else if other > height + noise {
                        isPeak = false
                    } else if other < height - noise {
                        lowest = min(lowest, other)
                    } else if !isKnown[neighbor] {
                        isKnown[neighbor] = true
                        members.append(neighbor)
                    }
                }
                // Most samples are on a slope.
                if !isPeak, members.count == 1 { break }
            }
            guard isPeak, isInside else { continue }
            let place = members.map { samples[$0].place }.min { length_squared($0) < length_squared($1) }!
            candidates.append(Candidate(place: place, height: height, reach: height - lowest))
        }
        return candidates
    }

    /// Differences up to this size are rounding errors.
    private func noise(at height: Double) -> Double { 1e-14 * max(abs(height), 0.1 * span) }

    private func climb(from start: Place, height startHeight: Double) -> Peak? {
        var place = start, best = startHeight
        var size = 1.0, angle = 0.0, tries = 0
        while size > 1e-10, tries < 400 {
            tries += 1
            var isHigher = false
            for index in 0..<8 {
                let direction = angle + Double(index) * .pi / 4
                var other = place + size * step * Place(cos(direction), sin(direction))
                if isClosed { other = simd_clamp(other, low, high) }
                let height = self.height(other)
                if height > best { (place, best, isHigher) = (other, height, true) }
            }
            // In other directions each time, to get along narrow ridges.
            angle += 2.399963
            if !isHigher { size /= 2 }
            // Belongs to another peak, or goes on outside.
            if abs((place - start) / step).max() > 3 { return nil }
        }
        var peak = Peak(place: place, height: best)
        polish(&peak)
        peak.isFlat = isFlat(peak)
        let isRound = roundPlace(of: &peak)
        let nearby = ring(around: peak.place, radius: 1e-6)
        peak.isAtDomainEdge = ring(around: peak.place, radius: 1e-3).contains(where: \.isNaN)
        // A round place has this very height, however low it is next to it.
        peak.isAtBreak = !isRound && nearby.contains { abs($0 - peak.height) > 1e-3 * span }
        return peak
    }

    private func ring(around place: Place, radius: Double) -> [Double] {
        (0..<8).map { index in
            let angle = (Double(index) + 0.5) * .pi / 4
            return height(place + radius * step * Place(cos(angle), sin(angle)))
        }
    }

    /// Finds the place more precisely than comparing heights can, as they hardly differ around a peak.
    private func polish(_ peak: inout Peak) {
        let size = 1e-3
        func value(_ x: Double, _ y: Double) -> Double { self.height(peak.place + size * step * Place(x, y)) }
        let middle = peak.height
        let (right, left, up, down) = (value(1, 0), value(-1, 0), value(0, 1), value(0, -1))
        let slope = Place(right - left, up - down) / 2
        let (xx, yy) = (right + left - 2 * middle, up + down - 2 * middle)
        let xy = (value(1, 1) + value(-1, -1) - value(1, -1) - value(-1, 1)) / 4
        let determinant = xx * yy - xy * xy
        guard determinant.isFinite, determinant > 1e-4 * xx * xx, determinant > 1e-4 * yy * yy else { return }
        let change = -Place(yy * slope.x - xy * slope.y, xx * slope.y - xy * slope.x) / determinant
        guard abs(change).max() < 0.1 else { return }
        let place = peak.place + size * step * change, height = self.height(place)
        if height >= middle - noise(at: middle) { (peak.place, peak.height) = (place, max(height, middle)) }
    }

    /// Whether there is another place around it that is as high.
    private func isFlat(_ peak: Peak) -> Bool {
        func drop(_ angle: Double) -> Double {
            let height = self.height(peak.place + 0.3 * step * Place(cos(angle), sin(angle)))
            return height.isNaN ? .infinity : peak.height - height
        }
        let count = 48, width = 2 * Double.pi / Double(count)
        let drops = (0..<count).map { drop(Double($0) * width) }
        guard let largest = drops.filter(\.isFinite).max() else { return false }
        guard largest > 10 * noise(at: peak.height) else { return true }
        // The edge of where it is defined can't be followed as well.
        let tolerance = (drops.contains(.infinity) ? 1e-2 : 1e-7) * largest
        return drops.indices.sorted { drops[$0] < drops[$1] }.prefix(4).contains { index in
            var (lower, upper) = (Double(index - 1) * width, Double(index + 1) * width)
            var lowest = drops[index]
            for _ in 0..<60 where lowest > tolerance {
                let (first, second) = (lower + 0.381966 * (upper - lower), upper - 0.381966 * (upper - lower))
                let (firstDrop, secondDrop) = (drop(first), drop(second))
                lowest = min(lowest, firstDrop, secondDrop)
                if firstDrop < secondDrop { upper = second } else { lower = first }
            }
            return lowest <= tolerance
        }
    }

    /// Prefers round numbers that are as high. Returns whether it found some.
    private func roundPlace(of peak: inout Peak) -> Bool {
        // Only heights decide, as they can hardly differ over some distance.
        let reach = peak.isFlat ? 1.0 : 0.1
        func roundNumbers(along axis: Int) -> [Double] {
            let largest = Int(log10(step[axis]).rounded(.up)) + 1
            // Next to a pole, any number would do if it was precise enough.
            return (0..<8).map { peak.place[axis].rounded(toPowerOfTen: Double(largest - $0)) }
                .filter { abs($0 - peak.place[axis]) <= reach * step[axis] }
        }
        // A gap can only be in both numbers at once.
        if let x = roundNumbers(along: 0).first, let y = roundNumbers(along: 1).first,
           height(Place(x, y)).isNaN {
            let place = Place(x, y), nearby = ring(around: place, radius: 1e-5)
            if nearby.allSatisfy({ abs($0 - peak.height) < 1e-6 * span }) {
                peak.place = place
                peak.height = max(peak.height, nearby.max()!)
                peak.isHole = true
                return true
            }
        }
        var isRound = true
        for axis in 0..<2 {
            let number = roundNumbers(along: axis).first { number in
                var place = peak.place
                place[axis] = number
                return height(place) >= peak.height - noise(at: peak.height)
            }
            guard let number else {
                isRound = false
                continue
            }
            peak.place[axis] = number
            peak.height = max(peak.height, height(peak.place))
        }
        return isRound
    }

    // MARK: Choosing

    /// The highest ones, with only one of each ridge.
    func highest(of peaks: [Peak]) -> [Peak] {
        guard let best = peaks.map(\.height).max() else { return [] }
        var left = peaks.filter { $0.height >= best - ($0.isAtDomainEdge ? 1e-6 : 1e-9) * span }
            .sorted { length_squared($0.place) < length_squared($1.place) }
        var result: [Peak] = []
        while !left.isEmpty {
            let first = left.removeFirst()
            result.append(first)
            var ridge = [first]
            while let member = ridge.popLast() {
                left.removeAll { other in
                    let distance = abs((other.place - member.place) / step).max()
                    let isSame = distance < (member.isFlat && other.isFlat ? Self.ridgeGap : 1e-2)
                    if isSame { ridge.append(other) }
                    return isSame
                }
            }
        }
        return result.sorted { ($0.place.x, $0.place.y) < ($1.place.x, $1.place.y) }
    }

    /// Whether a sample is so close to the end of a range that it may go on outside.
    func isAtEdge(_ sample: Sample) -> Bool {
        min((sample.place - low) / step, (high - sample.place) / step).min() < 1.5
    }

    func contains(_ place: Place) -> Bool {
        min((place - low) / step, (high - place) / step).min() > -1e-6
    }
}
