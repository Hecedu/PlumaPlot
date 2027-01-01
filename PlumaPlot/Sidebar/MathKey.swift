//
//  MathKey.swift
//  PlumaPlot
//

import AppKit

/// A key of the math keyboard, and what it types.
nonisolated struct MathKey: Equatable, Sendable {
    enum Action: Equatable, Sendable {
        /// Replaces the selection.
        case symbol(String)
        /// Goes around the selection, or around the cursor.
        case surround(String, String)
        /// Goes after the selection, as its exponent. The cursor ends up between the two parts.
        case exponent(String, String = "")
        case delete
    }

    let label: String
    /// Shown as a tooltip and read by VoiceOver.
    let name: String
    let action: Action

    init(_ label: String, _ name: String, _ action: Action) {
        self.label = label
        self.name = name
        self.action = action
    }

    static let rows: [[MathKey]] = [
        [
            MathKey("π", "Pi", .symbol("π")),
            MathKey("τ", "Tau, 2π", .symbol("τ")),
            MathKey("e", "Euler’s number", .symbol("e")),
            MathKey("θ", "Theta", .symbol("θ")),
            MathKey("( )", "Parentheses", .surround("(", ")")),
        ],
        [
            MathKey("x²", "Squared", .exponent("²")),
            MathKey("x³", "Cubed", .exponent("³")),
            MathKey("xⁿ", "Power", .exponent("^(", ")")),
            MathKey("√", "Square root", .surround("√(", ")")),
            MathKey("∛", "Cube root", .surround("∛(", ")")),
        ],
        [
            MathKey("×", "Times", .symbol("×")),
            MathKey("÷", "Divided by", .symbol("÷")),
            MathKey("|x|", "Absolute value", .surround("abs(", ")")),
            MathKey("⌊x⌋", "Round down", .surround("floor(", ")")),
            MathKey("⌈x⌉", "Round up", .surround("ceil(", ")")),
        ],
        [
            MathKey("sin", "Sine", .surround("sin(", ")")),
            MathKey("cos", "Cosine", .surround("cos(", ")")),
            MathKey("tan", "Tangent", .surround("tan(", ")")),
            MathKey("ln", "Natural logarithm", .surround("ln(", ")")),
            MathKey("log", "Logarithm, base 10", .surround("log(", ")")),
        ],
        [
            MathKey("sin⁻¹", "Inverse sine", .surround("asin(", ")")),
            MathKey("cos⁻¹", "Inverse cosine", .surround("acos(", ")")),
            MathKey("tan⁻¹", "Inverse tangent", .surround("atan(", ")")),
            MathKey("eˣ", "Power of e", .surround("e^(", ")")),
            MathKey("⌫", "Delete", .delete),
        ],
    ]

    /// The text that takes the selection's place, and where in it the cursor goes, in UTF-16 units.
    /// Nil for the delete key.
    func edit(selection: String) -> (text: String, cursor: Int)? {
        let before: String, after: String
        switch action {
        case .symbol(let symbol):
            (before, after) = (symbol, "")
        case .surround(let opening, let closing) where selection.isEmpty:
            (before, after) = (opening, closing)
        case .surround(let opening, let closing):
            (before, after) = (opening + selection + closing, "")
        case .exponent(let opening, let closing):
            let base = selection.isEmpty || selection.isSingleFactor ? selection : "(\(selection))"
            (before, after) = (base + opening, closing)
        case .delete:
            return nil
        }
        return (before + after, before.utf16.count)
    }
}

/// Something the math keyboard types into.
protocol MathKeyTarget: NSResponder {
    func type(_ key: MathKey)
    func moveCursorToEnd()
}

extension NSTextView: MathKeyTarget {
    /// Types like the keyboard does, so the field notices and the change can be undone.
    func type(_ key: MathKey) {
        unmarkText()
        breakUndoCoalescing()
        let selection = selectedRange()
        if let edit = key.edit(selection: (string as NSString).substring(with: selection)) {
            insertText(edit.text, replacementRange: selection)
            setSelectedRange(NSRange(location: selection.location + edit.cursor, length: 0))
        } else {
            deleteBackward(nil)
        }
        scrollRangeToVisible(selectedRange())
    }

    func moveCursorToEnd() {
        setSelectedRange(NSRange(location: string.utf16.count, length: 0))
    }
}

private nonisolated extension String {
    /// Whether an exponent after this applies to all of it: `x`, `12` or `(x+1)`, but not `2x`.
    var isSingleFactor: Bool {
        if count == 1 || allSatisfy({ $0.isNumber || $0 == "." }) { return true }
        guard first == "(" else { return false }
        var depth = 0
        for index in indices {
            if self[index] == "(" { depth += 1 }
            if self[index] == ")" { depth -= 1 }
            if depth == 0 { return self.index(after: index) == endIndex }
        }
        return false
    }
}
