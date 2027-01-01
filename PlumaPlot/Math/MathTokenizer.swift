//
//  MathTokenizer.swift
//  PlumaPlot
//

import Foundation

// MARK: - Names

nonisolated let constantValues: [String: Double] = [
    "pi": .pi, "π": .pi, "tau": 2 * .pi, "τ": 2 * .pi, "e": M_E,
]

nonisolated let realFunctions: [String: @Sendable (Double) -> Double] = [
    "sin": { sin($0) }, "cos": { cos($0) }, "tan": { tan($0) },
    "sec": { 1 / cos($0) }, "csc": { 1 / sin($0) }, "cot": { 1 / tan($0) },
    "asin": { asin($0) }, "acos": { acos($0) }, "atan": { atan($0) },
    "arcsin": { asin($0) }, "arccos": { acos($0) }, "arctan": { atan($0) },
    "asec": { acos(1 / $0) }, "acsc": { asin(1 / $0) }, "acot": { atan(1 / $0) },
    "arcsec": { acos(1 / $0) }, "arccsc": { asin(1 / $0) }, "arccot": { atan(1 / $0) },
    "sinh": { sinh($0) }, "cosh": { cosh($0) }, "tanh": { tanh($0) },
    "sqrt": { sqrt($0) }, "cbrt": { cbrt($0) }, "exp": { exp($0) },
    "ln": { log($0) }, "log": { log10($0) }, "log10": { log10($0) }, "log2": { log2($0) },
    "abs": { abs($0) }, "floor": { floor($0) }, "ceil": { ceil($0) }, "round": { $0.rounded() },
    "sign": { $0 > 0 ? 1 : $0 < 0 ? -1 : $0 },
]

