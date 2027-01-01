//
//  MathTypesetter.swift
//  PlumaPlot
//

import CoreGraphics
import CoreText
import Foundation

/// Typeset math, drawn as one path. The baseline is at y = 0, with y pointing up.
nonisolated struct MathBox: Equatable {
    var width: CGFloat = 0
    /// How far it extends above the baseline.
    var ascent: CGFloat = 0
    /// How far it extends below the baseline.
    var descent: CGFloat = 0
    var path: CGPath = CGMutablePath()
    /// Where the cursor can go. Only for math that is edited.
    var rowLayouts: [MathRowLayout] = []
}

/// A row of a box, and the places in it.
nonisolated struct MathRowLayout: Equatable {
    let path: [MathPosition.Step]
    /// The size of an em.
    let em: CGFloat
    /// The left end of its baseline.
    var origin = CGPoint.zero
    /// One more than there are symbols, from left to right, relative to the origin.
    let cursorStops: [CGFloat]
    let width: CGFloat
    let ascent: CGFloat
    let descent: CGFloat
    let isEmpty: Bool

    var frame: CGRect {
        CGRect(x: origin.x, y: origin.y - descent, width: width, height: ascent + descent)
    }
}

/// Arranges formulas the way TeX does. Distances are in ems unless noted otherwise.
nonisolated struct MathTypesetter {
    enum Style {
        case text, script, smallScript

        var scale: CGFloat {
            switch self {
            case .text: 1
            case .script: 0.7
            case .smallScript: 0.55
            }
        }

        var smaller: Style { self == .text ? .script : .smallScript }
    }

    /// The height of fraction bars and minus signs above the baseline.
    static let axis: CGFloat = 0.258
    static let ruleThickness: CGFloat = 0.06
    static let thinSpace: CGFloat = 0.167
    static let thickSpace: CGFloat = 0.278

    var style = Style.text
    let baseSize: CGFloat
    /// Fractions inside fractions get smaller; the outermost one doesn't.
    var isInFraction = false
    /// Only for math that is edited, as finished formulas already know what their names are.
    var vocabulary = MathVocabulary.real

    /// The size of an em.
    var em: CGFloat { baseSize * style.scale }
    /// Around plus, minus and times. Exponents are set tight.
    var operatorSpace: CGFloat { style == .text ? 0.222 : 0.08 }
    var smaller: MathTypesetter {
        var smaller = self
        smaller.style = style.smaller
        return smaller
    }

    static func box(for statement: MathStatement, fontSize: CGFloat) -> MathBox {
        MathTypesetter(baseSize: fontSize).statement(statement)
    }

    static func box(for syntax: MathSyntax, fontSize: CGFloat) -> MathBox {
        MathTypesetter(baseSize: fontSize).expression(syntax)
    }

    // MARK: Structure

    private func statement(_ statement: MathStatement) -> MathBox {
        switch statement {
        case .function(let expression):
            formula(expression.formula)
        case .polar(let polar):
            formula(polar.formula)
        case .parametric(let curve):
            tuples(curve.formula)
        case .points(let list):
            tuples(list.formula)
        case .slider(let slider):
            row(
                [equality([text(slider.name, isItalic: true)], slider.syntax)]
                    + (slider.condition.map { [space(0.6), condition($0)] } ?? [])
            )
        case .equation(let equation):
            comparison(equation.left, .equal, equation.right)
        case .relation(let relation):
            comparison(relation.left, .equal, relation.right)
        case .inequality(let inequality):
            comparison(inequality.left, inequality.sign, inequality.right)
        case .space(.function(let function)):
            formula(function.formula)
        case .space(.cylindrical(let function)):
            formula(function.formula)
        case .space(.spherical(let function)):
            formula(function.formula)
        case .space(.curve(let curve)):
            tuples(curve.formula)
        case .space(.surface(let surface)):
            tuples(surface.formula)
        case .space(.points(let list)):
            tuples(list.formula)
        case .space(.equation(let equation)):
            comparison(equation.left, .equal, equation.right)
        case .space(.inequality(let inequality)):
            comparison(inequality.left, inequality.sign, inequality.right)
        }
    }

    private func formula(_ formula: MathFormula) -> MathBox {
        equality(name(formula.name, parameter: formula.parameter), formula.body)
    }

    private func name(_ name: String, parameter: String?) -> [MathBox] {
        [text(name, isItalic: true)]
            + (parameter.map { [fenced(text($0, isItalic: true), in: .parentheses)] } ?? [])
    }

    private func equality(_ left: [MathBox], _ right: MathSyntax) -> MathBox {
        row(left + [spaced(.equal), expression(right)])
    }

    private func comparison(_ left: MathSyntax, _ sign: MathSign, _ right: MathSyntax) -> MathBox {
        row([expression(left), spaced(sign), expression(right)])
    }

    private func spaced(_ sign: MathSign) -> MathBox {
        row([space(Self.thickSpace), text(sign.rawValue), space(Self.thickSpace)])
    }

    /// Points, or the coordinates of a curve or surface.
    private func tuples(_ formula: TupleFormula) -> MathBox {
        let comma = row([text(","), space(0.25)])
        var boxes = formula.name.map { name($0, parameter: formula.parameter) + [spaced(.equal)] } ?? []
        for (index, tuple) in formula.tuples.enumerated() {
            if index > 0 { boxes.append(comma) }
            let parts = tuple.flatMap { [comma, expression($0)] }.dropFirst()
            boxes.append(fenced(row(Array(parts)), in: .parentheses))
        }
        if let condition = formula.condition { boxes += [space(0.6), self.condition(condition)] }
        return row(boxes)
    }

    private func expression(_ syntax: MathSyntax) -> MathBox {
        switch syntax {
        case .number(_, let digits):
            text(digits)
        case .constant(let name):
            text(MathAtom.named[name]?.symbol.map(String.init) ?? name)
        case .variable(let name), .slider(let name, _):
            text(name, isItalic: true)
        case .parentheses(let content):
            fenced(expression(content), in: .parentheses)
        case .positive(let operand):
            row([text("+"), expression(operand)])
        case .negative(let operand):
            row([text("−"), expression(operand)])
        case .sum(let left, let right):
            binary(left, "+", right)
        case .difference(let left, let right):
            binary(left, "−", right)
        case .product(let left, let right, isExplicit: true):
            binary(left, "⋅", right)
        case .product(let left, let right, isExplicit: false):
            row([
                expression(left),
                space(left.needsSpaceAfter || right.needsSpaceBefore ? Self.thinSpace : 0),
                expression(right),
            ])
        case .quotient(let numerator, let denominator):
            fraction(
                fractionPart.expression(numerator.withoutParentheses),
                over: fractionPart.expression(denominator.withoutParentheses)
            )
        case .power(let base, let exponent):
            scripts(on: expression(base), above: smaller.expression(exponent.withoutParentheses))
        case .call(let name, let power, let argument):
            call(name, power: power, argument: argument)
        case .pieces(let pieces):
            pieces.count == 1
                ? row([expression(pieces[0].value), space(0.6), condition(of: pieces[0])]) : cases(pieces)
        }
    }

    private func condition(of piece: MathPiece) -> MathBox {
        piece.condition.map(condition) ?? text("otherwise")
    }

    private func condition(_ condition: MathCondition) -> MathBox {
        var boxes = [text("for"), space(0.3)]
        for (index, condition) in condition.all.enumerated() {
            if index > 0 { boxes += [space(0.3), text("and"), space(0.3)] }
            boxes.append(expression(condition.sides[0]))
            for (sign, side) in zip(condition.signs, condition.sides.dropFirst()) {
                boxes += [spaced(sign), expression(side)]
            }
        }
        return row(boxes)
    }

    /// One part above the other, with a brace in front and the conditions below each other.
    private func cases(_ pieces: [MathPiece]) -> MathBox {
        let rows = pieces.map { (value: expression($0.value), condition: condition(of: $0)) }
        // Low rows are still as high as a line of text.
        let heights = rows.map { row in
            (
                ascent: max(row.value.ascent, row.condition.ascent, 0.7 * em),
                descent: max(row.value.descent, row.condition.descent, 0.2 * em)
            )
        }
        let gap = 0.4 * em
        let height = heights.map { $0.ascent + $0.descent }.reduce(0, +)
            + gap * CGFloat(rows.count - 1)
        let top = Self.axis * em + height / 2

        var builder = BoxBuilder()
        builder.add(stretched("{", from: top - height, to: top))
        let left = builder.width + 0.15 * em
        let conditionLeft = left + rows.map(\.value.width).max()! + 0.8 * em
        var y = top
        for (row, height) in zip(rows, heights) {
            y -= height.ascent
            builder.add(row.value, x: left, y: y)
            builder.add(row.condition, x: conditionLeft, y: y)
            y -= height.descent + gap
        }
        return builder.box
    }

    private func binary(_ left: MathSyntax, _ sign: String, _ right: MathSyntax) -> MathBox {
        let gap = space(operatorSpace)
        return row([expression(left), gap, text(sign), gap, expression(right)])
    }

    private func call(_ name: String, power: MathSyntax?, argument: MathSyntax) -> MathBox {
        let exponent = power.map { smaller.expression($0) }
        let content = argument.withoutParentheses

        let symbol: MathBox? = switch MathAtom.named[name] {
        case .root(let root, _): rooted(expression(content), in: root)
        case .fenced(let fence, _): fenced(expression(content), in: fence)
        default: nil
        }
        if let symbol { return scripts(on: symbol, above: exponent) }

        let base = name.hasPrefix("log") ? name.dropFirst(3) : ""
        let title = scripts(
            on: text(MathName.titles[name] ?? String(name.dropLast(base.count))),
            above: exponent,
            below: base.isEmpty ? nil : smaller.text(String(base))
        )
        let gap = if case .parentheses = argument { 0.0 } else { Self.thinSpace }
        return row([title, space(gap), expression(argument)])
    }

    // MARK: Arrangement

    func space(_ width: CGFloat) -> MathBox {
        MathBox(width: width * em)
    }

    func row(_ boxes: [MathBox]) -> MathBox {
        var builder = BoxBuilder()
        for box in boxes { builder.add(box, x: builder.width) }
        return builder.box
    }

    /// For the top and bottom of a fraction.
    var fractionPart: MathTypesetter {
        var part = isInFraction ? smaller : self
        part.isInFraction = true
        return part
    }

    func fraction(_ top: MathBox, over bottom: MathBox) -> MathBox {
        let rule = Self.ruleThickness * em, axis = Self.axis * em, gap = 0.14 * em
        let overhang = 0.1 * em, margin = 0.08 * em
        let ruleWidth = max(top.width, bottom.width) + 2 * overhang

        // Ordinary contents share common baselines; tall ones are pushed out to clear the bar.
        let rise = max(axis + rule / 2 + gap + top.descent, 0.58 * em)
        let drop = max(bottom.ascent + gap + rule / 2 - axis, 0.6 * em)

        var builder = BoxBuilder()
        builder.add(top, x: margin + (ruleWidth - top.width) / 2, y: rise)
        builder.add(bottom, x: margin + (ruleWidth - bottom.width) / 2, y: -drop)
        builder.fill(CGRect(x: margin, y: axis - rule / 2, width: ruleWidth, height: rule))
        builder.width = ruleWidth + 2 * margin
        return builder.box
    }

    /// With a line above.
    private func barred(_ content: MathBox) -> MathBox {
        let rule = Self.ruleThickness * em, margin = 0.04 * em
        var builder = BoxBuilder()
        builder.add(content, x: margin)
        builder.fill(CGRect(
            x: margin, y: content.ascent + 0.1 * em, width: content.width, height: rule
        ))
        builder.width = content.width + 2 * margin
        return builder.box
    }

    private func scripts(on base: MathBox, above: MathBox?, below: MathBox? = nil) -> MathBox {
        guard above != nil || below != nil else { return base }
        var builder = BoxBuilder()
        builder.add(base)
        let x = base.width + 0.04 * em
        if let above {
            builder.add(above, x: x, y: rise(of: above, on: base))
        }
        if let below {
            builder.add(below, x: x, y: -drop(on: base))
        }
        builder.width += 0.04 * em
        return builder.box
    }

    /// How far the baseline of an exponent is above that of its base.
    func rise(of exponent: MathBox, on base: MathBox) -> CGFloat {
        max(0.38 * em, base.ascent - 0.32 * em, exponent.descent + 0.2 * em)
    }

    /// How far the baseline of a lowered part is below that of its base.
    func drop(on base: MathBox) -> CGFloat { max(0.22 * em, base.descent) }

    /// Delimiters are centered on the axis and grow with their contents.
    func fenced(_ content: MathBox, in fence: MathFence) -> MathBox {
        let axis = Self.axis * em
        let reach = max(content.ascent - axis, content.descent + axis)
        // Slightly tall contents, such as a square, don't need taller delimiters.
        let half = max(0.47 * em, reach > 0.62 * em ? reach + 0.03 * em : 0)
        let frame = (bottom: axis - half, top: axis + half)

        var builder = BoxBuilder()
        switch fence {
        case .parentheses:
            builder.add(stretched("(", from: frame.bottom, to: frame.top))
            builder.add(content, x: builder.width)
            builder.add(stretched(")", from: frame.bottom, to: frame.top), x: builder.width)
        case .overline:
            return barred(content)
        case .bars, .floor, .ceiling:
            let rule = Self.ruleThickness * em, foot = 0.2 * em, margin = 0.08 * em
            let height = frame.top - frame.bottom
            let padding = fence == .bars ? 0.1 * em : foot
            let footY = fence == .floor ? frame.bottom : frame.top - rule

            builder.fill(CGRect(x: margin, y: frame.bottom, width: rule, height: height))
            builder.add(content, x: margin + rule + padding)
            let right = builder.width + padding
            builder.fill(CGRect(x: right, y: frame.bottom, width: rule, height: height))
            if fence != .bars {
                builder.fill(CGRect(x: margin, y: footY, width: rule + foot, height: rule))
                builder.fill(CGRect(x: right - foot, y: footY, width: rule + foot, height: rule))
            }
            builder.width = right + rule + margin
        }
        return builder.box
    }

    /// Stretching the outline vertically keeps the strokes from getting heavier.
    private func stretched(_ character: String, from bottom: CGFloat, to top: CGFloat) -> MathBox {
        let glyph = text(character)
        let ink = glyph.path.boundingBoxOfPath
        guard !ink.isEmpty else { return glyph }
        let stretch = (top - bottom) / ink.height
        let widening = (1 + 0.2 * (stretch - 1)).clamped(to: 1...1.6)

        var builder = BoxBuilder()
        builder.path.addPath(glyph.path, transform: CGAffineTransform(
            a: widening, b: 0, c: 0, d: stretch, tx: 0, ty: bottom - ink.minY * stretch
        ))
        builder.width = glyph.width * widening
        builder.ascent = top
        builder.descent = -bottom
        return builder.box
    }

    func rooted(_ content: MathBox, in root: MathRoot) -> MathBox {
        let rule = Self.ruleThickness * em, gap = 0.12 * em
        // Short contents such as `x` get the same root sign as digits.
        let top = max(content.ascent, 0.62 * em) + gap + rule
        let bottom = -max(content.descent, 0.04 * em) - 0.04 * em
        let height = top - bottom
        let hook = bottom + min(0.55 * height, 0.6 * em)

        var builder = BoxBuilder()
        var left = 0.06 * em
        if root == .cube {
            let box = MathTypesetter(style: .smallScript, baseSize: baseSize).text("3")
            builder.add(box, x: left, y: hook + 0.1 * em)
            left = max(left, left + box.width - 0.16 * em)
        }

        // A hairline up, a heavy stroke down, and a thin one up to the bar.
        let valley = left + 0.3 * em
        let peak = valley + 0.26 * em + min(0.04 * height, 0.12 * em)
        let end = peak + 0.08 * em + content.width + 0.08 * em
        builder.path.addLines(between: [
            CGPoint(x: left, y: hook - 0.07 * em),
            CGPoint(x: left + 0.15 * em, y: hook),
            CGPoint(x: valley + 0.01 * em, y: bottom + 0.17 * em),
            CGPoint(x: peak - 0.02 * em, y: top),
            CGPoint(x: end, y: top),
            CGPoint(x: end, y: top - rule),
            CGPoint(x: peak + 0.025 * em, y: top - rule),
            CGPoint(x: valley + 0.03 * em, y: bottom),
            CGPoint(x: valley - 0.03 * em, y: bottom),
            CGPoint(x: left + 0.09 * em, y: hook - 0.07 * em),
            CGPoint(x: left + 0.02 * em, y: hook - 0.1 * em),
        ])
        builder.path.closeSubpath()
        builder.ascent = max(builder.ascent, top)
        builder.descent = max(builder.descent, -bottom)
        builder.add(content, x: peak + 0.08 * em)
        builder.width = end + 0.06 * em
        return builder.box
    }

    // MARK: Text

    func text(_ string: String, isItalic: Bool = false) -> MathBox {
        let name = isItalic ? "STIXTwoText-Italic" : "STIXTwoMath-Regular"
        let font = CTFontCreateWithName(name as CFString, em, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(
            string: string,
            attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]
        ))

        var builder = BoxBuilder()
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            // Letters missing from the font arrive in a substitute.
            let attributes = CTRunGetAttributes(run) as NSDictionary
            let runFont = attributes[kCTFontAttributeName as String] as! CTFont
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetPositions(run, CFRange(), &positions)
            for (glyph, position) in zip(glyphs, positions) {
                guard let outline = CTFontCreatePathForGlyph(runFont, glyph, nil) else { continue }
                builder.path.addPath(outline, transform: CGAffineTransform(
                    translationX: position.x, y: position.y
                ))
            }
        }
        builder.width = CTLineGetTypographicBounds(line, nil, nil, nil)
        let ink = builder.path.boundingBoxOfPath
        if !ink.isEmpty {
            builder.ascent = max(0, ink.maxY)
            builder.descent = max(0, -ink.minY)
            // Italics such as f lean past their advance, into whatever follows.
            builder.width = max(builder.width, ink.maxX + 0.02 * em)
        }
        return builder.box
    }
}

