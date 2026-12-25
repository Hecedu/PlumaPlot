//
//  FractalPointFields.swift
//  PlumaPlot
//

import SwiftUI

/// The point that the Julia set is for, to type or to change in small steps.
struct FractalPointFields: View {
    @Binding var explorer: FractalExplorer
    /// The size of the large picture.
    let size: CGSize
    @State private var realMessage: String?
    @State private var imaginaryMessage: String?

    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 8, verticalSpacing: 8) {
            row("Real", part: \.re, message: $realMessage)
            row("Imaginary", part: \.im, message: $imaginaryMessage)
        }
        Group {
            if let message = realMessage ?? imaginaryMessage {
                Label(message, systemImage: "exclamationmark.triangle")
            } else {
                Text(hint)
            }
        }
        .font(.callout)
        .foregroundStyle(.note)
        .fixedSize(horizontal: false, vertical: true)
        // As high as two lines of text, so that nothing below moves when it changes.
        .frame(minHeight: 34, alignment: .top)
    }

    private func row(
        _ title: String, part: WritableKeyPath<Complex, Double>, message: Binding<String?>
    ) -> some View {
        GridRow {
            Text(title)
                .accessibilityHidden(true)
            NumberField(
                title: "\(title) part", value: $explorer.c[dynamicMember: part], message: message
            ) { count in
                explorer.stepPoint(part, by: count, in: size)
            }
        }
    }

    private var hint: String {
        guard explorer.isJuliaLarge else {
            return "Drag the marked point to change the Julia set, or click to place it."
        }
        return explorer.isThumbnailHidden
            ? "Show the small Mandelbrot set to drag the point."
            : "Drag the point in the small Mandelbrot set to change this Julia set."
    }
}

/// Two cells of a grid: a field, and a stepper next to it.
private struct NumberField: View {
    let title: String
    @Binding var value: Double
    /// Explains what is wrong with the number that was typed.
    @Binding var message: String?
    /// Called with how many steps to change the value by.
    let onStep: (Double) -> Void
    @State private var draft: NumberDraft
    @FocusState private var isFocused: Bool

    init(
        title: String, value: Binding<Double>, message: Binding<String?>,
        onStep: @escaping (Double) -> Void
    ) {
        self.title = title
        _value = value
        _message = message
        self.onStep = onStep
        _draft = State(initialValue: NumberDraft(value.wrappedValue))
    }

    var body: some View {
        TextField(title, text: $draft.text)
            .textFieldStyle(.roundedBorder)
            .labelsHidden()
            // Hiding the label also hides it from VoiceOver.
            .accessibilityLabel(title)
            .monospacedDigit()
            // Its usual height. Now and then it is laid out higher at first, which moves what is
            // below.
            .frame(height: 24)
            // Shows which of the fields the message is about. Red text would be harder to read.
            .overlay {
                if draft.message != nil {
                    RoundedRectangle(cornerRadius: 6).strokeBorder(.red, lineWidth: 1.5)
                }
            }
            // All of the digits, if there are more than fit.
            .help(draft.text)
            .focused($isFocused)
            .onSubmit(confirm)
            .onChange(of: isFocused) { if !isFocused { confirm() } }
            .onChange(of: value) { draft.show(value) }
            .onChange(of: draft.message) {
                message = draft.message
                if let message { AccessibilityNotification.Announcement(message).post() }
            }
        Stepper {
            Text(title)
        } onIncrement: {
            step(by: 1)
        } onDecrement: {
            step(by: -1)
        }
        .labelsHidden()
        .accessibilityValue(draft.text)
        .help("Hold Shift for larger steps")
    }

    private func confirm() {
        if let number = draft.confirm() { value = number }
    }

    private func step(by count: Double) {
        // From what was typed last, even if it wasn't confirmed.
        confirm()
        onStep(NSEvent.modifierFlags.contains(.shift) ? 10 * count : count)
    }
}

/// The text of a number while it is edited.
nonisolated struct NumberDraft {
    private var value: Double
    var text: String {
        didSet { if text != oldValue { message = nil } }
    }
    /// Explains why the text isn't a number.
    private(set) var message: String?

    init(_ value: Double) {
        self.value = value
        text = ConstantFormat().format(value)
    }

    /// Replaces the text after the number was changed elsewhere.
    mutating func show(_ value: Double) {
        self.value = value
        text = ConstantFormat().format(value)
        message = nil
    }

    /// Returns the number if it is a new one. If it isn't one, the text stays to be corrected.
    mutating func confirm() -> Double? {
        // Leaving the field confirms it too. The text may have fewer digits than the number.
        guard text != ConstantFormat().format(value) else { return nil }
        do {
            let number = try ConstantFormat().parseStrategy.parse(text)
            let isNew = number != value
            show(number)
            return isNew ? number : nil
        } catch {
            message = (error as? MathExpression.ParseError ?? .notANumber).message
            return nil
        }
    }
}

/// Numbers with all their digits. Also reads constants such as `1/3`.
nonisolated struct ConstantFormat: ParseableFormatStyle {
    var parseStrategy: Strategy { Strategy() }

    func format(_ value: Double) -> String {
        // The shortest text for the value has an exponent if it is tiny or huge, which couldn't be
        // read back.
        if abs(value) >= 1e15 { return String(format: "%.0f", value) }
        guard value != 0, abs(value) < 1e-3 else {
            let text = "\(value == 0 ? 0 : value)"
            return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
        }
        var text = String(format: "%.18f", value)
        while text.hasSuffix("0") { text.removeLast() }
        return text.hasSuffix(".") ? "0" : text
    }

    struct Strategy: ParseStrategy {
        func parse(_ text: String) throws -> Double {
            let value = try MathExpression.constant(parsing: text)
            guard value.isFinite else { throw MathExpression.ParseError.notANumber }
            return value
        }
    }
}
