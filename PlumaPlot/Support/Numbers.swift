//
//  Numbers.swift
//  PlumaPlot
//

import Foundation

nonisolated extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

nonisolated extension ClosedRange<Double> {
    /// From 0 at the lower bound to 1 at the upper one.
    func value(at part: Double) -> Double {
        part >= 1 ? upperBound : lowerBound + part * (upperBound - lowerBound)
    }

    /// Going on by a margin on both sides.
    func expanded(by margin: Double) -> Self { lowerBound - margin...upperBound + margin }
}

nonisolated extension BinaryFloatingPoint {
    /// Without rounding errors around zero, which would show up as odd, tiny numbers.
    func zeroed(below size: Self) -> Self { abs(self) < size ? 0 : self }
}

nonisolated extension Double {
    /// Where something of a length starts so that it fits between 0 and an end, clear of both.
    func clamped(fitting length: Double, in end: Double, margin: Double) -> Double {
        clamped(to: margin...max(margin, end - length - margin))
    }

    /// To a multiple of 0.1 for an exponent of -1, for example.
    func rounded(toPowerOfTen exponent: Double) -> Double {
        // Dividing by a whole number gives 0.1 where multiplying by 0.1 may not.
        let factor = pow(10, abs(exponent))
        return exponent < 0 ? (self * factor).rounded() / factor : (self / factor).rounded() * factor
    }
}

nonisolated extension String {
    /// Without zeros at the end, and 0 instead of -0.
    init(_ value: Double, maximumDecimals: Int) {
        self.init(format: "%.\(maximumDecimals)f", value)
        if contains(".") {
            while hasSuffix("0") { removeLast() }
            if hasSuffix(".") { removeLast() }
        }
        if self == "-0" { self = "0" }
    }
}
