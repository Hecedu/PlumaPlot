//
//  MathRow.swift
//  PlumaPlot
//

/// Math as it is edited: symbols next to each other, some of which have rows of their own inside.
///
/// Unlike `MathSyntax`, it can be incomplete or make no sense, as it is while being typed.
nonisolated struct MathRow: Equatable, Sendable {
    var atoms: [MathAtom]

    init(_ atoms: [MathAtom] = []) {
        self.atoms = atoms
    }

    /// Whether something inside is still to be filled in.
    var hasEmptyPart: Bool {
        atoms.contains { $0.parts.contains { $0.atoms.isEmpty || $0.hasEmptyPart } }
    }
}

nonisolated indirect enum MathAtom: Equatable, Sendable {
    /// Signs are always `-` and `*`, no matter how they were typed.
    case symbol(Character)
    /// The top and the bottom.
    case fraction(MathRow, MathRow)
    /// Belongs to what is before it.
    case exponent(MathRow)
    case root(MathRoot, MathRow)
    case fenced(MathFence, MathRow)

    /// The symbols that take the place of names in plain text, with nothing inside of them yet.
    static let named: [String: MathAtom] = [
        "sqrt": .root(.square, MathRow()), "cbrt": .root(.cube, MathRow()),
        "abs": .fenced(.bars, MathRow()), "floor": .fenced(.floor, MathRow()),
        "ceil": .fenced(.ceiling, MathRow()), "conj": .fenced(.overline, MathRow()),
        "tau": .symbol("τ"), "pi": .symbol("π"),
    ]

    /// The rows inside, from left to right or top to bottom.
    var parts: [MathRow] {
        get {
            switch self {
            case .symbol: []
            case .fraction(let top, let bottom): [top, bottom]
            case .exponent(let row), .root(_, let row), .fenced(_, let row): [row]
            }
        }
        set {
            switch self {
            case .symbol: break
            case .fraction: self = .fraction(newValue[0], newValue[1])
            case .exponent: self = .exponent(newValue[0])
            case .root(let root, _): self = .root(root, newValue[0])
            case .fenced(let fence, _): self = .fenced(fence, newValue[0])
            }
        }
    }

    var symbol: Character? {
        if case .symbol(let symbol) = self { symbol } else { nil }
    }

    var isSpace: Bool { symbol == " " }
    var isExponent: Bool { if case .exponent = self { true } else { false } }
    /// Part of a number.
    var isDigit: Bool { symbol?.isPartOfNumber ?? false }
    var isLetter: Bool { symbol?.isLetter ?? false }
    func isSymbol(in symbols: String) -> Bool { symbol.map(symbols.contains) ?? false }
}

nonisolated extension Character {
    /// Digits and the decimal point.
    var isPartOfNumber: Bool { ("0"..."9").contains(self) || self == "." }
}

/// The names are those of the functions in plain text.
nonisolated enum MathRoot: String, Sendable {
    case square = "sqrt", cube = "cbrt"
}

nonisolated enum MathFence: String, Sendable {
    case parentheses = "", bars = "abs", floor = "floor", ceiling = "ceil"
    /// A line above, for the conjugate of a complex number.
    case overline = "conj"
}

// MARK: - Meaning

