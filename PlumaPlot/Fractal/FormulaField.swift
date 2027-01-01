//
//  FormulaField.swift
//  PlumaPlot
//

import SwiftUI

/// A row of a grid. What is typed is used right away.
struct FormulaField: View {
    let field: SavedFormulaEditor.Field
    let title: String
    let prompt: String
    /// Explains what is wrong with the text.
    let message: String?
    @Binding var text: String
    @FocusState.Binding var focusedField: SavedFormulaEditor.Field?
    /// Whether the message was read out since the text was changed.
    @State private var isAnnounced = false
    @AppStorage(AppSettings.usesNaturalInput) private var usesNaturalInput

    var body: some View {
        GridRow {
            Text(title)
                .accessibilityHidden(true)
            input
                // Read out when coming back to the field. The tooltip would be read out instead, if it
                // came last.
                .accessibilityHint(message ?? "")
                .focused($focusedField, equals: field)
                .onChange(of: focusedField) { oldField, _ in
                    if oldField == field { announce() }
                }
                .onChange(of: text) { isAnnounced = false }
        }
    }

    @ViewBuilder private var input: some View {
        if usesNaturalInput, field.isMath {
            MathField(title, text: $text, prompt: prompt, in: .complex, onSubmit: announce)
                .modifier(MathFieldBorder(isFocused: focusedField == field))
                .modifier(FieldOutline(isWrong: message != nil, height: nil))
        } else {
            TextField(title, text: $text, prompt: Text(prompt))
                .borderedField(label: title)
                .autocorrectionDisabled()
                .onSubmit(announce)
                .modifier(FieldOutline(isWrong: message != nil))
                // All of it, if there is more than fits.
                .help(text)
        }
    }

    /// Not while typing, as most formulas can't be read until they are complete.
    private func announce() {
        guard let message, !isAnnounced else { return }
        AccessibilityNotification.Announcement(message).post()
        isAnnounced = true
    }
}

/// Makes a math field look like the text fields next to it, but as high as its math.
private struct MathFieldBorder: ViewModifier {
    let isFocused: Bool
    @Environment(\.appearsActive) private var appearsActive

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: FieldOutline.cornerRadius)
        content
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Color(nsColor: .textBackgroundColor), in: shape)
            .overlay { shape.strokeBorder(Color(nsColor: .separatorColor)) }
            .overlay {
                if isFocused, appearsActive {
                    shape.inset(by: -1.5)
                        .stroke(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 3)
                }
            }
    }
}
