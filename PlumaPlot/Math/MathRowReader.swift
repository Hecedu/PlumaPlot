//
//  MathRowReader.swift
//  PlumaPlot
//

import Foundation

nonisolated extension MathRow {
    /// Reads plain text or LaTeX. What makes no sense is kept, symbol by symbol.
    ///
    /// - Parameter isPasted: Whether to read `|x|` as well. The app doesn't, so it stays as it is in a row.
    init(reading text: String, isPasted: Bool = false, in vocabulary: MathVocabulary = .real) {
        var text = String(text.map { $0.isWhitespace ? " " : $0 })
        let isLaTeX = [#"\"#, "^{", "_{"].contains { text.contains($0) }
        if isLaTeX { text = LaTeX.simplified(text) }
        if isLaTeX || isPasted { text = LaTeX.withPairedBars(text) }
        text = vocabulary.withTypedLetters(text)
        guard text.utf8.count <= 2 * MathExpression.maximumLength else {
            // Too long for a function, and maybe too deep to read.
            self.init(text.map { .symbol(MathRowReader.signs[$0] ?? $0) })
            return
        }
        var reader = MathRowReader(text, vocabulary)
        self.init(reader.atoms(to: reader.characters.count))
    }
}

/// Follows the same rules as the parser about what belongs to what, but never fails.
private nonisolated struct MathRowReader {
    static let signs: [Character: Character] = [
        "−": "-", "–": "-", "—": "-", "×": "*", "·": "*", "⋅": "*",
    ]
    private static let fences: [Character: MathFence] = [
        "(": .parentheses, "⌊": .floor, "⌈": .ceiling, LaTeX.barOpening: .bars,
    ]
    private static let closings: [Character: Character] = [
        ")": "(", "⌋": "⌊", "⌉": "⌈", LaTeX.barClosing: LaTeX.barOpening,
        LaTeX.groupClosing: LaTeX.groupOpening,
    ]

    let characters: [Character]
    private let vocabulary: MathVocabulary
    private var position = 0
    /// Where the bracket that starts at an index is closed.
    private let closingIndices: [Int: Int]

    init(_ text: String, _ vocabulary: MathVocabulary) {
        self.vocabulary = vocabulary
        characters = Array(text)
        var openings: [Character: [Int]] = [:], closingIndices: [Int: Int] = [:]
        for (index, character) in characters.enumerated() {
            if Self.closings.values.contains(character) {
                openings[character, default: []].append(index)
            } else if let opening = Self.closings[character], let start = openings[opening]?.popLast() {
                closingIndices[start] = index
            }
        }
        self.closingIndices = closingIndices
    }

    // MARK: Characters

    private func character(at index: Int, before end: Int) -> Character? {
        index < end ? characters[index] : nil
    }

    /// The next character that isn't a space, and where it is.
    private func upcoming(before end: Int) -> (character: Character, index: Int)? {
        characters[position..<end].firstIndex { $0 != " " }.map { (characters[$0], $0) }
    }

    private func upcomingExponent(before end: Int) -> (character: Character, index: Int)? {
        upcoming(before: end).flatMap { "^²³".contains($0.character) ? $0 : nil }
    }

    private func names(before end: Int) -> [MathName] {
        vocabulary.names(in: String(characters[position..<end].prefix { $0.isLetter }))
    }

    /// What is in the brackets that open at an index, if they are closed.
    private mutating func content(ofBracketsAt start: Int, before end: Int) -> MathRow? {
        guard let close = closingIndices[start], close < end else { return nil }
        position = start + 1
        let row = MathRow(atoms(to: close))
        position = close + 1
        return row
    }

    // MARK: Rows

    mutating func atoms(to end: Int) -> [MathAtom] {
        var atoms: [MathAtom] = []
        while position < end { readNext(into: &atoms, end) }
        return atoms
    }

    private mutating func readNext(into atoms: inout [MathAtom], _ end: Int) {
        let character = characters[position]
        switch character {
        case _ where character.isLetter:
            readWord(into: &atoms, end)
        case " " where isSeparator(after: atoms.last, end):
            position += 1
        case "^", "²", "³":
            atoms.append(.exponent(exponent(end)))
        case "/", "÷":
            position += 1
            let start = atoms.termStart(before: atoms.count, in: vocabulary)
            let top = MathRow(Array(atoms[start...])).trimmed.withoutParentheses
            atoms.removeSubrange(start...)
            atoms.append(.fraction(top, operand(end)))
        case "(":
            guard let content = content(ofBracketsAt: position, before: end) else { fallthrough }
            if content.isOnlyFraction, upcomingExponent(before: end) == nil,
               atoms.isInTerm(at: atoms.count, in: vocabulary),
               !atoms.endsWithFunction(at: atoms.count, in: vocabulary) {
                atoms += content.atoms
            } else {
                atoms.append(.fenced(.parentheses, content))
            }
        default:
            if readSymbolWithContent(into: &atoms, end) { return }
            position += 1
            if "<>".contains(character), self.character(at: position, before: end) == "=" {
                position += 1
                atoms.append(.symbol(character == "<" ? "≤" : "≥"))
            } else if [LaTeX.barOpening, LaTeX.barClosing].contains(character) {
                atoms.append(.symbol("|"))
            } else if !LaTeX.placeholders.contains(character) {
                atoms.append(.symbol(Self.signs[character] ?? character))
            }
        }
    }

    /// Whether a space only keeps two parts from running together, as in `x^a x`. `text` adds it again.
    private func isSeparator(after last: MathAtom?, _ end: Int) -> Bool {
        guard last?.parts.isEmpty == false, position > 0,
              let next = character(at: position + 1, before: end) else { return false }
        let previous = characters[position - 1]
        return previous.isLetter && (next.isLetter || next.isNumber)
            || previous.isPartOfNumber && next.isPartOfNumber
    }

    private mutating func readWord(into atoms: inout [MathAtom], _ end: Int) {
        let names = names(before: end)
        let isReadable = vocabulary.canRead(names)
        for (index, name) in names.enumerated() {
            if index == names.count - 1, readBracketed(name, into: &atoms, end) { return }
            read(name, isReadable: isReadable, into: &atoms)
        }
    }

    /// - Parameter isReadable: Whether the word is math, rather than the name of a function.
    private mutating func read(_ name: MathName, isReadable: Bool, into atoms: inout [MathAtom]) {
        position += name.text.count
        if isReadable, let inverted = name.inverted {
            atoms += inverted.map(MathAtom.symbol) + [.exponent(.inverse)]
        } else if isReadable, name.kind == .constant, let symbol = MathAtom.named[name.text.lowercased()] {
            atoms.append(symbol)
        } else {
            atoms += name.text.map(MathAtom.symbol)
        }
    }

    /// Reads names with a symbol, such as `sqrt(x)`. Not without parentheses, as in `sqrt x`.
    private mutating func readBracketed(
        _ name: MathName, into atoms: inout [MathAtom], _ end: Int
    ) -> Bool {
        let key = name.text.lowercased()
        guard name.kind == .function,
              let start = characters[(position + key.count)..<end].firstIndex(where: { $0 != " " }),
              characters[start] == "(", var symbol = MathAtom.named[key],
              let content = content(ofBracketsAt: start, before: end)
        else { return false }
        // As above, for `x sqrt(x)`.
        if atoms.count > 1, atoms[atoms.count - 1].isSpace, atoms[atoms.count - 2].isLetter {
            atoms.removeLast()
        }
        symbol.parts = [content]
        atoms.append(symbol)
        return true
    }

    /// Puts parentheses around what the last function is of, as in `\sin\phi\frac{1}{2}`. The parser would
    /// take the fraction for a part of it otherwise. Not for a plain number, as in `\sin 2\pi\frac{x}{3}`.
    private func closeArgument(in atoms: inout [MathAtom]) {
        var start = atoms.count
        while !atoms.endsWithFunction(at: start, in: vocabulary) {
            // Only what the parser would take for one product.
            guard atoms.isInTerm(at: start, in: vocabulary),
                  let last = atoms.lastNonSpaceIndex(before: start), !atoms[last].isSymbol(in: "*/")
            else { return }
            start = last
        }
        let argument = MathRow(Array(atoms[start...])).trimmed
        if case .fenced(.parentheses, _) = argument.atoms.first { return }
        guard hasVariable(argument) else { return }
        atoms.replaceSubrange(start..., with: [.fenced(.parentheses, argument)])
    }

    private func hasVariable(_ row: MathRow) -> Bool {
        String(row.atoms.map { $0.symbol ?? " " }).split { !$0.isLetter }.contains { word in
            vocabulary.names(in: String(word)).contains { $0.kind == .variable }
        } || row.atoms.contains { $0.parts.contains(where: hasVariable) }
    }

    /// Reads symbols with something inside, but not parentheses.
    private mutating func readSymbolWithContent(into atoms: inout [MathAtom], _ end: Int) -> Bool {
        let start = position, character = characters[position]
        switch character {
        case "√", "∛":
            position += 1
            guard let (next, index) = upcoming(before: end), next == "(",
                  let content = content(ofBracketsAt: index, before: end)
            else { break }
            atoms.append(.root(character == "√" ? .square : .cube, content))
            return true
        case LaTeX.fraction:
            position += 1
            closeArgument(in: &atoms)
            let top = argument(end)
            atoms.append(.fraction(top, argument(end)))
            return true
        case LaTeX.root:
            position += 1
            var index = "2"
            if self.character(at: position, before: end) == "[",
               let close = characters[position..<end].firstIndex(of: "]") {
                index = String(characters[(position + 1)..<close]).filter { $0 != " " }
                position = close + 1
            }
            let content = argument(end)
            if index == "2" || index == "3" {
                atoms.append(.root(index == "2" ? .square : .cube, content))
            } else {
                atoms.append(.fenced(.parentheses, content))
                atoms.append(.exponent(MathRow([
                    .fraction(MathRow([.symbol("1")]), MathRow(index.map(MathAtom.symbol)))
                ])))
            }
            return true
        case LaTeX.overline:
            position += 1
            atoms.append(.fenced(.overline, argument(end)))
            return true
        case LaTeX.groupOpening:
            guard let content = content(ofBracketsAt: position, before: end) else { break }
            atoms += content.atoms
            return true
        default:
            guard let fence = Self.fences[character], fence != .parentheses,
                  let content = content(ofBracketsAt: position, before: end) else { break }
            atoms.append(.fenced(fence, content))
            return true
        }
        position = start
        return false
    }

    /// What follows a command: a group, or a single character.
    private mutating func argument(_ end: Int) -> MathRow {
        guard let (character, index) = upcoming(before: end) else { return MathRow() }
        if character == LaTeX.groupOpening {
            return content(ofBracketsAt: index, before: end) ?? MathRow()
        }
        guard character.isLetter || character.isPartOfNumber else { return MathRow() }
        position = index + 1
        return MathRow([.symbol(character)])
    }

    // MARK: Operands

    private mutating func exponent(_ end: Int) -> MathRow {
        let character = characters[position]
        position += 1
        guard character != "^" else { return operand(end) }
        var atoms: [MathAtom] = [.symbol(character == "²" ? "2" : "3")]
        readExponent(into: &atoms, end)
        return MathRow(atoms)
    }

    /// Powers group to the right, so there is only one.
    private mutating func readExponent(into atoms: inout [MathAtom], _ end: Int) {
        guard let (_, index) = upcomingExponent(before: end) else { return }
        position = index
        atoms.append(.exponent(exponent(end)))
    }

    /// What an exponent or the bottom of a fraction has. Empty if there is nothing.
    private mutating func operand(_ end: Int) -> MathRow {
        var atoms: [MathAtom] = []
        readOperand(into: &atoms, end)
        return MathRow(atoms).withoutParentheses
    }

    private mutating func readOperand(into atoms: inout [MathAtom], _ end: Int) {
        while let (character, index) = upcoming(before: end),
              case let sign = Self.signs[character] ?? character, "+-".contains(sign) {
            atoms.append(.symbol(sign))
            position = index + 1
        }
        readFactor(into: &atoms, end)
    }

    private mutating func readFactor(into atoms: inout [MathAtom], _ end: Int) {
        guard let (character, start) = upcoming(before: end) else { return }
        let count = atoms.count, oldPosition = position
        position = start
        switch character {
        case _ where character.isPartOfNumber:
            let digits = characters[position..<end].prefix(while: \.isPartOfNumber)
            atoms += digits.map(MathAtom.symbol)
            position += digits.count
        case _ where character.isLetter:
            let names = names(before: end)
            guard let name = names.first, name.kind != .keyword else { break }
            if names.count == 1, readBracketed(name, into: &atoms, end) { break }
            read(name, isReadable: vocabulary.canRead(names), into: &atoms)
            if name.kind == .function { readArgument(of: name, into: &atoms, end) }
        case "(", LaTeX.groupOpening:
            if let content = content(ofBracketsAt: position, before: end) {
                atoms.append(.fenced(.parentheses, content))
            }
        case "√", "∛":
            if readSymbolWithContent(into: &atoms, end) { break }
            position += 1
            atoms.append(.symbol(character))
            readArgument(of: nil, into: &atoms, end)
        default:
            _ = readSymbolWithContent(into: &atoms, end)
        }
        if atoms.count == count {
            position = oldPosition
        } else {
            readExponent(into: &atoms, end)
        }
    }

    /// In parentheses, or up to the next operator or function.
    private mutating func readArgument(
        of name: MathName?, into atoms: inout [MathAtom], _ end: Int
    ) {
        if name?.text.lowercased() == "log" {
            let base = characters[position..<end].prefix { ("0"..."9").contains($0) }
            if MathName.logarithmBases.contains(String(base)) {
                atoms += base.map(MathAtom.symbol)
                position += base.count
            }
        }
        readExponentOfFunction(into: &atoms, end)
        guard let (next, start) = upcoming(before: end) else { return }
        if next == "(" {
            guard let content = content(ofBracketsAt: start, before: end) else { return }
            atoms.append(.fenced(.parentheses, content))
            return
        }
        // Space is only needed after letters, but looks better in any case.
        atoms.append(.symbol(" "))
        readOperand(into: &atoms, end)
        while let (next, start) = upcoming(before: end), next == "(" || next.isLetter {
            if next == "(", closingIndices[start].map({ $0 >= end }) ?? true { return }
            let hasSpace = start > position, oldPosition = position
            position = start
            if next.isLetter, [.function, .keyword].contains(names(before: end).first?.kind) {
                position = oldPosition
                return
            }
            if hasSpace { atoms.append(.symbol(" ")) }
            readFactor(into: &atoms, end)
        }
    }

    /// Only numbers, as in `sin^2(x)`.
    private mutating func readExponentOfFunction(into atoms: inout [MathAtom], _ end: Int) {
        guard let (character, index) = upcomingExponent(before: end) else { return }
        position = index + 1
        guard character == "^" else {
            atoms.append(.exponent(MathRow([.symbol(character == "²" ? "2" : "3")])))
            return
        }
        guard let (next, start) = upcoming(before: end), next.isPartOfNumber else {
            position = index
            return
        }
        position = start
        let digits = characters[position..<end].prefix(while: \.isPartOfNumber)
        position += digits.count
        atoms.append(.exponent(MathRow(digits.map(MathAtom.symbol))))
    }
}

// MARK: - LaTeX

/// Replaces the commands of LaTeX by characters.
private nonisolated enum LaTeX {
    // For private use, so they can't be typed.
    static let fraction: Character = "\u{E000}"
    static let root: Character = "\u{E001}"
    static let groupOpening: Character = "\u{E002}"
    static let groupClosing: Character = "\u{E003}"
    static let barOpening: Character = "\u{E004}"
    static let barClosing: Character = "\u{E005}"
    static let overline: Character = "\u{E006}"
    static let placeholders: Set = [
        fraction, root, groupOpening, groupClosing, barOpening, barClosing, overline,
    ]

    /// Those with a symbol. Others are taken for the name of a function.
    private static let commands: [String: String] = [
        "frac": String(fraction), "dfrac": String(fraction), "tfrac": String(fraction),
        "cfrac": String(fraction), "sqrt": String(root), "bar": String(overline),
        "overline": String(overline),
        "cdot": "*", "times": "*", "ast": "*", "div": "/",
        "le": "≤", "leq": "≤", "leqslant": "≤", "ge": "≥", "geq": "≥", "geqslant": "≥",
        "lt": "<", "gt": ">",
        "pi": "π", "tau": "τ", "theta": "θ", "vartheta": "θ",
        "rho": "ρ", "varrho": "ρ", "phi": "φ", "varphi": "φ",
        "lfloor": "⌊", "rfloor": "⌋", "lceil": "⌈", "rceil": "⌉",
        "lvert": String(barOpening), "rvert": String(barClosing), "vert": "|",
        "lbrace": "{", "rbrace": "}",
        "left": "", "right": "", "big": "", "bigl": "", "bigr": "", "Big": "", "Bigl": "", "Bigr": "",
        "displaystyle": "", "operatorname": "", "mathrm": "", "text": "", "textrm": "", "mathit": "",
        "quad": " ", "qquad": " ",
        ",": "", ";": " ", ":": " ", "!": "", " ": " ", "{": "{", "}": "}", "|": "|",
    ]

    static func simplified(_ text: String) -> String {
        var output = "", rest = text[...]
        while let character = rest.popFirst() {
            switch character {
            case "{": output.append(groupOpening)
            case "}": output.append(groupClosing)
            // `log_2` and names such as `x_1` go on without the line.
            case "$", "_": break
            case #"\"#:
                var name = String(rest.prefix { $0.isLetter && $0.isASCII })
                if name.isEmpty { name = String(rest.prefix(1)) }
                rest = rest.dropFirst(name.count)
                if name == "left" || name == "right" {
                    rest = rest.drop { $0 == " " }
                    if rest.first == "." { rest.removeFirst() }
                    if rest.first == "|" {
                        rest.removeFirst()
                        output.append(name == "left" ? barOpening : barClosing)
                    }
                }
                if let replacement = commands[name] {
                    output += replacement
                } else {
                    if output.last?.isLetter == true { output += " " }
                    output += name
                }
            default: output.append(character)
            }
        }
        return output
    }

    /// Tells the bars that open an absolute value from those that close one.
    static func withPairedBars(_ text: String) -> String {
        var output = "", depth = 0
        for character in text {
            guard character == "|" else { output.append(character); continue }
            let last = output.last { $0 != " " } ?? " "
            let isAfterValue = last.isLetter || last.isNumber
                || [")", "⌋", "⌉", "}", groupClosing, barClosing].contains(last)
            if depth > 0, isAfterValue {
                output.append(barClosing)
                depth -= 1
            } else {
                output.append(barOpening)
                depth += 1
            }
        }
        return output
    }
}
