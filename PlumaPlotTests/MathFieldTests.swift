import AppKit
import Carbon.HIToolbox
import Testing
@testable import PlumaPlot

/// Types into the sidebar with natural input, in the whole window.
@MainActor @Suite(.serialized, .takesTurnsWithWindows) final class MathFieldTests {
    private var session: MathFieldSession

    init() async throws { session = try await MathFieldSession() }

    isolated deinit { session.close() }

    @Test func newRowIsReadyToTypeIn() async throws {
        #expect(session.active != nil && session.active === session.fields.first)
        try await session.press("x^2→/2→+1")
        #expect(session.texts == ["x^2/2+1"])
        #expect(session.active === session.fields.first)
    }

    @Test func returnGoesToTheNextRow() async throws {
        try await session.press("sqrtx↩")
        try await session.press("1/x")
        #expect(session.texts == ["sqrt(x)", "1/x"])
        #expect(session.active === session.fields.last)
    }

    @Test func rowGrowsWithItsMath() async throws {
        try await session.press("x")
        let height = try #require(session.fields.first).frame.height
        try await session.press("/2")
        let field = try #require(session.fields.first)
        #expect(field.frame.height > height + 10)
        // The cursor is in the lower half, and all of it can be seen.
        #expect(field.cursorFrame.midY < field.bounds.midY && field.bounds.contains(field.cursorFrame))
        try await session.press("↑")
        #expect(field.cursorFrame.midY > field.bounds.midY && field.bounds.contains(field.cursorFrame))
    }

    @Test func tabGoesThroughThePartsFirst() async throws {
        try await session.press("x↩")
        try await session.press("1/2")
        try await session.press("⇤", modifiers: .shift)
        try await session.press("3")
        #expect(session.texts == ["x", "13/2"])
        try await session.press("⇥⇥+")
        #expect(session.texts == ["x", "13/2+"])
    }

    @Test func undoesInSteps() async throws {
        try await session.press("2pi")
        #expect(session.texts == ["2π"])
        #expect(try await session.choose("undo"))
        #expect(session.texts == ["2pi"])
        #expect(try await session.choose("undo"))
        #expect(session.texts == [""])
        #expect(try await session.choose("redo"))
        #expect(session.texts == ["2pi"])
    }

    @Test func typingCanBeUndoneAfterLeavingTheRow() async throws {
        try await session.press("x^2↩")
        #expect(session.texts == ["x^2", ""])
        while try await session.choose("undo") {}
        #expect(session.texts == [""])
        while try await session.choose("redo") {}
        #expect(session.texts == ["x^2", ""])
    }

    @Test func clicksPlaceTheCursor() async throws {
        try await session.press("12/34→+x↩")
        let field = try #require(session.fields.first)
        // Top and bottom of the fraction, at its right edge.
        let x = 12.0
        try await session.click(NSPoint(x: x, y: field.bounds.maxY - 6), in: field)
        #expect(session.active === field)
        #expect(field.model.editor.cursor.path == [.init(atom: 0, part: 0)])
        try await session.click(NSPoint(x: x, y: 6), in: field)
        #expect(field.model.editor.cursor.path == [.init(atom: 0, part: 1)])
        let end = NSPoint(x: field.bounds.maxX - 4, y: 6)
        try await session.click(end, in: field)
        #expect(field.model.editor.cursor == MathPosition(offset: 3))
        try await session.click(NSPoint(x: x, y: 6), in: field, count: 2)
        #expect(field.model.editor.selectedRow.text == "34")
        try await session.click(NSPoint(x: 0, y: 6), in: field, dragTo: end)
        #expect(field.model.editor.selectedRow.text == "12/34+x")
    }

    /// The list reorders its rows by dragging them, but not by dragging over the math.
    @Test func selectingDoesNotDragTheRow() async throws {
        try await session.press("1+x")
        let field = try #require(session.active)
        session.window.makeFirstResponder(nil)
        try await session.wait()
        let count = HiddenWindows.preventedDragCount
        try await session.click(
            NSPoint(x: 0, y: field.bounds.midY), in: field,
            dragTo: NSPoint(x: field.bounds.maxX - 4, y: field.bounds.midY)
        )
        #expect(HiddenWindows.preventedDragCount == count)
        // The click also made it active.
        #expect(session.active === field && field.model.editor.selectedRow.text == "1+x")
    }

