//
//  NaturalInput.swift
//  PlumaPlot
//

import SwiftUI

/// Typing math the way it looks, rather than as text. One option for functions and fractals.
enum NaturalInput {
    /// Explains what is wrong with the text of a field. The usual message can be about parentheses that are
    /// only in the text.
    static func message(
        _ message: String, for text: String, in vocabulary: MathVocabulary = .real
    ) -> String {
        MathRow(reading: text, in: vocabulary).hasEmptyPart ? "Fill in the empty box" : message
    }
}

/// Turns it on and off. Filled while it is on.
struct NaturalInputButton: View {
    /// What is typed, in the plural.
    let subject: String
    @AppStorage(AppSettings.usesNaturalInput) private var isOn

    var body: some View {
        GlassToggle(
            title: "Natural Input", systemImage: "x.squareroot",
            help: isOn ? "Type \(subject) as text" : "Type \(subject) the way they look", isOn: $isOn
        )
    }
}

extension View {
    /// Goes on in the same field when natural input is turned on or off, as another one takes its place.
    ///
    /// - Parameter isMath: Whether a field is one of those.
    func keepsFocusWithNaturalInput<ID: Hashable>(
        _ focusedID: FocusState<ID?>.Binding, in window: WindowReference,
        isMath: @escaping (ID) -> Bool
    ) -> some View {
        modifier(FocusKeeper(focusedID: focusedID, window: window, isMath: isMath))
    }
}

private struct FocusKeeper<ID: Hashable>: ViewModifier {
    @FocusState.Binding var focusedID: ID?
    let window: WindowReference
    let isMath: (ID) -> Bool
    @AppStorage(AppSettings.usesNaturalInput) private var usesNaturalInput

    func body(content: Content) -> some View {
        content.onChange(of: usesNaturalInput) {
            // Text fields of all windows share what they are edited with, so the others would take it away.
            guard window.window?.isKeyWindow == true, let id = focusedID, isMath(id) else { return }
            Task {
                // The new field is there, and can take the focus, a moment later.
                for _ in 0..<100 {
                    guard focusedID == nil || focusedID == id else { return }
                    focusedID = id
                    try? await Task.sleep(for: .milliseconds(20))
                    if let field = window.activeField,
                       field is MathFieldView == usesNaturalInput { return }
                }
            }
        }
    }
}
