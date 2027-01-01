//
//  FormulaView.swift
//  PlumaPlot
//

import SwiftUI

/// A typeset function or equation. Shrinks a little to fit, then scrolls sideways.
struct FormulaView: View {
    /// The formula in a font size.
    private let makeBox: (CGFloat) -> MathBox
    /// What was typed, shown as a tooltip if the formula doesn't fit.
    private let text: String?
    @ScaledMetric(relativeTo: .title3) private var fontSize = 18.0

    init(statement: MathStatement, text: String? = nil) {
        makeBox = { MathTypesetter.box(for: statement, fontSize: $0) }
        self.text = text
    }

    init(syntax: MathSyntax, text: String? = nil) {
        makeBox = { MathTypesetter.box(for: syntax, fontSize: $0) }
        self.text = text
    }

    static let smallestScale: CGFloat = 0.8

    var body: some View {
        let box = makeBox(fontSize)
        let smallest = FormulaShape(box: box, fontSize: fontSize, scale: Self.smallestScale)
        ViewThatFits(in: .horizontal) {
            FormulaShape(box: box, fontSize: fontSize)
            FormulaShape(box: box, fontSize: fontSize, scale: 0.9)
            smallest
            ScrollView(.horizontal) { smallest }
                .scrollIndicators(.never)
                .help(text ?? "")
                .alignmentGuide(.firstTextBaseline) { _ in smallest.baseline }
        }
    }
}

private struct FormulaShape: View {
    let box: MathBox
    let fontSize: CGFloat
    var scale: CGFloat = 1

    /// At least a line of text tall, so the row doesn't jump as letters come and go.
    private var ascent: CGFloat { max(box.ascent, 0.75 * fontSize) * scale }
    private var descent: CGFloat { max(box.descent, 0.25 * fontSize) * scale }

    /// Distance from the top of the view.
    var baseline: CGFloat { ascent + MathField.margin }

    var body: some View {
        Path(box.path)
            .applying(CGAffineTransform(
                a: scale, b: 0, c: 0, d: -scale, tx: MathField.margin, ty: baseline
            ))
            // The text field's color. The primary color fades in a sidebar of an inactive window.
            .fill(Color(nsColor: .textColor))
            .frame(
                width: box.width * scale + 2 * MathField.margin,
                height: ascent + descent + 2 * MathField.margin,
                alignment: .topLeading
            )
            .alignmentGuide(.firstTextBaseline) { _ in baseline }
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 16) {
        ForEach([
            "f(x) = sqrt(x^2+1)/2", "y = e^(-x^2/2)/sqrt(2pi)", "sin^2(x) + cos 2x",
            "log2(x) - abs(x/3)", "cbrt(x) * floor(x)", "x^2 = 9", "x^2 + y^2 = 9",
            "1/(1+1/(1+1/x))", "x^2 for 0 < x < 3", "(cos(t), sin(t)/2) for 0 < t < pi",
            "-x for x < 0, x^2/2 for x < 2, 1 otherwise",
        ], id: \.self) { text in
            if let statement = try? MathStatement(parsing: text) {
                FormulaView(statement: statement)
            }
        }
    }
    .padding()
}
