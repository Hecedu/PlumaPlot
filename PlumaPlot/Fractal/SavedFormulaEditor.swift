//
//  SavedFormulaEditor.swift
//  PlumaPlot
//

import SwiftUI

/// The fields of a saved formula. The picture and what is saved follow as soon as the text can be read.
struct SavedFormulaEditor: View {
    enum Field {
        case name, text, start
        /// Whether it can be typed the way it looks.
        var isMath: Bool { self != .name }
    }

    /// Suggestions for what to type. They show something while z starts at 0.
    static let examples = ["c cos(z)", "sin(z) + c"]

    let formula: SavedFormula
    let actions: FractalLibraryActions
    let window: WindowReference
    @FocusState.Binding var focusedField: Field?
    /// As typed, which may not be readable.
    @State private var draft: SavedFormula
    /// What to go back to when undoing what was typed.
    @State private var unedited: SavedFormula
    /// The last change from here, to tell others from it.
    @State private var lastChange: SavedFormula
    @AppStorage(AppSettings.usesNaturalInput) private var usesNaturalInput

    init(
        formula: SavedFormula, actions: FractalLibraryActions, window: WindowReference,
        focusedField: FocusState<Field?>.Binding
    ) {
        self.formula = formula
        self.actions = actions
        self.window = window
        _focusedField = focusedField
        _draft = State(initialValue: formula)
        _unedited = State(initialValue: formula)
        _lastChange = State(initialValue: formula)
    }

    private var message: String? { message(for: draft.text, read: FractalFormula.syntax) }
    private var startMessage: String? { message(for: draft.start, read: FractalFormula.start) }

    /// Explains what is wrong with a text, if it can't be read.
    private func message<Value>(
        for text: String, read: (String) throws(MathExpression.ParseError) -> Value
    ) -> String? {
        do {
            _ = try read(text)
            return nil
        } catch {
            return usesNaturalInput
                ? NaturalInput.message(error.message, for: text, in: .complex) : error.message
        }
    }

    var body: some View {
        let message = message, startMessage = startMessage
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 8, verticalSpacing: 8) {
            FormulaField(
                field: .name, title: "Name", prompt: unedited.name, message: nil, text: $draft.name,
                focusedField: $focusedField
            )
            FormulaField(
                field: .text, title: "Next z", prompt: "z^2 + c", message: message, text: $draft.text,
                focusedField: $focusedField
            )
            FormulaField(
                field: .start, title: "z starts at", prompt: "0", message: startMessage, text: $draft.start,
                focusedField: $focusedField
            )
        }
        .onChange(of: focusedField) { oldField, _ in if oldField != nil { register() } }
        .onChange(of: draft) { save() }
        // Undone, or changed in another window.
        .onChange(of: formula) {
            guard formula != lastChange else { return }
            (draft, unedited, lastChange) = (formula, formula, formula)
        }
        .onDisappear(perform: register)
        FieldNote(
            message: message ?? startMessage,
            hint: "Use z, c and i, as in \(Self.examples.joined(separator: " or "))."
        )
        // The field looks like this itself.
        if !usesNaturalInput {
            // The last one that could be read.
            let formula = actions.explorer.formula
            FormulaView(syntax: formula.syntax, text: formula.text)
                .accessibilityElement()
                .accessibilityAddTraits(.isStaticText)
                .accessibilityLabel(formula.text)
        }
        Button("Delete Formula", role: .destructive) {
            register()
            actions.deleteFormula(formula.id)
        }
        .help("Delete \(formula.name) and the places and Julia sets in it")
    }

    /// What can be read of it.
    private func save() {
        var changed = formula
        if !draft.name.isBlankName { changed.name = draft.name }
        if message == nil { changed.text = draft.text }
        if startMessage == nil { changed.start = draft.start }
        apply(changed)
    }

    private func apply(_ changed: SavedFormula) {
        guard changed != formula else { return }
        lastChange = changed
        actions.apply(.updateFormula(changed))
    }

    /// Makes what was typed so far one change to undo, when leaving a field or before another change.
    private func register() {
        if draft.name.isBlankName {
            // Nothing is left of it.
            draft.name = unedited.name
            var reverted = formula
            reverted.name = unedited.name
            apply(reverted)
        }
        guard let current = actions.library.savedFormula(.saved(formula.id)), current != unedited,
              actions.undoManager()?.isUndoingOrRedoing == false else { return }
        let isRenamed = current.text == unedited.text && current.start == unedited.start
        actions.registerUndo(
            .updateFormula(unedited), named: isRenamed ? "Rename Formula" : "Edit Formula"
        )
        unedited = current
        window.forgetTyping()
    }
}