/// Collects boxes and shapes, growing to contain them.
nonisolated struct BoxBuilder {
    let path = CGMutablePath()
    var rowLayouts: [MathRowLayout] = []
    var width: CGFloat = 0
    var ascent: CGFloat = 0
    var descent: CGFloat = 0

    var box: MathBox {
        MathBox(width: width, ascent: ascent, descent: descent, path: path, rowLayouts: rowLayouts)
    }

    mutating func add(_ box: MathBox, x: CGFloat = 0, y: CGFloat = 0) {
        path.addPath(box.path, transform: CGAffineTransform(translationX: x, y: y))
        rowLayouts += box.rowLayouts.map { layout in
            var layout = layout
            layout.origin.x += x
            layout.origin.y += y
            return layout
        }
        width = max(width, x + box.width)
        ascent = max(ascent, box.ascent + y)
        descent = max(descent, box.descent - y)
    }

    mutating func fill(_ rect: CGRect) {
        path.addRect(rect)
        width = max(width, rect.maxX)
        ascent = max(ascent, rect.maxY)
        descent = max(descent, -rect.minY)
    }
}

// MARK: - Spacing

private nonisolated extension MathSyntax {
    /// Whether an implicit factor after this one would run into it, as in `sin x cos x`.
    var needsSpaceAfter: Bool {
        switch self {
        case .product(_, let right, _): right.needsSpaceAfter
        case .negative(let operand), .positive(let operand): operand.needsSpaceAfter
        case .call(let name, _, let argument):
            if case .parentheses = argument { false } else { MathAtom.named[name] == nil }
        default: false
        }
    }

    /// Whether this starts with a name that would run into the factor before it, as in `x sin x`.
    var needsSpaceBefore: Bool {
        switch self {
        case .call(let name, _, _): MathAtom.named[name] == nil
        case .power(let base, _): base.needsSpaceBefore
        default: false
        }
    }
}