    @Test func pastesLaTeX() async throws {
        let field = try #require(session.active)
        field.insertText(#"y = \frac{x^{2}}{\sqrt{x}}"#, replacementRange: NSRange())
        try await session.wait()
        #expect(session.texts == ["y = x^2/sqrt(x)"])
    }

    @Test func mathKeyboardFillsParts() async throws {
        try await session.clickSidebar(x: 262, y: 28)
        for key in ["√", "sin⁻¹", "π", "÷"] { try await session.clickMathKey(key) }
        try await session.press("2")
        #expect(session.texts == ["sqrt(asin(π/2))"])
        try await session.clickMathKey("⌫")
        try await session.clickMathKey("⌫")
        #expect(session.texts == ["sqrt(asin(π))"])
        // At the end of the last function, when none is active.
        session.window.makeFirstResponder(nil)
        try await session.wait()
        try await session.clickMathKey("x²")
        #expect(session.texts == ["sqrt(asin(π))^2"])
    }

    @Test func sliderChangesTheMath() async throws {
        try await session.press("a=1/2")
        // The slider is below the field.
        let field = try #require(session.active), middle = field.bounds.midX
        try await session.click(
            NSPoint(x: middle - 20, y: -18), in: field, dragTo: NSPoint(x: middle + 40, y: -18)
        )
        #expect(field.model.text != "a=1/2" && field.model.text.hasPrefix("a"))
        #expect(field.model.editor.text.filter { $0 != " " } == field.model.text.filter { $0 != " " })
    }

    /// Finished, they are below each other with a brace. The field takes their place for editing.
    @Test func severalPiecesAreEditedInOneLine() async throws {
        try await session.press("x^2→{x<0},x{x>=0}")
        #expect(session.texts == ["x^2{x<0},x{x≥0}"] || session.texts == ["x^2{x<0},x{x>=0}"])
        let field = try #require(session.active)
        let height = field.superview.map { _ in field.frame.height }
        session.window.makeFirstResponder(nil)
        try await session.wait()
        #expect(session.active == nil && session.fields.first === field)
        try await session.click(NSPoint(x: 30, y: field.bounds.midY), in: field)
        #expect(session.active === field && field.frame.height == height)
    }

    @Test func assistiveTechnologyReadsAndWritesTheText() async throws {
        let field = try #require(session.active)
        try await session.press("1/x")
        #expect(field.accessibilityRole() == .textField)
        #expect(field.accessibilityLabel() == "Function 1")
        #expect(field.accessibilityValue() as? String == "1/x")
        #expect(field.isAccessibilityFocused())
        field.setAccessibilityValue("sqrt(x)/2")
        try await session.wait()
        #expect(session.texts == ["sqrt(x)/2"])
    }

    @Test func longMathKeepsTheCursorInView() async throws {
        try await session.press("sinx+cosx+tanx+sinx+cosx+tanx+sinx+cosx")
        let field = try #require(session.active)
        #expect(field.toolTip != nil)
        #expect(field.bounds.contains(field.cursorFrame) && field.cursorFrame.midX > field.bounds.midX)
        try await session.press("↖")
        #expect(field.bounds.contains(field.cursorFrame) && field.cursorFrame.midX < 20)
    }

    @Test func buttonSwitchesAndKeepsTheRow() async throws {
        session.close()
        session = try await MathFieldSession(usesNaturalInput: false)
        #expect(session.fields.isEmpty)
        let editor = try #require(session.window.firstResponder as? NSTextView)
        editor.insertText("(x+1)/2", replacementRange: editor.selectedRange())
        try await session.wait()
        try await session.clickSidebar(x: 218, y: 28)
        #expect(session.defaults.bool(forKey: "usesNaturalInput"))
        #expect(session.texts == ["(x+1)/2"])
        #expect(session.active != nil)
        try await session.press("+x")
        #expect(session.texts == ["(x+1)/2+x"])
        try await session.clickSidebar(x: 218, y: 28)
        #expect(session.fields.isEmpty)
        #expect((session.window.firstResponder as? NSTextView)?.string == "(x+1)/2+x")
    }
}

@MainActor struct KeyboardLayoutTests {
    /// `^` is an accent on these keyboards, which would wait for another key.
    @Test func findsTheCircumflexOfOtherKeyboards() throws {
        let sources = TISCreateInputSourceList(nil, true).takeRetainedValue() as! [TISInputSource]
        func layout(_ id: String) -> KeyboardLayout? {
            sources.first { source in
                let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceID)
                return pointer.map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String }
                    == "com.apple.keylayout.\(id)"
            }.flatMap(KeyboardLayout.init)
        }
        let french = try #require(layout("French")), german = try #require(layout("German"))
        #expect(french.character(keyCode: UInt16(kVK_ANSI_LeftBracket), modifiers: []) == "^")
        // Left of the 1, which has another code on keyboards with a key next to the left Shift key.
        #expect([kVK_ANSI_Grave, kVK_ISO_Section].contains {
            german.character(keyCode: UInt16($0), modifiers: []) == "^"
        })
        let spanish = try #require(layout("Spanish-ISO"))
        #expect(spanish.character(keyCode: UInt16(kVK_ANSI_LeftBracket), modifiers: .shift) == "^")
        #expect(spanish.character(keyCode: UInt16(kVK_ANSI_A), modifiers: []) == "a")
    }
}
