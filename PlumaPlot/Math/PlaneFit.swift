//
//  PlaneFit.swift
//  PlumaPlot
//

import Foundation

/// The plane with the least squared vertical distances to some points in space.
nonisolated struct PlaneFit: Equatable, Sendable {
    let xSlope: Double
    let ySlope: Double
    let intercept: Double
    /// 1 if all points are on the plane. Missing if they all have the same z.
    let rSquared: Double?

    /// Nothing without three points that aren't above the same line.
    init?(points: [SpacePoint]) {
        guard points.count > 2 else { return nil }
        let count = Double(points.count)
        let mean = points.reduce(.zero) { $0 + $1 / count }
        var (xx, xy, yy, xz, yz, zz) = (0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
        for point in points {
            let offset = point - mean
            xx += offset.x * offset.x
            xy += offset.x * offset.y
            yy += offset.y * offset.y
            xz += offset.x * offset.z
            yz += offset.y * offset.z
            zz += offset.z * offset.z
        }
        let determinant = xx * yy - xy * xy
        guard determinant.isFinite, zz.isFinite, determinant > 1e-12 * xx * yy else { return nil }

        // What is left of equal numbers because of rounding.
        let isLevel = zz <= count * pow(1e-14 * mean.z, 2)
        func withoutRoundingError(_ slope: Double, spread squares: Double) -> Double {
            isLevel || abs(slope) * sqrt(squares) <= 1e-13 * sqrt(zz) ? 0 : slope
        }
        xSlope = withoutRoundingError((xz * yy - yz * xy) / determinant, spread: xx)
        ySlope = withoutRoundingError((yz * xx - xz * xy) / determinant, spread: yy)
        let intercept = mean.z - xSlope * mean.x - ySlope * mean.y
        let size = max(abs(mean.z), abs(xSlope * mean.x), abs(ySlope * mean.y))
        self.intercept = abs(intercept) <= 1e-13 * size ? 0 : intercept
        rSquared = isLevel ? nil : ((xSlope * xz + ySlope * yz) / zz).clamped(to: 0...1)
    }

    func value(x: Double, y: Double) -> Double { xSlope * x + ySlope * y + intercept }

    /// Such as `z = 2.5x - y + 1`, with up to six digits per number.
    var text: String { "z = " + LineFit.sum(of: [(xSlope, "x"), (ySlope, "y"), (intercept, "")]) }

    var rSquaredText: String? { rSquared.map(LineFit.text(rSquared:)) }
}
