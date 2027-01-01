//
//  FractalSet.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation

nonisolated struct Complex: Hashable {
    var re: Double
    var im: Double

    static let zero = Complex(re: 0, im: 0)
}

nonisolated extension Complex {
    init(_ point: CGPoint) { self.init(re: point.x, im: point.y) }

    var point: CGPoint { CGPoint(x: re, y: im) }

    /// Nil unless there are two, as it is in files and settings.
    init?(_ numbers: [Double]?) {
        guard let numbers, numbers.count == 2, numbers.allSatisfy(\.isFinite) else { return nil }
        self.init(re: numbers[0], im: numbers[1])
    }

    var numbers: [Double] { [re, im] }
}

/// What is repeated, and from where.
nonisolated struct FractalRule: Equatable, Sendable {
    /// Missing for z² + c, which has code of its own.
    let program: FractalProgram?
    /// Where z starts in the set of all c.
    let start: Complex
    /// The part of the plane that the set of all c is in, with some space around it.
    let bounds: CGRect

    static let classic = FractalRule(
        program: nil, start: .zero, bounds: CGRect(x: -2.25, y: -1.3, width: 3, height: 2.6)
    )
}

/// How a point ends up outside of a set.
nonisolated struct FractalEscape: Equatable {
    /// How many steps it takes, with a fraction so that colors blend.
    let time: Double
    /// If points settle instead of getting away, the direction of where it does, from 0 to 1.
    var turn = 0.0
}

/// The points that stay near the origin when repeating a formula such as z² + c. For the Mandelbrot
/// set and others like it, the point is c. For a Julia set it is where z starts, and c is the same
/// everywhere.
nonisolated struct FractalSet: Equatable, Sendable {
    var rule = FractalRule.classic
    /// Missing for the set of all c.
    var c: Complex?

    static let mandelbrot = FractalSet()

    static func julia(_ rule: FractalRule = .classic, c: Complex) -> FractalSet {
        FractalSet(rule: rule, c: c)
    }

    /// From points for a set that is a speck, to the last zoom at which Double still tells
    /// neighboring pixels apart.
    static let scaleRange = 20...2.5e14

    /// What the points of the plane are.
    var variableName: String { c == nil ? "c" : "z" }

    /// The part of the plane it is in, with some space around it.
    var bounds: CGRect {
        c == nil ? rule.bounds : CGRect(x: -2, y: -1.5, width: 4, height: 3)
    }

    /// Shows the whole set.
    func home(in size: CGSize) -> GraphViewport {
        GraphViewport(fitting: bounds, in: size, scaleRange: Self.scaleRange)
    }

    /// How long it takes a point to get far away, or to settle if none do get away. `nil` if it does
    /// neither, and so counts as inside.
    func escapeTime(x: Double, y: Double, steps: Int) -> Double? {
        escape(x: x, y: y, steps: steps)?.time
    }

    /// The same, with all that its color depends on.
    func escape(x: Double, y: Double, steps: Int) -> FractalEscape? {
        let point = Complex(re: x, im: y)
        if let program = rule.program {
            // For z² + c, z starts with c too, as that is what comes after 0.
            let start = c == nil ? program.value(z: rule.start, c: point) : point
            return program.escape(from: start, c: c ?? point, steps: steps)
        }
        if c == nil, Self.isInLargestParts(x: x, y: y) { return nil }
        let cRe = c?.re ?? x, cIm = c?.im ?? y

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
                guard distanceSquared.isFinite else { return FractalEscape(time: Double(step)) }
                return FractalEscape(
                    time: max(0, Double(step) + 1 - log2(log2(distanceSquared) / 16))
                )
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