nonisolated extension [MathAtom] {
    func lastNonSpaceIndex(before end: Int) -> Int? {
        self[..<end].lastIndex { !$0.isSpace }
    }

    /// The letters right before an index.
    func word(before end: Int) -> Range<Int> {
        (self[..<end].lastIndex { !$0.isLetter }.map { $0 + 1 } ?? 0)..<end
    }

    func string(in range: Range<Int>) -> String {
        String(self[range].compactMap(\.symbol))
    }

    private func endsWithKeyword(at end: Int, in vocabulary: MathVocabulary) -> Bool {
        vocabulary.names(in: string(in: word(before: end))).last?.kind == .keyword
    }

    /// Whether the name of a function comes right before an index, as in `sin`, `log2` or `sin²`.
    func endsWithFunction(at end: Int, in vocabulary: MathVocabulary) -> Bool {
        guard var last = lastNonSpaceIndex(before: end) else { return false }
        if self[last].isExponent {
            guard last > 0 else { return false }
            last -= 1
        }
        if self[last].isSymbol(in: "√∛") { return true }
        var wordEnd = last + 1
        while wordEnd > 0, self[wordEnd - 1].isDigit { wordEnd -= 1 }
        let name = vocabulary.names(in: string(in: word(before: wordEnd))).last
        guard name?.kind == .function else { return false }
        if wordEnd == last + 1 { return true }
        return name?.text.lowercased() == "log"
            && MathName.logarithmBases.contains(string(in: wordEnd..<last + 1))
    }

    /// Whether nothing is missing at the end, as after an operator.
    var endsWithValue: Bool {
        guard let last = last(where: { !$0.isSpace }) else { return false }
        return last.isLetter || last.isDigit || !last.parts.isEmpty
    }

    /// Whether a plus or minus belongs to what is after it, rather than being between two terms.
    func isSign(at index: Int, in vocabulary: MathVocabulary) -> Bool {
        guard let last = lastNonSpaceIndex(before: index) else { return true }
        if self[last].isSymbol(in: "+-*=<>≤≥,;:{(") { return true }
        return endsWithKeyword(at: last + 1, in: vocabulary) || endsWithFunction(at: index, in: vocabulary)
    }

    /// Whether what comes at an index would be multiplied with something before it, or belong to a
    /// function before it.
    func isInTerm(at index: Int, in vocabulary: MathVocabulary) -> Bool {
        guard let last = lastNonSpaceIndex(before: index) else { return false }
        guard let symbol = self[last].symbol else { return true }
        switch symbol {
        case "+", "-": return isSign(at: last, in: vocabulary) && isInTerm(at: last, in: vocabulary)
        case "=", "<", ">", "≤", "≥", ",", ";", ":", "{", "}", "(", ")", "|": return false
        default: return !endsWithKeyword(at: last + 1, in: vocabulary)
        }
    }

    /// Where the product that ends before an index starts. A sign in front of it isn't part of it.
    func termStart(before end: Int, in vocabulary: MathVocabulary) -> Int {
        var start = end
        while start > 0, self[start - 1].isSpace || isInTerm(at: start, in: vocabulary) {
            start = self[start - 1].isLetter ? word(before: start).lowerBound : start - 1
        }
        while start < end, self[start].isSpace { start += 1 }
        return start
    }
}

nonisolated extension MathRow {
    /// Without parentheses around all of it, which a fraction or exponent makes unnecessary.
    var withoutParentheses: MathRow {
        if atoms.count == 1, case .fenced(.parentheses, let content) = atoms[0] { content } else { self }
    }

    var trimmed: MathRow {
        guard let first = atoms.firstIndex(where: { !$0.isSpace }),
              let last = atoms.lastIndex(where: { !$0.isSpace }) else { return MathRow() }
        return MathRow(Array(atoms[first...last]))
    }

    /// A fraction, or one in parentheses. In plain text, a fraction needs parentheses to be multiplied
    /// with something before it, so real ones get another pair.
    var isOnlyFraction: Bool {
        guard atoms.count == 1 else { return false }
        return switch atoms[0] {
        case .fraction: true
        case .fenced(.parentheses, let content): content.isOnlyFraction
        default: false
        }
    }

    /// Whether an exponent after this applies to all of it.
    var isSingleFactor: Bool {
        if !atoms.isEmpty, atoms.allSatisfy(\.isDigit) { return true }
        guard atoms.count == 1 else { return false }
        return switch atoms[0] {
        case .symbol, .root, .fenced: true
        case .fraction, .exponent: false
        }
    }
}

// MARK: - Plain text

