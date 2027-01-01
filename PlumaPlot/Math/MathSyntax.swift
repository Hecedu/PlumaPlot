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
    case slider(String, value: Double)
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

    var hasVariable: Bool { !variables.isEmpty }

    var variables: Set<String> {
        switch self {
        case .number, .constant, .slider: []
        case .variable(let name): [name]
        case .parentheses(let content), .positive(let content), .negative(let content):
            content.variables
        case .sum(let left, let right), .difference(let left, let right),
             .product(let left, let right, _), .quotient(let left, let right),
             .power(let left, let right):
            left.variables.union(right.variables)
        case .call(_, let power, let argument):
            argument.variables.union(power?.variables ?? [])
        case .pieces(let pieces):
            pieces.reduce(into: []) { variables, piece in
                variables.formUnion(piece.value.variables)
                variables.formUnion(piece.condition?.variables ?? [])
            }
        }
    }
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
    /// More that have to be true too, as in `0 < x < 3 and y > 0`. Only on the 3D graph.
    var others: [MathCondition] = []

    /// This one alone, and the others.
    var all: [MathCondition] { [MathCondition(sides: sides, signs: signs)] + others }

    var variables: Set<String> {
        all.reduce(into: []) { variables, condition in
            for side in condition.sides { variables.formUnion(side.variables) }
        }
    }
}

nonisolated enum MathSign: String, Sendable {
    case less = "<", greater = ">", lessOrEqual = "≤", greaterOrEqual = "≥", equal = "="

    /// Whether equal sides don't count.
    var isStrict: Bool { self == .less || self == .greater }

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

/// One or more tuples of coordinates and their left side: `(2, 3)`, or `c(t) = (t, 1/t) for t > 0`.
nonisolated struct TupleFormula: Equatable, Sendable {
    let name: String?
    let parameter: String?
    let tuples: [[MathSyntax]]
    let condition: MathCondition?
}
