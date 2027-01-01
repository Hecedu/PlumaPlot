//
//  ConstantText.swift
//  PlumaPlot
//

import Foundation

/// Numbers with all their digits. Also reads constants such as `1/3`.
nonisolated enum ConstantText {
    static func text(for value: Double) -> String {
        // The shortest text for the value has an exponent if it is tiny or huge, which couldn't be
        // read back.
        if abs(value) >= 1e15 { return String(format: "%.0f", value) }
        guard value != 0, abs(value) < 1e-3 else {
            let text = "\(value == 0 ? 0 : value)"
            return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
        }
        return String(value, maximumDecimals: 18)
    }

    static func value(of text: String) throws(MathExpression.ParseError) -> Double {
        let value = try MathExpression.constant(parsing: text)
        guard value.isFinite else { throw .notANumber }
        return value
    }
}
