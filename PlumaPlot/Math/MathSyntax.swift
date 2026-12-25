//
//  MathSyntax.swift
//  PlumaPlot
//

/// A parsed expression that keeps how it was written, so it can be typeset as well as evaluated.
nonisolated indirect enum MathSyntax: Equatable, Sendable {
    /// `text` is the number as typed, such as `.50`.
    case number(Double, text: String)
    case constant(String)
    case variable(String)
    /// A letter with the value of its slider.
    case parameter(String, value: Double)
    case parentheses(MathSyntax)
    case positive(MathSyntax)
    case negative(MathSyntax)
    case sum(MathSyntax, MathSyntax)
    case difference(MathSyntax, MathSyntax)
    /// Explicit when written with a multiplication sign.
    case product(MathSyntax, MathSyntax, isExplicit: Bool)
    case quotient(MathSyntax, MathSyntax)
    case power(MathSyntax, MathSyntax)
    /// `power` is set when written before the argument, as in `sin^2(x)`.
    case call(String, power: MathSyntax?, argument: MathSyntax)
    /// The value of the first part whose condition is true.
    case pieces([MathPiece])

    /// The expression inside any enclosing parentheses.
    var withoutParentheses: MathSyntax {
        var syntax = self
        while case .parentheses(let content) = syntax { syntax = content }
        return syntax
    }

    var hasVariable: Bool {
        switch self {
        case .number, .constant, .parameter: false
        case .variable: true
        case .parentheses(let content), .positive(let content), .negative(let content):
            content.hasVariable
        case .sum(let left, let right), .difference(let left, let right),
             .product(let left, let right, _), .quotient(let left, let right),
             .power(let left, let right):
            left.hasVariable || right.hasVariable
        case .call(_, let power, let argument):
            power?.hasVariable == true || argument.hasVariable
        case .pieces(let pieces):
            pieces.contains { piece in
                piece.value.hasVariable
                    || piece.condition?.sides.contains(where: \.hasVariable) == true
            }
        }
    }
}

/// Two coordinates, such as `(cos(t), sin(t))`.
nonisolated struct MathPair: Equatable, Sendable {
    let x: MathSyntax
    let y: MathSyntax
}

/// A part of a piecewise function.
nonisolated struct MathPiece: Equatable, Sendable {
    let value: MathSyntax
    /// Missing on a last part for everything else.
    let condition: MathCondition?
}

/// One or more comparisons in a row, such as `0 < x < 3`.
nonisolated struct MathCondition: Equatable, Sendable {
    let sides: [MathSyntax]
    /// Those between the sides, so one less.
    let signs: [MathSign]
}

nonisolated enum MathSign: String, Sendable {
    case less = "<", greater = ">", lessOrEqual = "≤", greaterOrEqual = "≥", equal = "="

    func isTrue(_ left: Double, _ right: Double) -> Bool {
        switch self {
        case .less: left < right
        case .greater: left > right
        case .lessOrEqual: left <= right
        case .greaterOrEqual: left >= right
        case .equal: left == right
        }
    }
}

/// An expression and its left side: `z`, or `f(t)`.
nonisolated struct MathFormula: Equatable, Sendable {
    let name: String
    let parameter: String?
    let body: MathSyntax
}
