//
//  LineFit.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation

/// The line with the least squared vertical distances to some points.
nonisolated struct LineFit: Equatable, Sendable {
    let slope: Double
    let intercept: Double
    /// R², which is 1 if all points are on the line. Missing if they all have the same y.
    let determination: Double?

    /// Nothing without two different x values.
    init?(points: [CGPoint]) {
        guard points.count > 1 else { return nil }
        let count = Double(points.count)
        let meanX = points.reduce(0) { $0 + $1.x / count }
        let meanY = points.reduce(0) { $0 + $1.y / count }
        var (xx, xy, yy) = (0.0, 0.0, 0.0)
        for point in points {
            let (x, y) = (point.x - meanX, point.y - meanY)
            xx += x * x
            xy += x * y
            yy += y * y
        }
        // What is left of equal numbers because of rounding.
        func isSpread(_ squares: Double, around mean: Double) -> Bool {
            squares > count * pow(1e-14 * mean, 2)
        }
        guard xx.isFinite, yy.isFinite, xy.isFinite, isSpread(xx, around: meanX) else { return nil }

        let isLevel = !isSpread(yy, around: meanY) || abs(xy) <= 1e-13 * sqrt(xx) * sqrt(yy)
        slope = isLevel ? 0 : xy / xx
        let offset = slope * meanX
        let intercept = meanY - offset
        self.intercept = abs(intercept) <= 1e-13 * max(abs(meanY), abs(offset)) ? 0 : intercept
        determination = isSpread(yy, around: meanY) ? min(1, xy / xx * xy / yy) : nil
    }

    /// Such as `y = 2.5x + 1`, with up to six digits per number.
    var text: String {
        let slopeText = Self.text(abs(slope)), interceptText = Self.text(abs(intercept))
        guard slope != 0 else { return "y = \(intercept < 0 ? "-" : "")\(interceptText)" }
        let factor = slopeText == "1" ? "" : slopeText.contains("^") ? slopeText + "*" : slopeText
        let line = "y = \(slope < 0 ? "-" : "")\(factor)x"
        return intercept == 0 ? line : "\(line) \(intercept < 0 ? "-" : "+") \(interceptText)"
    }

    private static func text(_ value: Double) -> String {
        let parts = String(format: "%.6g", value).split(separator: "e")
        guard parts.count == 2, let exponent = Int(parts[1]) else { return String(parts[0]) }
        return "\(parts[0])*10^\(exponent < 0 ? "(\(exponent))" : "\(exponent)")"
    }

    var determinationText: String? {
        guard let determination else { return nil }
        // Only 1 if the points really are on the line.
        guard determination < 0.99995 || 1 - determination < 1e-12 else { return "R² > 0.9999" }
        var text = String(format: "%.4f", determination)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return "R² = \(text)"
    }
}
