//
//  MathParser.swift
//  PlumaPlot
//

import Foundation

/// Recursive descent, loosest binding first:
///
///     function  = piece ("," piece)* | "{" case ("," case)* "}"
///     piece     = sum (("for" | "if") condition | "{" condition "}" | "otherwise")?
///     case      = condition ":" sum | sum
///     tuples    = tuple ("," tuple)* (("for" | "if") condition | "{" condition "}")?
///                 on the 3D graph with ("," condition)* after a condition
///     tuple     = "(" sum "," sum ("," sum)? ")"
///     condition = sum (("<" | ">" | "≤" | "≥" | "=") sum)+ ("and" condition)?
///     sum     = product (("+" | "-") product)*
///     product = unary (("*" | "/") unary | power)*      a bare power multiplies implicitly
///     unary   = ("+" | "-") unary | power
///     power   = primary ("^" unary)?
///     primary = number | constant | variable | "(" sum ")" | function call
nonisolated struct Parser {
    typealias ParseError = MathExpression.ParseError

    private let tokens: [Token]
    private var position = 0

    private var next: Token? {
        position < tokens.count ? tokens[position] : nil
    }

    private mutating func consume(_ symbol: Character) -> Bool {
        guard next == .symbol(symbol) else { return false }
        position += 1
        return true
    }

    /// - Parameter place: Goes on with the message if it is missing at the end.
    private mutating func expect(_ symbol: Character, _ place: String = "") throws(ParseError) {
        guard !consume(symbol) else { return }
        throw next == nil ? ParseError(message: "Missing “\(symbol)”\(place)") : unexpected
    }

    private var unexpected: ParseError {
        guard let next else { return ParseError(message: "This function is incomplete") }
        return ParseError(message: "Unexpected “\(next.description)”")
    }

    // MARK: All tokens

    static func expression(_ tokens: [Token]) throws(ParseError) -> MathSyntax {
        var parser = Parser(tokens: tokens)
        let result = try parser.sum()
        guard parser.next == nil else { throw parser.unexpected }
        return result
    }

    /// Something that may have conditions, such as `-x for x < 0, x^2 for x >= 0`.
    static func function(_ tokens: [Token]) throws(ParseError) -> MathSyntax {
        var parser = Parser(tokens: tokens)
        let isInBraces = parser.consume("{")
        var pieces: [MathPiece] = []
        repeat {
            if let last = pieces.last, last.condition == nil {
                throw ParseError(message: "Only the last part can go without a condition")
            }
            pieces.append(isInBraces ? try parser.pieceInBraces() : try parser.piece())
        } while parser.consume(",")
        if isInBraces { try parser.expect("}") }
        guard parser.next == nil else { throw parser.unexpected }
        if pieces.count == 1, pieces[0].condition == nil { return pieces[0].value }
        return .pieces(pieces)
    }

    /// A number that may have a condition.
    static func slider(_ tokens: [Token]) throws(ParseError) -> (value: MathSyntax, range: MathCondition?) {
        var parser = Parser(tokens: tokens)
        let value = try parser.sum()
        let condition = try parser.conditionAfterValue()
        guard parser.next == nil else { throw parser.unexpected }
        return (value, condition)
    }

    /// Points, or a curve or surface that may have conditions.
    static func tuples(
        _ tokens: [Token], for dimensions: GraphDimensions
    ) throws(ParseError) -> (tuples: [[MathSyntax]], condition: MathCondition?) {
        var parser = Parser(tokens: tokens)
        var tuples: [[MathSyntax]] = []
        let isInPlane = dimensions == .two
        repeat {
            guard parser.consume("(") else { throw parser.unexpected }
            var tuple = [try parser.sum()]
            while parser.consume(",") {
                guard !isInPlane || tuple.count < 2 else {
                    throw ParseError(message: "Points have two coordinates, like (2, 3)")
                }
                tuple.append(try parser.sum())
            }
            guard !isInPlane || tuple.count == 2 else { throw parser.unexpected }
            try parser.expect(")")
            guard isInPlane || tuple.count == 3 else {
                throw ParseError(message: "Points have three coordinates, like (1, 2, 3)")
            }
            tuples.append(tuple)
        } while parser.consume(",")
        var condition = try parser.conditionAfterValue()
        // One for each variable of a surface.
        while !isInPlane, condition != nil, parser.consume(",") {
            condition?.others += try parser.condition().all
        }
        guard parser.next == nil else { throw parser.unexpected }
        return (tuples, condition)
    }

    // MARK: Conditions

    private mutating func piece() throws(ParseError) -> MathPiece {
        let value = try sum()
        if case .keyword(let word) = next, elseWords.contains(word) {
            position += 1
            return MathPiece(value: value, condition: nil)
        }
        return MathPiece(value: value, condition: try conditionAfterValue())
    }

    private mutating func conditionAfterValue() throws(ParseError) -> MathCondition? {
        if case .keyword(let word) = next, conditionWords.contains(word) {
            position += 1
            return try condition()
        }
        guard consume("{") else { return nil }
        let condition = try condition()
        try expect("}")
        return condition
    }

    /// As in `{x < 0: -x, x^2}`, with the condition first.
    private mutating func pieceInBraces() throws(ParseError) -> MathPiece {
        let first = try sum()
        guard sign != nil || next == .symbol(":") else {
            return MathPiece(value: first, condition: nil)
        }
        let condition = try condition(startingWith: first)
        try expect(":", " after the condition")
        return MathPiece(value: try sum(), condition: condition)
    }

    private var sign: MathSign? {
        guard case .symbol(let symbol) = next else { return nil }
        return MathSign(rawValue: String(symbol))
    }

    private mutating func condition(
        startingWith first: MathSyntax? = nil
    ) throws(ParseError) -> MathCondition {
        let first = if let first { first } else { try sum() }
        var sides = [first], signs: [MathSign] = []
        while let sign {
            position += 1
            signs.append(sign)
            sides.append(try sum())
        }
        guard !signs.isEmpty else { throw ParseError(message: "Write conditions like x < 3") }
        var result = MathCondition(sides: sides, signs: signs)
        while next == .keyword("and") {
            position += 1
            result.others += try condition().all
        }
        return result
    }

    // MARK: Values

    private mutating func sum() throws(ParseError) -> MathSyntax {
        var left = try product()
        while true {
            if consume("+") {
                left = .sum(left, try product())
            } else if consume("-") {
                left = .difference(left, try product())
            } else {
                return left
            }
        }
    }

    private mutating func product() throws(ParseError) -> MathSyntax {
        var left = try unary()
        while true {
            if consume("*") {
                left = .product(left, try unary(), isExplicit: true)
            } else if consume("/") {
                left = .quotient(left, try unary())
            } else if startsImplicitFactor(allowingFunctions: true) {
                left = .product(left, try power(), isExplicit: false)
            } else {
                return left
            }
        }
    }

    /// Digits can't follow directly (`x 2`), as that is more likely a typo than a product.
    private func startsImplicitFactor(allowingFunctions: Bool) -> Bool {
        switch next {
        case .variable, .slider, .constant, .symbol("("): true
        case .function: allowingFunctions
        default: false
        }
    }

    private mutating func unary() throws(ParseError) -> MathSyntax {
        if consume("-") {
            return .negative(try unary())
        }
        if consume("+") {
            return .positive(try unary())
        }
        return try power()
    }

    private mutating func power() throws(ParseError) -> MathSyntax {
        let base = try primary()
        guard consume("^") else { return base }
        return .power(base, try unary())
    }

    private mutating func primary() throws(ParseError) -> MathSyntax {
        let result: MathSyntax
        switch next {
        case .number(let value, let text): result = .number(value, text: text)
        case .constant(let name): result = .constant(name)
        case .variable(let name): result = .variable(name)
        case .slider(let name, let value): result = .slider(name, value: value)
        case .symbol("("): return try parenthesized()
        case .function(let name):
            position += 1
            return try call(to: name)
        default: throw unexpected
        }
        position += 1
        return result
    }

    private mutating func parenthesized() throws(ParseError) -> MathSyntax {
        guard consume("(") else { throw unexpected }
        let result = try sum()
        try expect(")")
        return .parentheses(result)
    }

    /// Handles `sin(x)`, `sin 2x` and `sin^2(x)`.
    private mutating func call(to name: String) throws(ParseError) -> MathSyntax {
        var exponent: MathSyntax?
        if consume("^") {
            guard case .number(let value, let text) = next else {
                throw ParseError(message: "Write powers as \(name)(x)^n")
            }
            position += 1
            exponent = .number(value, text: text)
        }

        let argument = next == .symbol("(") ? try parenthesized() : try bareArgument()
        return .call(name, power: exponent, argument: argument)
    }

    /// Without parentheses, the argument is the product up to the next operator or function,
    /// so `sin 2x cos x` means `sin(2x) · cos(x)`.
    private mutating func bareArgument() throws(ParseError) -> MathSyntax {
        var left = try unary()
        while startsImplicitFactor(allowingFunctions: false) {
            left = .product(left, try power(), isExplicit: false)
        }
        return left
    }
}

nonisolated extension MathSyntax {
    /// A formula with complex numbers for the next z, such as `z^2 + c`. The only variables are z and c.
    init(parsingComplex text: String) throws(MathExpression.ParseError) {
        guard text.utf8.count <= MathExpression.maximumLength else { throw .tooLong }
        guard conditionStart(in: text) == nil, !text.contains(where: { "<>≤≥".contains($0) }) else {
            throw .init(message: "Formulas for fractals can’t have conditions")
        }
        guard !text.contains("=") else {
            throw .init(message: "Write only what z becomes, like z^2 + c")
        }
        self = try Parser.expression(try tokenize(text[...], [:], .complex))
    }

    /// Not for `i`, which isn't a real number.
    static func value(ofConstant name: String) -> Double { constantValues[name] ?? .nan }

    /// Of real numbers, such as the sine.
    static func function(named name: String) -> @Sendable (Double) -> Double {
        realFunctions[name] ?? { _ in .nan }
    }
}