/// Which names have a meaning.
nonisolated struct MathVocabulary: Equatable, Sendable {
    /// The functions and constants, longest first, so `sinh` wins over `sin` and `exp` over `e`.
    let knownNames: [String]
    private let constants: Set<String>
    /// The only variables, in small letters. Missing if they can be any.
    let variables: Set<String>?
    /// Those that are places on the graph, in small letters. They can't have sliders.
    let coordinates: Set<String>
    /// Words between the parts of a function.
    let keywords: Set<String>

    init(
        constants: Set<String> = Set(constantValues.keys),
        functions: Set<String> = Set(realFunctions.keys), variables: Set<String>? = nil,
        coordinates: Set<String> = [], keywords: Set<String> = conditionWords.union(elseWords)
    ) {
        self.constants = constants
        self.variables = variables
        self.coordinates = coordinates
        self.keywords = keywords
        knownNames = constants.union(functions).sorted { $0.count > $1.count }
    }

    /// Whether these can be the variables of one word. Others are more likely a misspelled name.
    func canShareWord(_ variables: [String]) -> Bool {
        if let allowed = self.variables { return allowed.isSuperset(of: variables) }
        if variables.count <= 1 || isInXAndY(variables) { return true }
        guard coordinates.contains("z") else { return false }
        return coordinates.isSuperset(of: variables.map { $0.lowercased() })
            || Self.surfaceVariables.contains(Set(variables))
    }

    /// Whether it is the name of a function or constant.
    func contains(_ name: String) -> Bool { knownNames.contains(name) }

    /// Not letters that already mean a coordinate.
    func canNameSlider(_ name: String) -> Bool {
        name.count == 1 && !coordinates.contains(name.lowercased())
    }

    /// Letters that most keyboards don't have, by the words to type for them.
    var typedLetters: [String: Character] {
        coordinates.contains("φ") ? ["theta": "θ", "rho": "ρ", "phi": "φ"] : ["theta": "θ"]
    }

    /// Puts letters in the place of their words, as in `2cos(theta)`.
    func withTypedLetters(_ text: String) -> String {
        let text = text.replacing(/theta/.ignoresCase(), with: "θ")
        guard coordinates.contains("φ"), text.contains(/rho|ϱ|phi|ϕ/.ignoresCase()) else { return text }
        return text.replacing(/\p{L}+/) { match in
            let word = String(match.output)
            let result = word.replacing(/rho|ϱ/.ignoresCase(), with: "ρ")
                .replacing(/phi|ϕ/.ignoresCase(), with: "φ")
            // These are in more names than `theta`, such as `rhombus` and `graphic`. Up to one other letter can
            // have a slider.
            let others = Set(distinctVariables(in: tokens(in: result[...])).map { $0.lowercased() })
                .subtracting(coordinates)
            return others.count <= 1 ? result : word
        }
    }

    /// Splits letters that were run together, as in `xsin` or `pit`. Letters that aren't part of a
    /// known name are variables. Capitals only matter for single letters, so `Sin` works and `E` is
    /// free to use.
    func tokens(in word: Substring, _ sliderValues: [String: Double] = [:]) -> [Token] {
        var tokens: [Token] = []
        var rest = word
        while let letter = rest.first {
            let known = knownNames.first { name in
                // A capital letter is another variable, unless only some are allowed.
                name.count == 1 && variables == nil
                    ? rest.hasPrefix(name) : rest.lowercased().hasPrefix(name)
            }
            if let known {
                tokens.append(constants.contains(known) ? .constant(known) : .function(known))
                rest.removeFirst(known.count)
            } else {
                let lowercased = letter.lowercased()
                let name = variables?.contains(lowercased) == true ? lowercased : String(letter)
                tokens.append(sliderValues[name].map { .slider(name, value: $0) } ?? .variable(name))
                rest.removeFirst()
            }
        }
        return tokens
    }

    /// Splits a word like the parser does.
    func names(in word: String) -> [MathName] {
        if keywords.contains(word.lowercased()) { return [MathName(text: word, kind: .keyword)] }
        var rest = word[...], result: [MathName] = []
        for token in tokens(in: rest) {
            let (count, kind): (Int, MathName.Kind) = switch token {
            case .function(let name): (name.count, .function)
            case .constant(let name): (name.count, .constant)
            default: (1, .variable)
            }
            result.append(MathName(text: String(rest.prefix(count)), kind: kind))
            rest = rest.dropFirst(count)
        }
        return result
    }

    /// Whether the parser takes a word with these names for math.
    func canRead(_ names: [MathName]) -> Bool {
        let usedVariables = Set(names.filter { $0.kind == .variable }.map(\.text))
        return canShareWord(variables == nil ? Array(usedVariables) : usedVariables.map { $0.lowercased() })
    }

    /// Pairs of letters that are often the variables of a surface.
    private static let surfaceVariables: [Set<String>] = [["u", "v"], ["s", "t"]]

    /// For functions on the graph, with any variables.
    static let real = MathVocabulary(coordinates: ["x", "y", "r", "θ"])
    /// For the 3D graph.
    static let space = MathVocabulary(
        coordinates: ["x", "y", "z", "r", "θ", "ρ", "φ"], keywords: conditionWords.union(elseWords).union(["and"])
    )
    /// For fractals, in z and c. Complex numbers have no order, so there is nothing to round.
    static let complex = MathVocabulary(
        constants: Set(constantValues.keys).union(["i"]),
        functions: Set(realFunctions.keys).subtracting(["floor", "ceil", "round", "sign"])
            .union(["conj", "re", "im"]),
        variables: ["z", "c"]
    )
}

// MARK: - Tokens

nonisolated enum Token: Equatable {
    case number(Double, text: String)
    case constant(String)
    case variable(String)
    case slider(String, value: Double)
    case function(String)
    /// `for`, `if`, `otherwise` or `else`, and `and` on the 3D graph.
    case keyword(String)
    case symbol(Character)

    var description: String {
        switch self {
        case .number(let value, _): value.formatted()
        case .constant(let name), .variable(let name), .slider(let name, _),
             .function(let name), .keyword(let name):
            name
        case .symbol(let symbol): String(symbol)
        }
    }
}