nonisolated extension MathRow {
    /// What the parser reads. Has the same value as it looks like.
    func text(in vocabulary: MathVocabulary) -> String {
        var output = "", index = 0, wasPart = false
        /// Keeps names and numbers of different parts from running together.
        func add(_ text: String, isPart: Bool = true) {
            if isPart || wasPart, let last = output.last, let first = text.first,
               last.isLetter && (first.isLetter || first.isNumber)
                || (last.isNumber || last == ".") && (first.isNumber || first == ".") {
                output += " "
            }
            output += text
            wasPart = isPart
        }

        while index < atoms.count {
            let isBeforeExponent = atoms[(index + 1)...].first { !$0.isSpace }?.isExponent == true
            switch atoms[index] {
            case .symbol(let symbol) where symbol.isLetter:
                let end = atoms[index...].firstIndex { !$0.isLetter } ?? atoms.count
                let word = atoms.string(in: index..<end)
                index = end
                if end < atoms.count, atoms[end] == .exponent(.inverse),
                   let name = vocabulary.names(in: word).last, name.isInvertible {
                    add(word.dropLast(name.text.count) + "a" + name.text.lowercased(), isPart: false)
                    wasPart = true
                    index += 1
                } else {
                    add(word, isPart: false)
                }
                continue
            case .symbol(let symbol):
                add(String(symbol), isPart: false)
            case .fraction(let top, let bottom):
                let text = top.text(in: vocabulary, isPlain: top.isPlainNumerator(in: vocabulary)) + "/"
                    + bottom.text(in: vocabulary, isPlain: bottom.isPlainDenominator)
                add(atoms.isInTerm(at: index, in: vocabulary) || isBeforeExponent ? "(\(text))" : text)
            case .exponent(let row):
                let isPlain = row.atoms.count == 1 && row.atoms[0].isLetter
                    || !row.atoms.isEmpty && row.atoms.allSatisfy(\.isDigit)
                add("^" + row.text(in: vocabulary, isPlain: isPlain))
            case .root(let root, let row):
                add("\(root.rawValue)(\(row.text(in: vocabulary)))")
            case .fenced(let fence, let row):
                let needsAnother = fence == .parentheses && row.isOnlyFraction && !isBeforeExponent
                    && atoms.isInTerm(at: index, in: vocabulary)
                    && !atoms.endsWithFunction(at: index, in: vocabulary)
                add("\(fence.rawValue)(\(row.text(in: vocabulary, isPlain: !needsAnother)))")
            }
            index += 1
        }
        return output
    }

    private func text(in vocabulary: MathVocabulary, isPlain: Bool) -> String {
        let text = text(in: vocabulary)
        return isPlain ? text : "(\(text))"
    }

    /// Whether all of it is divided without parentheses, as in `2x^2/3`.
    private func isPlainNumerator(in vocabulary: MathVocabulary) -> Bool {
        guard let first = atoms.first, !first.isExponent, withoutParentheses == self else { return false }
        return !atoms.endsWithFunction(at: atoms.count, in: vocabulary) && atoms.allSatisfy { atom in
            switch atom {
            case .symbol: atom.isLetter || atom.isDigit
            case .fraction: false
            case .exponent, .root, .fenced: true
            }
        }
    }

    /// Whether something is divided by all of it without parentheses, as in `1/x^2`.
    private var isPlainDenominator: Bool {
        guard withoutParentheses == self else { return false }
        let base = MathRow(atoms.last?.isExponent == true ? atoms.dropLast() : atoms)
        return base.isSingleFactor && base.atoms.allSatisfy { $0.symbol == nil || $0.isLetter || $0.isDigit }
    }

    /// The exponent of `sin⁻¹`.
    static let inverse = MathRow([.symbol("-"), .symbol("1")])
}

nonisolated extension MathName {
    /// What it looks like.
    var title: String { Self.titles[text.lowercased()] ?? text }

    /// Those that can be written right after the name, as in `log2`.
    static let logarithmBases: Set = ["2", "10"]

    /// Of functions that are called something else in plain text.
    static let titles = ["re": "Re", "im": "Im"]

    private static let invertible = ["sin", "cos", "tan", "sec", "csc", "cot"]

    /// Whether an exponent of −1 means the inverse function, which is `asin` in plain text.
    var isInvertible: Bool { kind == .function && Self.invertible.contains(text.lowercased()) }

    /// The function that this is the inverse of.
    var inverted: String? {
        guard kind == .function else { return nil }
        return Self.invertible.first { ["a" + $0, "arc" + $0].contains(text.lowercased()) }
    }
}
