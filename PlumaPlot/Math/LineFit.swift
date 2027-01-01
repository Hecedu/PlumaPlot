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
    /// 1 if all points are on the line. Missing if they all have the same y.
    let rSquared: Double?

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
        rSquared = isSpread(yy, around: meanY) ? min(1, xy / xx * xy / yy) : nil
    }

    /// Such as `y = 2.5x + 1`, with up to six digits per number.
    var text: String { "y = " + Self.sum(of: [(slope, "x"), (intercept, "")]) }

    /// - Parameter terms: Those of zero are left out. One without a variable is just the number.
    static func sum(of terms: [(factor: Double, variable: String)]) -> String {
        var text = ""
        for (factor, variable) in terms where factor != 0 {
            let number = numberText(abs(factor))
            text += factor < 0 ? (text.isEmpty ? "-" : " - ") : (text.isEmpty ? "" : " + ")
            let coefficient = number == "1" ? "" : number.contains("^") ? number + "*" : number
            text += variable.isEmpty ? number : coefficient + variable
        }
        return text.isEmpty ? "0" : text
    }

    private static func numberText(_ value: Double) -> String {
        let parts = String(format: "%.6g", value).split(separator: "e")
        guard parts.count == 2, let exponent = Int(parts[1]) else { return String(parts[0]) }
        return "\(parts[0])*10^\(exponent < 0 ? "(\(exponent))" : "\(exponent)")"
    }

    var rSquaredText: String? { rSquared.map(Self.text(rSquared:)) }

    static func text(rSquared: Double) -> String {
        // Only 1 if the points really are on the line.
        guard rSquared < 0.99995 || 1 - rSquared < 1e-12 else { return "R² > 0.9999" }
        return "R² = \(String(rSquared, maximumDecimals: 4))"
    }
}
