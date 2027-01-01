//
//  MathFieldModel.swift
//  PlumaPlot
//

import CoreGraphics
import Foundation

/// The math in a `MathField` while it is edited, and what can be undone in it.
@Observable final class MathFieldModel {
    private(set) var editor: MathEditor
    /// What the row has. Only changes along with the math, so opening a row leaves it as it was typed.
    private(set) var text: String

    /// For what was typed since the field became active, like that of a text field.
    let undoManager = UndoManager()
    /// Called with the text after each change.
    @ObservationIgnored var onChange: (String) -> Void = { _ in }
    /// Whether the last change was typing, which the next letter is undone with.
    @ObservationIgnored private var isTyping = false
    @ObservationIgnored private var cachedBox: (row: MathRow, fontSize: CGFloat, box: MathBox)?

    let vocabulary: MathVocabulary

    init(text: String, in vocabulary: MathVocabulary) {
        self.text = text
        self.vocabulary = vocabulary
        editor = MathEditor(MathRow(reading: text, in: vocabulary), in: vocabulary)
    }

    /// Takes over text that was changed elsewhere, such as by a slider.
    func update(_ text: String) {
        guard text != self.text else { return }
        self.text = text
        editor = MathEditor(row(reading: text), in: vocabulary)
        forgetTyping()
    }

    func row(reading text: String, isPasted: Bool = false) -> MathRow {
        MathRow(reading: text, isPasted: isPasted, in: vocabulary)
    }

    func forgetTyping() {
        undoManager.removeAllActions()
        isTyping = false
    }

    /// The last one is kept, as only the cursor changes most of the time.
    func box(for row: MathRow, fontSize: CGFloat) -> MathBox {
        if let cachedBox, cachedBox.row == row, cachedBox.fontSize == fontSize { return cachedBox.box }
        let box = MathTypesetter.box(for: row, fontSize: fontSize, in: vocabulary)
        cachedBox = (row, fontSize, box)
        return box
    }

    // MARK: Changes

    /// Changes the math or moves the cursor.
    ///
    /// - Parameter isTyping: Whether it is undone together with the same kind of change before it.
    func edit(isTyping: Bool = false, _ change: (inout MathEditor) -> Void) {
        let old = editor
        change(&editor)
        guard editor.root != old.root else {
            self.isTyping = false
            return
        }
        if !isTyping || !self.isTyping { registerUndo(old) }
        self.isTyping = isTyping
        updateText()
    }

    /// Types a character. Returns false if it does nothing.
    @discardableResult func type(_ character: Character) -> Bool {
        var isDone = true
        edit(isTyping: !"/÷^²³√∛()|".contains(character)) { isDone = $0.type(character) }
        // A step of its own, so that undoing it brings back the word.
        if character.isLetter {
            var converted = editor
            if converted.convertWord() { edit { $0 = converted } }
        }
        return isDone
    }

    private func updateText() {
        text = editor.text
        onChange(text)
    }

    private func registerUndo(_ old: MathEditor) {
        undoManager.registerStep(named: "Typing", withTarget: self) { model in
            model.registerUndo(model.editor)
            model.editor = old
            model.isTyping = false
            model.updateText()
        }
    }
}
