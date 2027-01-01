//
//  JuliaPlaceFinder.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation

/// Looks for parts of a Julia set that are worth a look, one for each zoom. Every point c has a set of its
/// own, so they can't all be picked by hand.
nonisolated struct JuliaPlaceFinder {
    /// How many times wider the whole set's view is.
    static let zooms = [5.0, 20, 100, 500, 2500]
    /// Of the view of the whole set.
    private static let wholeWidth = 4.0
    /// How often to follow the edge inwards for each zoom, from another point, unless one is good.
    private static let tryCount = 8
    /// Of points in a rough picture.
    private static let columnCount = 24
    /// Between the middles of two places.
    private static let minDistance = 0.25
    /// Below this, a place is mostly a smooth edge, or noise.
    private static let minRating = 0.35
    /// Not worth looking for a better one.
    private static let goodRating = 0.7

    let set: FractalSet

    /// The same ones each time for a set. Without the whole set, and empty if the task is cancelled.
    @concurrent static func places(in set: FractalSet) async -> [FractalPlace] {
        let finder = JuliaPlaceFinder(set: set)
        let edge = finder.sample(.zero, width: wholeWidth, columns: 128).edge
        guard !edge.isEmpty else { return [] }
        var parts: [FractalPlace.Part] = []
        var missCount = 0
        // A smooth set won't have more to see further in.
        for zoom in zooms where missCount < 2 {
            if let part = finder.bestPart(width: wholeWidth / zoom, from: edge, besides: parts) {
                parts.append(part)
            } else {
                missCount += 1
            }
        }
        guard !Task.isCancelled else { return [] }
        return parts.map { part in
            let zoom = "\(Int((wholeWidth / part.width).rounded()).formatted())×"
            return FractalPlace(
                name: zoom, set: set, part: part, explanation: "Detail at \(zoom) zoom"
            )
        }
    }

    private struct Candidate {
        let center: Complex
        let rating: Double
    }

    private func bestPart(
        width: Double, from edge: [Complex], besides others: [FractalPlace.Part]
    ) -> FractalPlace.Part? {
        // Not random, so that the places are the same next time.
        var generator = SeededGenerator(state: UInt64(1 / width))
        var best: Candidate?
        for _ in 0..<Self.tryCount where (best?.rating ?? 0) < Self.goodRating {
            guard !Task.isCancelled else { return nil }
            let found = follow(edge, to: width, besides: others, using: &generator)
            if let found, found.rating > best?.rating ?? 0 { best = found }
        }
        guard let best, best.rating >= Self.minRating else { return nil }
        return FractalPlace.Part(center: best.center, width: width)
    }

    /// Goes to a point of the edge, and from there to one of the edge in a smaller part around it.
    private func follow(
        _ edge: [Complex], to width: Double, besides others: [FractalPlace.Part],
        using generator: inout SeededGenerator
    ) -> Candidate? {
        guard var center = edge.randomElement(using: &generator) else { return nil }
        var partWidth = Self.wholeWidth / 8
        while partWidth > width * 1.01 {
            guard !Task.isCancelled else { return nil }
            let edge = sample(center, width: 0.8 * partWidth, columns: Self.columnCount).edge
            guard let next = edge.randomElement(using: &generator) else { return nil }
            center = next
            partWidth = max(width, partWidth / 6)
        }
        // With the edge in the middle, or else to a side of it.
        var best: Candidate?
        for shift in [0, -0.3, 0.3] where (best?.rating ?? 0) < Self.goodRating {
            let shifted = Complex(re: center.re + shift * width, im: center.im + shift / 2 * width)
            // Many sets look the same when turned around by half.
            let points = [shifted.point, CGPoint(x: -shifted.re, y: -shifted.im)]
            let isNew = others.allSatisfy { other in
                points.allSatisfy { $0.distance(to: other.center.point) >= Self.minDistance }
            }
            guard isNew, !Task.isCancelled else { continue }
            let rating = sample(shifted, width: width, columns: Self.columnCount).rating
            if rating > best?.rating ?? 0 { best = Candidate(center: shifted, rating: rating) }
        }
        return best
    }

    private func sample(_ center: Complex, width: Double, columns: Int) -> Sample {
        let rows = columns * 3 / 4
        let steps = Int(FractalExplorer.usualSteps(atZoom: Self.wholeWidth / width))
        let points = (0..<rows * columns).map { index in
            Complex(
                re: center.re + ((Double(index % columns) + 0.5) / Double(columns) - 0.5) * width,
                im: center.im - ((Double(index / columns) + 0.5) / Double(rows) - 0.5) * width * 0.75
            )
        }
        return Sample(
            columns: columns, rows: rows, points: points,
            times: points.map { set.escapeTime(x: $0.re, y: $0.im, steps: steps) }
        )
    }

    /// A rough picture.
    private struct Sample {
        let columns: Int
        let rows: Int
        let points: [Complex]
        /// How long each point takes to escape, or missing inside.
        let times: [Double?]

        /// The points closest to the set: next to the inside, or taking longer than all around them.
        var edge: [Complex] {
            (columns..<(rows - 1) * columns).compactMap { index in
                guard (1..<columns - 1).contains(index % columns), let time = times[index] else {
                    return nil
                }
                let neighbors = [index - 1, index + 1, index - columns, index + columns].map { times[$0] }
                let isEdge = neighbors.contains { $0 == nil } || neighbors.allSatisfy { $0! <= time }
                return isEdge ? points[index] : nil
            }
        }

        /// From 0 to 1. High for many different colors in shapes that can be made out, rather than one
        /// smooth edge, or noise.
        var rating: Double {
            // About as colors change. Points inside are apart from all others.
            let tones = times.map { $0.map { log2($0 + 2) } ?? 0 }
            let outside = tones.filter { $0 > 0 }.sorted()
            guard outside.count > tones.count / 4 else { return 0 }
            let low = outside[outside.count / 50], span = outside[outside.count * 49 / 50] - low
            guard span > 0.05 else { return 0 }

            var counts = Array(repeating: 0, count: 16)
            for tone in outside { counts[Int(((tone - low) / span * 16).clamped(to: 0...15))] += 1 }
            let variety = -counts.filter { $0 > 0 }.map { count in
                let share = Double(count) / Double(outside.count)
                return share * log2(share)
            }.reduce(0, +) / 4

            var difference = 0.0
            for row in 0..<rows - 1 {
                for column in 0..<columns - 1 {
                    let index = row * columns + column
                    for neighbor in [index + 1, index + columns] {
                        difference += min(1, abs(tones[index] - tones[neighbor]) / span)
                    }
                }
            }
            // Between points that are a hundredth of the width apart, whatever the size of the sample.
            let roughness = difference / Double(2 * (rows - 1) * (columns - 1)) * Double(columns) / 100
            let shapes = exp(-pow((roughness - 0.045) / 0.029, 2))

            let inside = 1 - Double(outside.count) / Double(tones.count)
            return variety * shapes * (1 - 3 * (inside - 0.45)).clamped(to: 0...1) * min(1, span)
        }
    }
}

/// Gives the same numbers for the same state at the start (SplitMix64).
nonisolated struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
