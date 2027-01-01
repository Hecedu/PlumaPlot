//
//  JuliaPointFields.swift
//  PlumaPlot
//

import SwiftUI

/// The point that the Julia set is for, to type or to change in small steps.
struct JuliaPointFields: View {
    @Binding var explorer: FractalExplorer
    let largePictureSize: CGSize
    @State private var realMessage: String?
    @State private var imaginaryMessage: String?

    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 8, verticalSpacing: 8) {
            row("Real", part: \.re, message: $realMessage)
            row("Imaginary", part: \.im, message: $imaginaryMessage)
        }
        FieldNote(message: realMessage ?? imaginaryMessage, hint: hint)
    }

    private func row(
        _ title: String, part: WritableKeyPath<Complex, Double>, message: Binding<String?>
    ) -> some View {
        GridRow {
            Text(title)
                .accessibilityHidden(true)
            NumberField(
                title: "\(title) part", value: $explorer.c[dynamicMember: part], message: message,
                draft: NumberDraft(explorer.c[keyPath: part])
            ) { count in
                explorer.stepPoint(part, by: count, in: largePictureSize)
            }
        }
    }

    private var hint: String {
        guard explorer.isJuliaLarge else {
            return "Drag the marked point, or Command-click a place for it, to change the Julia set."
        }
        let name = explorer.formula.nameInSentences
        return explorer.isThumbnailHidden
            ? "Show the small \(name) to drag the point."
            : "Drag the point in the small \(name) to change this Julia set."
    }
}

/// Below fields. Says what is wrong with them, or else how to use them.
struct FieldNote: View {
    let message: String?
    let hint: String

    var body: some View {
        Group {
            if let message {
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
}

/// Shows which of the fields a message is about. Red text would be harder to read.
struct FieldOutline: ViewModifier {
    static let cornerRadius = 6.0
    let isWrong: Bool
    /// The usual one of a text field. Now and then it is laid out higher at first, which moves what is
    /// below.
    var height: CGFloat? = 24

    func body(content: Content) -> some View {
        content
            .frame(height: height)
            .overlay {
                if isWrong {
                    RoundedRectangle(cornerRadius: Self.cornerRadius).strokeBorder(.red, lineWidth: 1.5)
                }
            }
    }
}

/// Two cells of a grid: a field, and a stepper next to it.
private struct NumberField: View {
    let title: String
    @Binding var value: Double
    /// Explains what is wrong with the number that was typed.
    @Binding var message: String?
    @State var draft: NumberDraft
    /// Called with how many steps to change the value by.
    let onStep: (Double) -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField(title, text: $draft.text)
            .borderedField(label: title)
            .monospacedDigit()
            .modifier(FieldOutline(isWrong: draft.message != nil))
            // All of the digits, if there are more than fit.
            .help(draft.text)
            .focused($isFocused)
            .onSubmit(confirm)
            .onChange(of: isFocused) { if !isFocused { confirm() } }
            // Another page of the sidebar was opened, without leaving the field first.
            .onDisappear(perform: confirm)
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
        text = ConstantText.text(for: value)
    }

    /// Replaces the text after the number was changed elsewhere.
    mutating func show(_ value: Double) { self = NumberDraft(value) }

    /// Returns the number if it is a new one. If it isn't one, the text stays to be corrected.
    mutating func confirm() -> Double? {
        // Leaving the field confirms it too. The text may have fewer digits than the number.
        guard text != ConstantText.text(for: value) else { return nil }
        do {
            let number = try ConstantText.value(of: text)
            let isNew = number != value
            show(number)
            return isNew ? number : nil
        } catch {
            message = error.message
            return nil
        }
    }
}
