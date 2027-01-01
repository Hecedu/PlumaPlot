import AppKit
import Testing
@testable import PlumaPlot

/// Typing formulas the way they look, in the sidebar for fractals.
extension FractalSidebarTests {
    private func openNatural(_ model: Model, usesNaturalInput: Bool = true) async throws -> MathFieldSession {
        try await MathFieldSession(Host(model: model), size: Self.size, usesNaturalInput: usesNaturalInput)
    }

    private func texts(in window: NSWindow) -> [String] {
        window.spokenElements.flatMap { [$0.label, $0["accessibilityValue"] as? String ?? ""] }
    }

    @Test(.voiceOver) func formulaIsTypedTheWayItLooks() async throws {
        let model = Model()
        model.addFormula()
        let session = try await openNatural(model)
        defer { session.close() }
        #expect(session.texts == ["z^2 + c", "0"])
        // Only the name is left.
        #expect(session.window.textFields.count == 1)

        session.window.makeFirstResponder(session.fields[0])
        session.fields[0].selectAll(nil)
        try await session.press("conjz^3→→+c/2")
        #expect(session.texts == ["conj(z^3)+c/2", "0"])
        #expect(model.explorer.formula.text == "conj(z^3)+c/2")
        let set = model.explorer.largeSet
        try await session.press("⌫")
        #expect(texts(in: session.window).contains("Fill in the empty box"))
        #expect(session.fields[0].accessibilityLabel() == "Next z")
        #expect(session.fields[0].accessibilityHelp() == "Fill in the empty box")
        // The last one that could be read stays.
        #expect(model.explorer.largeSet == set)
        try await session.press("3⇥")
        #expect(session.active === session.fields[0])
        #expect(!texts(in: session.window).contains("Fill in the empty box"))
        #expect(session.fields[0].accessibilityHelp() != "Fill in the empty box")

        // Out of the fraction, and then to the next field.
        try await session.press("⇥")
        #expect(session.active === session.fields[1])
        session.fields[1].selectAll(nil)
        try await session.press("i/2")
        #expect(model.explorer.formula.rule.start == Complex(re: 0, im: 0.5))
        try await session.press("⇥⇥")
        #expect(session.active == nil && session.window.firstResponder is NSTextView)
    }

    @Test(.voiceOver) func buttonSwitchesTheFieldsOfFormulas() async throws {
        let model = Model()
        let session = try await openNatural(model, usesNaturalInput: false)
        defer { session.close() }
        #expect(!isShown("Natural Input", in: session.window))
        model.addFormula()
        try await session.wait()
        #expect(session.fields.isEmpty)
        try await type("z^2/c", into: session.window.textFields[1], in: session.window)
        for _ in 0..<2 {
            try await press("Natural Input", in: session.window)
            try await waitUntil { session.active != nil }
            #expect(session.texts == ["z^2/c", "0"] && session.active === session.fields.first)
            #expect(try button("Natural Input", in: session.window).isOn == true)
            try await press("Natural Input", in: session.window)
            try await waitUntil { session.window.firstResponder is NSTextView }
            #expect(session.fields.isEmpty)
            #expect((session.window.firstResponder as? NSTextView)?.string == "z^2/c")
        }
    }

    @Test(.voiceOver) func savedFormulaIsEditedTheWayItLooks() async throws {
        let model = Model()
        _ = addFormula("Five", to: model)
        model.explorer.open(model.fractalLibrary.fractalFormulas[0])
        model.explorer.isFormulaEdited = true
        let session = try await openNatural(model)
        defer { session.close() }
        // The name is text.
        let name = try #require(session.window.textFields.first)
        #expect(name.stringValue == "Five" && session.texts == ["z^5 + c", "0"])
        session.window.makeFirstResponder(name)
        try await session.press("⇥")
        #expect(session.active === session.fields[0])
        session.fields[0].doCommand(by: #selector(NSResponder.moveToEndOfLine(_:)))
        try await session.press("/2")
        #expect(model.fractalLibrary.formulas.map(\.text) == ["z^5 + c/2"])
        // Within the field, and then for all of it.
        #expect(try await session.choose("undo"))
        #expect(session.texts[0] == "z^5 + c/()" || session.texts[0] == "z^5 + c")
        #expect(try await session.choose("redo"))
        session.window.makeFirstResponder(nil)
        try await session.wait()
        #expect(session.window.undoManager?.undoActionName == "Edit Formula")
        session.window.undoManager?.undo()
        try await session.wait()
        #expect(session.texts == ["z^5 + c", "0"] && model.fractalLibrary.formulas.map(\.text) == ["z^5 + c"])
    }
}
