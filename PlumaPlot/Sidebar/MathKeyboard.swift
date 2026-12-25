//
//  MathKeyboard.swift
//  PlumaPlot
//

import SwiftUI

/// Rows of math symbols. Fills the width it is given.
struct MathKeyboard: View {
    let onKey: (MathKey) -> Void

    var body: some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            ForEach(MathKey.rows, id: \.first?.label) { row in
                GridRow {
                    ForEach(row, id: \.label) { key in
                        Button { onKey(key) } label: { label(of: key) }
                            .buttonStyle(MathKeyStyle())
                            .buttonRepeatBehavior(key.action == .delete ? .enabled : .disabled)
                            .help(key.name)
                            .accessibilityLabel(key.name)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Math keyboard")
    }

    private func label(of key: MathKey) -> Text {
        // The serif font has no superscript minus, and its fallback leaves a gap.
        if let suffix = key.label.range(of: "⁻¹") {
            let exponent = Text("−1").font(.system(.caption, design: .serif)).baselineOffset(6)
            return Text("\(Text(key.label[..<suffix.lowerBound]))\(exponent)")
        }
        // Nor does it have a cube root.
        if key.label == "∛" { return Text(key.label).font(.title2) }
        return Text(key.label)
    }
}

private struct MathKeyStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.title3, design: .serif))
            .lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: 32, maxHeight: 32)
            .background(
                .primary.opacity(configuration.isPressed ? 0.2 : isHovered ? 0.12 : 0.06),
                in: .rect(cornerRadius: 7)
            )
            .contentShape(.rect)
            .onHover { isHovered = $0 }
    }
}

#Preview {
    MathKeyboard { _ in }
        .padding()
        .frame(width: 300)
}