nonisolated let conditionWords: Set = ["for", "if"]
nonisolated let elseWords: Set = ["otherwise", "else"]

/// Where the conditions of a piecewise function start, such as `for x < 3` or `{x < 3}`.
nonisolated func conditionStart(in text: String) -> String.Index? {
    text.matches(of: /\{|\p{L}+/).first {
        $0.output == "{" || conditionWords.contains($0.output.lowercased())
    }?.range.lowerBound
}

/// What a function is called, and its parameters when written as `f(t)` or `f(x, y)`.
nonisolated struct FunctionSignature {
    let name: String
    /// Two only on the 3D graph.
    let parameters: [String]

    /// Not \d, which includes ². Kept, as making it takes longer than reading with it.
    nonisolated(unsafe) private static let pattern = /(\p{L}[\p{L}0-9_]*)(?:\((\p{L})(?:,(\p{L}))?\))?/

    /// Reads the left side of `z = t` or `f(t) = t^2`. Nothing if it isn't the name of a function.
    init?(
        reading left: Substring, _ sliderValues: [String: Double], for dimensions: GraphDimensions
    ) throws(MathExpression.ParseError) {
        let text = left.filter { !$0.isWhitespace }
        guard let match = text.wholeMatch(of: Self.pattern),
              match.3 == nil || dimensions == .three else { return nil }
        name = String(match.1)
        parameters = [match.2, match.3].compactMap { $0.map(String.init) }
        if isCalculation(left, sliderValues, for: dimensions) { return nil }
        for name in [name] + parameters where dimensions.vocabulary.contains(name) {
            throw .init(message: "“\(name)” already has a meaning")
        }
        guard Set(parameters).count == parameters.count else {
            throw .init(message: "Use two different variables")
        }
        if dimensions == .three, parameters.contains(name) { throw .usesItself(name) }
    }

    /// Whether something that could be a name is math, like `sin(x)`, `sin t`, `pix` or `sinx`.
    /// Names such as `cost` and `speed` also have known names in them, or letters that could be
    /// variables.
    private func isCalculation(
        _ left: Substring, _ sliderValues: [String: Double], for dimensions: GraphDimensions
    ) -> Bool {
        let words = left.split { !$0.isLetter && !$0.isNumber }
        if words.count > 1, words.contains(where: { realFunctions[$0.lowercased()] != nil }) { return true }

        let tokens = dimensions.vocabulary.tokens(in: name[...], sliderValues)
        let variables = Set(distinctVariables(in: tokens).map { $0.lowercased() })
        let inputs = dimensions == .three ? dimensions.vocabulary.coordinates
            : parameters.isEmpty ? ["x", "y", "θ"] : Set(parameters.map { $0.lowercased() })
        guard variables.isSubset(of: inputs) else { return false }
        if parameters.isEmpty { return tokens.count > 1 && !variables.isEmpty }
        // `xsin(x)`
        return if case .function = tokens.last { true } else { false }
    }

    /// As written between the parentheses.
    var parameterText: String? { parameters.isEmpty ? nil : parameters.joined(separator: ", ") }

    func formula(of body: MathSyntax) -> MathFormula {
        MathFormula(name: name, parameter: parameterText, body: body)
    }

    /// Whether the name is a variable of its own body, which makes `x = cos(x)` an equation.
    func isCircular(with body: [Token]) -> Bool {
        let variables = distinctVariables(in: body)
        return parameters.isEmpty && variables.contains(name)
            && (variables.count == 1 || isInXAndY(variables))
    }

    /// Whether it is a distance from the origin, at an angle called θ.
    func isPolar(with body: [Token]) -> Bool {
        name.lowercased() == "r"
            && (parameters + distinctVariables(in: body)).allSatisfy { $0.lowercased() == "θ" }
    }

    /// With parameters, a function can't have other variables.
    func checkVariables(of body: [Token]) throws(MathExpression.ParseError) {
        guard !parameters.isEmpty,
              let other = distinctVariables(in: body).first(where: { !parameters.contains($0) })
        else { return }
        throw .init(message: "Unknown variable “\(other)”")
    }
}

/// A part of a word with a meaning of its own, such as `x` and `sin` in `xsin`.
nonisolated struct MathName: Equatable, Sendable {
    enum Kind: Sendable {
        case variable, constant, function, keyword
    }

    let text: String
    let kind: Kind
}

/// In order of appearance.
nonisolated func distinctVariables(in tokens: some Sequence<Token>) -> [String] {
    var variables: [String] = []
    for case .variable(let name) in tokens where !variables.contains(name) {
        variables.append(name)
    }
    return variables
}

/// Whether there are two variables, and those are x and y.
nonisolated func isInXAndY(_ variables: [String]) -> Bool {
    Set(variables.map { $0.lowercased() }) == ["x", "y"]
}

/// Whether there is a comma inside of the first parentheses, as in `(2, 3)`.
nonisolated func startsWithTuple(_ tokens: [Token]) -> Bool {
    guard tokens.first == .symbol("(") else { return false }
    var depth = 0
    for token in tokens {
        switch token {
        case .symbol("("): depth += 1
        case .symbol(")"): depth -= 1
        case .symbol(",") where depth == 1: return true
        default: break
        }
        if depth == 0 { return false }
    }
    return false
}

nonisolated func tokenize(
    _ text: Substring, _ sliderValues: [String: Double], _ vocabulary: MathVocabulary
) throws(MathExpression.ParseError) -> [Token] {
    var tokens: [Token] = []
    var rest = text

    while let character = rest.first {
        switch character {
        case _ where character.isWhitespace:
            rest.removeFirst()

        case "0"..."9", ".":
            let digits = rest.prefix(while: \.isPartOfNumber)
            guard let value = Double(digits) else {
                throw .init(message: "“\(digits)” isn’t a number")
            }
            tokens.append(.number(value, text: String(digits)))
            rest.removeFirst(digits.count)

        case _ where character.isLetter:
            let word = rest.prefix { $0.isLetter }
            if vocabulary.keywords.contains(word.lowercased()) {
                tokens.append(.keyword(word.lowercased()))
                rest.removeFirst(word.count)
                continue
            }
            let names = vocabulary.tokens(in: word, sliderValues)
            let variables = distinctVariables(in: names)
            if let allowed = vocabulary.variables, word.count == 1, !allowed.isSuperset(of: variables) {
                throw .init(message: "Use z and c, not “\(word)”")
            }
            guard vocabulary.canShareWord(variables) else {
                throw .init(message: "Unknown name “\(word)”")
            }
            tokens += names
            rest.removeFirst(word.count)
            // `log10` and `log2` are the only names with digits in them.
            let base = rest.prefix { $0.isNumber }
            if names.last == .function("log"), MathName.logarithmBases.contains(String(base)) {
                tokens[tokens.count - 1] = .function("log" + base)
                rest.removeFirst(base.count)
            }

        default:
            switch character {
            case "+", "-", "*", "/", "^", "(", ")": tokens.append(.symbol(character))
            case "−", "–", "—": tokens.append(.symbol("-"))
            case "×", "·", "⋅": tokens.append(.symbol("*"))
            case "÷": tokens.append(.symbol("/"))
            case "²": tokens += [.symbol("^"), .number(2, text: "2")]
            case "³": tokens += [.symbol("^"), .number(3, text: "3")]
            case "<" where rest.dropFirst().first == "=":
                tokens.append(.symbol("≤"))
                rest.removeFirst()
            case ">" where rest.dropFirst().first == "=":
                tokens.append(.symbol("≥"))
                rest.removeFirst()
            case "<", ">", "≤", "≥", "=", "{", "}", ",", ":": tokens.append(.symbol(character))
            case ";": tokens.append(.symbol(","))
            case "√": tokens.append(.function("sqrt"))
            case "∛": tokens.append(.function("cbrt"))
            default: throw .init(message: "Unexpected “\(character)”")
            }
            rest.removeFirst()
        }
    }
    return tokens
}
