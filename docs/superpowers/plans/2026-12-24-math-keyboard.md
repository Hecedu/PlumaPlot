# Math Keyboard Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** A panel of math symbols, opened from the bottom of the function list, that types into the formula being edited.

**Architecture:** `MathKey` is a value that says what a key types around a selection, and types it into
an `NSTextView`. On macOS the focused text field is edited by its window's field editor, so keys reach
any field without knowing about it. With no field active, `FunctionSidebar` queues the
key, focuses a row and types it there.

**Tech Stack:** Swift, SwiftUI, AppKit, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-24-math-keyboard-design.md`

## Global Constraints

- No added library. Follows light and dark mode. Every key has a tooltip and an accessibility label.

## Review Focus

- Every key on the panel types something the app can read (Task 2).
- `x²` on a selected `x+1` squares all of it (Task 2).
- A cursor after an emoji or other wide character stays in the right place (Task 2).
- A click between two keys doesn't end editing or pan the graph (Task 3, in the app).
- Focusing a row selects its text; the key must add to it, not replace it (Task 3, in the app).

### Task 1: Symbols

**Files:** Modify `PlumaPlot/MathExpression.swift`; test `PlumaPlotTests/MathExpressionTests.swift`,
`PlumaPlotTests/MathSyntaxTests.swift`

- [x] Test `√(x)`, `√x`, `2√x`, `∛(x)`, `τ`, `2τx`; `τ = t` is rejected; `√(x)` parses like `sqrt(x)`
- [x] See them fail, implement in `tokenize` and `constants`, see them pass

### Task 2: Keys

**Files:** Create `PlumaPlot/MathKey.swift`; test `PlumaPlotTests/MathKeyTests.swift`

**Produces:** `MathKey { label, name: String; action: Action }`, `MathKey.rows: [[MathKey]]`,
`edit(selection: String) -> (text: String, cursor: Int)?` (UTF-16; nil for delete),
`type(into: NSTextView)`

- [x] Test insertion, wrapping, cursor, deletion, and that every key's result parses
- [x] See them fail, implement, see them pass

### Task 3: Panel

**Files:** Create `PlumaPlot/MathKeyboard.swift`, `PlumaPlot/WindowReader.swift`; modify
`PlumaPlot/FunctionSidebar.swift`

**Produces:** `MathKeyboard(isPresented: Binding<Bool>, onKey: (MathKey) -> Void)`;
`WindowReference.activeTextEditor`

- [x] Build the button and panel, and the fallback for when no field is active
- [x] Run all tests
- [x] Check in the app: active field, no active field, hidden list, no functions, search field,
      undo, clicks between keys, light and dark
      (selected text is covered by `MathKeyTests` only)
