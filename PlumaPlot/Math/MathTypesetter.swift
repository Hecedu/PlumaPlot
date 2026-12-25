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
}

/// Arranges formulas the way TeX does. Distances are in ems unless noted otherwise.
nonisolated struct MathTypesetter {
    private enum Style {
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

    private enum Fence {
        case parentheses, bars, floor, ceiling
    }

    /// The height of fraction bars and minus signs above the baseline.
    private static let axis: CGFloat = 0.258
    private static let ruleThickness: CGFloat = 0.06
    private static let thinSpace: CGFloat = 0.167
    private static let mediumSpace: CGFloat = 0.222
    private static let thickSpace: CGFloat = 0.278

    private let style: Style
    private let baseSize: CGFloat
    /// Fractions inside fractions get smaller; the outermost one doesn't.
    private let isInFraction: Bool

    /// The size of an em.
    private var em: CGFloat { baseSize * style.scale }
    private var smaller: MathTypesetter {
        MathTypesetter(style: style.smaller, baseSize: baseSize, isInFraction: isInFraction)
    }

    static func box(for formula: MathFormula, fontSize: CGFloat) -> MathBox {
        MathTypesetter(style: .text, baseSize: fontSize, isInFraction: false).formula(formula)
    }

    static func box(for statement: MathStatement, fontSize: CGFloat) -> MathBox {
        let setter = MathTypesetter(style: .text, baseSize: fontSize, isInFraction: false)
        return switch statement {
        case .function(let expression):
            setter.formula(expression.formula)
        case .polar(let polar):
            setter.formula(polar.formula)
        case .parametric(let curve):
            setter.pairs(
                [curve.pair], name: curve.name, parameter: curve.parameter,
                condition: curve.condition
            )
        case .points(let list):
            setter.pairs(list.pairs, name: list.name)
        case .slider(let slider):
            setter.row(
                [setter.equality([setter.text(slider.name, isItalic: true)], slider.syntax)]
                    + (slider.condition.map { [setter.space(0.6), setter.condition($0)] } ?? [])
            )
        case .equation(let equation):
            setter.equality([setter.expression(equation.left)], equation.right)
        case .relation(let relation):
            setter.equality([setter.expression(relation.left)], relation.right)
        case .inequality(let inequality):
            setter.equality(
                [setter.expression(inequality.left)], sign: inequality.sign.rawValue,
                inequality.right
            )
        }
    }

    static func box(for syntax: MathSyntax, fontSize: CGFloat) -> MathBox {
        MathTypesetter(style: .text, baseSize: fontSize, isInFraction: false).expression(syntax)
    }

    // MARK: Structure

    private func formula(_ formula: MathFormula) -> MathBox {
        equality(name(formula.name, parameter: formula.parameter), formula.body)
    }

    private func name(_ name: String, parameter: String?) -> [MathBox] {
        let parameter = parameter.map { fenced(text($0, isItalic: true), in: .parentheses) }
        return [text(name, isItalic: true)] + (parameter.map { [$0] } ?? [])
    }

    private func equality(
        _ left: [MathBox], sign: String = "=", _ right: MathSyntax
    ) -> MathBox {
        row(left + [spaced(sign), expression(right)])
    }

    private func spaced(_ sign: String) -> MathBox {
        row([space(Self.thickSpace), text(sign), space(Self.thickSpace)])
    }

    /// Points, or the coordinates of a curve.
    private func pairs(
        _ pairs: [MathPair], name: String?, parameter: String? = nil,
        condition: MathCondition? = nil
    ) -> MathBox {
        let comma = row([text(","), space(0.25)])
        var boxes = name.map { self.name($0, parameter: parameter) + [spaced("=")] } ?? []
        for (index, pair) in pairs.enumerated() {
            if index > 0 { boxes.append(comma) }
            let content = row([expression(pair.x), comma, expression(pair.y)])
            boxes.append(fenced(content, in: .parentheses))
        }
        if let condition { boxes += [space(0.6), self.condition(condition)] }
        return row(boxes)
    }

    private func expression(_ syntax: MathSyntax) -> MathBox {
        switch syntax {
        case .number(_, let digits):
            text(digits)
        case .constant(let name):
            text(["pi": "π", "tau": "τ"][name] ?? name)
        case .variable(let name), .parameter(let name, _):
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
            fraction(numerator.withoutParentheses, denominator.withoutParentheses)
        case .power(let base, let exponent):
            scripts(on: expression(base), above: smaller.expression(exponent.withoutParentheses))
        case .call(let name, let power, let argument):
            call(name, power: power, argument: argument)
        case .pieces(let pieces):
            pieces.count == 1 ? row(parts(of: pieces[0], gap: 0.6)) : cases(pieces)
        }
    }

    /// The value and the condition of a part.
    private func parts(of piece: MathPiece, gap: CGFloat = 0) -> [MathBox] {
        let condition = piece.condition.map(condition) ?? text("otherwise")
        return [expression(piece.value), space(gap), condition]
    }

    private func condition(_ condition: MathCondition) -> MathBox {
        var boxes = [text("for"), space(0.3), expression(condition.sides[0])]
        for (sign, side) in zip(condition.signs, condition.sides.dropFirst()) {
            boxes += [spaced(sign.rawValue), expression(side)]
        }
        return row(boxes)
    }

    /// One part above the other, with a brace in front and the conditions below each other.
    private func cases(_ pieces: [MathPiece]) -> MathBox {
        let rows = pieces.map { piece in
            let parts = parts(of: piece)
            return (value: parts[0], condition: parts[2])
        }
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
        // Exponents are set tight.
        let gap = space(style == .text ? Self.mediumSpace : 0.08)
        return row([expression(left), gap, text(sign), gap, expression(right)])
    }

    private func call(_ name: String, power: MathSyntax?, argument: MathSyntax) -> MathBox {
        let exponent = power.map { smaller.expression($0) }
        let content = argument.withoutParentheses

        let symbol: MathBox? = switch name {
        case "sqrt": root(of: expression(content), index: nil)
        case "cbrt": root(of: expression(content), index: "3")
        case "abs": fenced(expression(content), in: .bars)
        case "floor": fenced(expression(content), in: .floor)
        case "ceil": fenced(expression(content), in: .ceiling)
        default: nil
        }
        if let symbol { return scripts(on: symbol, above: exponent) }

        let base = name.hasPrefix("log") ? name.dropFirst(3) : ""
        let title = scripts(
            on: text(String(name.dropLast(base.count))),
            above: exponent,
            below: base.isEmpty ? nil : smaller.text(String(base))
        )
        let gap = if case .parentheses = argument { 0.0 } else { Self.thinSpace }
        return row([title, space(gap), expression(argument)])
    }

    // MARK: Arrangement

    private func space(_ width: CGFloat) -> MathBox {
        MathBox(width: width * em)
    }

    private func row(_ boxes: [MathBox]) -> MathBox {
        var builder = BoxBuilder()
        for box in boxes { builder.add(box, x: builder.width) }
        return builder.box
    }

    private func fraction(_ numerator: MathSyntax, _ denominator: MathSyntax) -> MathBox {
        let part = MathTypesetter(
            style: isInFraction ? style.smaller : style, baseSize: baseSize, isInFraction: true
        )
        let top = part.expression(numerator), bottom = part.expression(denominator)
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

    private func scripts(on base: MathBox, above: MathBox?, below: MathBox? = nil) -> MathBox {
        guard above != nil || below != nil else { return base }
        var builder = BoxBuilder()
        builder.add(base)
        let x = base.width + 0.04 * em
        if let above {
            let rise = max(0.38 * em, base.ascent - 0.32 * em, above.descent + 0.2 * em)
            builder.add(above, x: x, y: rise)
        }
        if let below {
            builder.add(below, x: x, y: -max(0.22 * em, base.descent))
        }
        builder.width += 0.04 * em
        return builder.box
    }

    /// Delimiters are centered on the axis and grow with their contents.
    private func fenced(_ content: MathBox, in fence: Fence) -> MathBox {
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
        let widening = min(max(1, 1 + 0.2 * (stretch - 1)), 1.6)

        var builder = BoxBuilder()
        builder.path.addPath(glyph.path, transform: CGAffineTransform(
            a: widening, b: 0, c: 0, d: stretch, tx: 0, ty: bottom - ink.minY * stretch
        ))
        builder.width = glyph.width * widening
        builder.ascent = top
        builder.descent = -bottom
        return builder.box
    }

    private func root(of content: MathBox, index: String?) -> MathBox {
        let rule = Self.ruleThickness * em, gap = 0.12 * em
        // Short contents such as `x` get the same root sign as digits.
        let top = max(content.ascent, 0.62 * em) + gap + rule
        let bottom = -max(content.descent, 0.04 * em) - 0.04 * em
        let height = top - bottom
        let hook = bottom + min(0.55 * height, 0.6 * em)

        var builder = BoxBuilder()
        var left = 0.06 * em
        if let index {
            let tiny = MathTypesetter(style: .smallScript, baseSize: baseSize, isInFraction: isInFraction)
            let box = tiny.text(index)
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

    private func text(_ string: String, isItalic: Bool = false) -> MathBox {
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
private nonisolated struct BoxBuilder {
    let path = CGMutablePath()
    var width: CGFloat = 0
    var ascent: CGFloat = 0
    var descent: CGFloat = 0

    var box: MathBox {
        MathBox(width: width, ascent: ascent, descent: descent, path: path)
    }

    mutating func add(_ box: MathBox, x: CGFloat = 0, y: CGFloat = 0) {
        path.addPath(box.path, transform: CGAffineTransform(translationX: x, y: y))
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

private nonisolated let symbolicFunctions: Set = ["sqrt", "cbrt", "abs", "floor", "ceil"]

private nonisolated extension MathSyntax {
    /// Whether an implicit factor after this one would run into it, as in `sin x cos x`.
    var needsSpaceAfter: Bool {
        switch self {
        case .product(_, let right, _): right.needsSpaceAfter
        case .negative(let operand), .positive(let operand): operand.needsSpaceAfter
        case .call(let name, _, let argument):
            if case .parentheses = argument { false } else { !symbolicFunctions.contains(name) }
        default: false
        }
    }

    /// Whether this starts with a name that would run into the factor before it, as in `x sin x`.
    var needsSpaceBefore: Bool {
        switch self {
        case .call(let name, _, _): !symbolicFunctions.contains(name)
        case .power(let base, _): base.needsSpaceBefore
        default: false
        }
    }
}
