//
//  MathRowTypesetter.swift
//  PlumaPlot
//

import CoreGraphics

/// Arranges math that is being edited. It looks like the same function when it isn't, except that empty
/// parts have some room.
nonisolated extension MathTypesetter {
    static func box(
        for row: MathRow, fontSize: CGFloat, in vocabulary: MathVocabulary = .real
    ) -> MathBox {
        MathTypesetter(baseSize: fontSize, vocabulary: vocabulary).row(row, path: [])
    }

    private func row(_ row: MathRow, path: [MathPosition.Step]) -> MathBox {
        let atoms = row.atoms
        var line = LineBuilder(em: em)
        var index = 0
        while index < atoms.count {
            index += add(atoms, at: index, to: &line, path: path)
        }
        var box = line.builder.box, cursorStops = line.cursorStops
        if atoms.isEmpty, !path.isEmpty {
            // Something to fill in.
            box = MathBox(width: 0.5 * em, ascent: 0.62 * em, descent: 0.06 * em)
            cursorStops = [box.width / 2]
        }
        box.rowLayouts.append(MathRowLayout(
            path: path, em: em, cursorStops: cursorStops, width: box.width, ascent: box.ascent,
            descent: box.descent, isEmpty: atoms.isEmpty
        ))
        return box
    }

    /// Adds a name, a number or a single symbol. Returns how many symbols that were.
    private func add(
        _ atoms: [MathAtom], at index: Int, to line: inout LineBuilder, path: [MathPosition.Step]
    ) -> Int {
        /// Sets the argument of a function apart, unless it is in parentheses.
        let argumentGap = atoms.endsWithFunction(at: index, in: vocabulary) && !atoms[index - 1].isSpace
            ? Self.thinSpace : 0
        func part(_ part: Int = 0) -> [MathPosition.Step] { path + [.init(atom: index, part: part)] }

        switch atoms[index] {
        case .symbol(let symbol) where symbol.isLetter:
            // A name is added after the ones before it in the same word.
            var start = atoms.word(before: index).lowerBound
            let end = atoms[index...].firstIndex { !$0.isLetter } ?? atoms.count
            let names = vocabulary.names(in: atoms.string(in: start..<end))
            guard let name = names.first(where: { name in
                start += name.text.count
                return start > index
            }) else { fallthrough }
            add(name, at: index, of: atoms, argumentGap: argumentGap, to: &line)
            return name.text.count
        case .symbol where atoms[index].isDigit:
            let end = atoms[index...].firstIndex { !$0.isDigit } ?? atoms.count
            if atoms.endsWithFunction(at: end, in: vocabulary) {
                // The base of a logarithm, with a stop for each digit.
                let base = row([space(0.04), smaller.text(atoms.string(in: index..<end))])
                let stops = (1...end - index).map { base.width * CGFloat($0) / CGFloat(end - index) }
                line.add(base, y: -drop(on: line.last), stops: stops)
                return end - index
            }
            line.skip(argumentGap)
            add(atoms.string(in: index..<end), to: &line)
            return end - index
        case .symbol(let symbol):
            add(symbol, at: index, of: atoms, to: &line)
        case .fraction(let top, let bottom):
            line.skip(argumentGap)
            line.add(fraction(
                fractionPart.row(top, path: part(0)), over: fractionPart.row(bottom, path: part(1))
            ))
        case .exponent(let row):
            let box = smaller.row(row, path: part())
            let base = line.last
            line.skip(0.04)
            line.add(box, y: rise(of: box, on: base))
            line.extendLast(by: 0.04)
        case .root(let root, let row):
            line.skip(argumentGap)
            line.add(rooted(self.row(row, path: part()), in: root))
        case .fenced(let fence, let row):
            if fence != .parentheses { line.skip(argumentGap) }
            line.add(fenced(self.row(row, path: part()), in: fence))
        }
        return 1
    }

    private func add(
        _ name: MathName, at index: Int, of atoms: [MathAtom], argumentGap: CGFloat,
        to line: inout LineBuilder
    ) {
        let hasSpaceBefore = index == 0 || atoms[index - 1].isSpace
        switch name.kind {
        case .variable, .constant:
            line.skip(argumentGap)
            add(name.text, isItalic: name.kind == .variable, to: &line)
        case .function:
            // As in `x sin x`.
            let isFactor = !hasSpaceBefore && atoms.isInTerm(at: index, in: vocabulary)
                && !atoms[index - 1].isSymbol(in: "+-*")
            line.skip(isFactor ? Self.thinSpace : argumentGap)
            add(name.title, to: &line)
        case .keyword:
            if index > 0 { line.skip(hasSpaceBefore ? 0.1 : 0.3) }
            add(name.text, to: &line)
            line.extendLast(by: 0.1)
        }
    }

    /// With a stop after each letter or digit.
    private func add(_ string: String, isItalic: Bool = false, to line: inout LineBuilder) {
        let widths = string.indices.dropFirst().map { text(String(string[..<$0]), isItalic: isItalic).width }
        let box = text(string, isItalic: isItalic)
        line.add(box, stops: widths + [box.width])
    }

    private func add(
        _ symbol: Character, at index: Int, of atoms: [MathAtom], to line: inout LineBuilder
    ) {
        // Exponents are set tight.
        let gap = switch symbol {
        case "=", "<", ">", "≤", "≥": style == .text ? Self.thickSpace : 0.1
        case "+", "-", "*": symbol != "*" && atoms.isSign(at: index, in: vocabulary) ? 0 : operatorSpace
        default: 0.0
        }
        if symbol == " " {
            // Next to a sign, there is some already.
            let isNextToSign = [index - 1, index + 1].contains {
                atoms.indices.contains($0) && atoms[$0].isSymbol(in: "=<>≤≥+-*,")
            }
            line.add(space(isNextToSign ? 0.05 : 0.25))
            return
        }
        line.skip(gap)
        line.add(text(["-": "−", "*": "⋅"][symbol] ?? String(symbol)))
        line.extendLast(by: ",;:".contains(symbol) ? 0.2 : gap)
    }
}

/// Puts boxes next to each other, and keeps track of the places between them.
private nonisolated struct LineBuilder {
    let em: CGFloat
    var builder = BoxBuilder()
    private(set) var cursorStops: [CGFloat] = [0]
    /// What an exponent goes on, as if it was on the baseline.
    private(set) var last = MathBox()

    mutating func skip(_ ems: CGFloat) {
        builder.width += ems * em
    }

    /// Adds room that belongs to the last symbol, so the cursor goes after it.
    mutating func extendLast(by ems: CGFloat) {
        skip(ems)
        cursorStops[cursorStops.count - 1] = builder.width
    }

    /// - Parameter widths: The places inside of the box and at its end.
    mutating func add(_ box: MathBox, y: CGFloat = 0, stops widths: [CGFloat]? = nil) {
        let x = builder.width
        builder.add(box, x: x, y: y)
        cursorStops += (widths ?? [box.width]).map { x + $0 }
        // What is on a space goes on what is before it.
        if box.ascent + box.descent > 0 {
            last = box
            last.ascent += y
            last.descent -= y
        }
    }
}
