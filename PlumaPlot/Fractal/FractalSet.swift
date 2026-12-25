//
//  FractalSet.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation

nonisolated struct Complex: Equatable {
    var re: Double
    var im: Double
}

/// The points that stay near the origin when repeating z² + c. For the Mandelbrot set, the point is
/// c. For a Julia set it is where z starts, and c is the same everywhere.
nonisolated enum FractalSet: Equatable {
    case mandelbrot
    case julia(c: Complex)

    /// From points for a set that is a speck, to the last zoom at which Double still tells
    /// neighboring pixels apart.
    static let scaleRange = 20...2.5e14

    /// The part of the plane it is in, with some space around it.
    private var bounds: CGRect {
        switch self {
        case .mandelbrot: CGRect(x: -2.25, y: -1.3, width: 3, height: 2.6)
        case .julia: CGRect(x: -2, y: -1.5, width: 4, height: 3)
        }
    }

    /// Shows the whole set.
    func home(in size: CGSize) -> GraphViewport {
        GraphViewport(fitting: bounds, in: size, scaleRange: Self.scaleRange)
    }

    /// How many steps it takes a point to get far away, with a fraction so that colors blend.
    /// `nil` if it doesn't, and so counts as inside.
    func escapeTime(x: Double, y: Double, steps: Int) -> Double? {
        let cRe: Double, cIm: Double
        switch self {
        case .mandelbrot:
            if Self.isInLargestParts(x: x, y: y) { return nil }
            (cRe, cIm) = (x, y)
        case .julia(let c):
            (cRe, cIm) = (c.re, c.im)
        }

        var re = x, im = y
        // Most points inside end up in a cycle, which is found by coming back to an earlier value.
        var earlierRe = re, earlierIm = im
        var nextCheckpoint = 8
        var step = 0
        while step < steps {
            let reSquared = re * re, imSquared = im * im
            let distanceSquared = reSquared + imSquared
            // 256 squared. Farther than needed to be sure, but the colors blend better.
            if distanceSquared > 65536 {
                guard distanceSquared.isFinite else { return Double(step) }
                return max(0, Double(step) + 1 - log2(log2(distanceSquared) / 16))
            }
            im = 2 * re * im + cIm
            re = reSquared - imSquared + cRe
            if re == earlierRe && im == earlierIm { return nil }
            if step == nextCheckpoint {
                (earlierRe, earlierIm) = (re, im)
                nextCheckpoint *= 2
            }
            step += 1
        }
        return nil
    }

    /// The heart and the circle next to it, which would take the most steps of all.
    private static func isInLargestParts(x: Double, y: Double) -> Bool {
        let ySquared = y * y
        if (x + 1) * (x + 1) + ySquared <= 0.0625 { return true }
        let q = (x - 0.25) * (x - 0.25) + ySquared
        // Huge values would make both sides infinite, and so equal.
        guard q < 4 else { return false }
        return q * (q + (x - 0.25)) <= 0.25 * ySquared
    }
}
