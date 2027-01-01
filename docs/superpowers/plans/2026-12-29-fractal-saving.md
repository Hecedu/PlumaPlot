# Saving in Fractal Mode Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Save formulas, places, Julia sets and places in them, and find them in the galleries.

**Architecture:** `FractalLibrary`, shared by all windows like `PaletteLibrary`, keeps formulas and places as
plain values and saves them. `FractalExplorer` can open its formulas like the famous ones. `SavedActions`
changes both in ways that can be undone, and the galleries get buttons and menus for it.

**Tech Stack:** SwiftUI, Swift Testing, macOS 26.4

**Spec:** docs/superpowers/specs/2026-12-29-fractal-saving-design.md

## Global Constraints

- Names are exactly "My Formula", "My Place", "My Julia Set", then with " 2" and so on.
- Controls of at least 28 points. Nothing below a gallery moves when what is in it changes.
- Tests never touch what the app saved: they use a library with preferences of its own.
- Not committed; the working tree has other unfinished work.
- Suites with windows never run in two processes at once, as they would take the focus from each other.

## Review Focus

- Damaged saved data, or a place whose formula is missing: skipped, the rest stays.
- The formula in use is deleted in another window: the last famous one is shown, also if it was being edited
  or is what Custom goes back to.
- Undoing the deletion of a place whose formula is gone by now: nothing is left behind without a formula.
- A place saved at a very deep zoom, or with the sidebar just closed: it opens at what was in view.
- A formula edited to text that can't be read, then left: the last readable one stays.

### Task 1: The library

**Files:** Create `Fractal/FractalLibrary.swift`, `FractalLibraryTests.swift`; modify `FractalFormula.swift`,
`PaletteLibrary.swift`

**Interfaces:** Produces
- `SavedFormula(id: String, name: String, text: String, start: String, point: Complex)`
- `SavedPlace(id: String, name: String, formulaID: FractalFormula.ID, c: Complex?, part: FractalPlace.Part?)`
- `SavedChange`: `.insert(formulas:places:)` with their indices, `.remove(Set<String>)`,
  `.updateFormula(SavedFormula)`, `.renamePlace(String, String)`
- `FractalLibrary(defaults:)`, `.shared`, `formulas`, `places`, `fractalFormulas: [FractalFormula]`,
  `places(in:)`, `juliaSets(of:)`, `juliaPlaces(in:c:)`, `apply(_:) -> SavedChange?`
- `FractalFormula.ID.saved(String)`, `FractalFormula.saved(_:)`, `FractalPlace.savedID`

- [x] Test: read again after saving, damaged data and places without a formula, names, removing takes along
      what is inside, each change and its reverse, changes with nothing to do
- [x] Implement and run the tests

### Task 2: Opening and capturing

**Files:** Modify `FractalExplorer.swift`; test in `FractalLibraryTests.swift`

**Interfaces:** Produces `open(_ formula: FractalFormula)`, `adoptCustom(as: FractalFormula)`,
`updateFormulas(from: [FractalFormula])`, `isFormulaEdited`, `canSaveCustom`,
`capturePart(in: CGSize) -> FractalPlace.Part`

- [x] Test: a saved formula keeps Custom's point and position, is found as it was left, starts with its saved
      point after quitting; going back from Custom; deleted while in use; a captured part opens at the same
      viewport, also at the deepest zoom and after the sidebar closed
- [x] Implement and run the tests

### Task 3: Changes that can be undone

**Files:** Create `Fractal/SavedActions.swift`, `SavedActionsTests.swift`

**Interfaces:** Produces `SavedActions(library:explorer:size:undoManager:onReveal:)` with `saveFormula()`,
`savePlace() -> String`, `saveJuliaSet() -> String`, `saveJuliaPlace() -> String`, `edit(_:)`, `delete(_:)`,
`apply(_:)`, `registerUndo(_:named:)`

- [x] Test: each one with undo and redo; a Julia set saved along with its place in one step; undoing Save
      Formula goes back to Custom; undoing the deletion of the formula in use opens it again
- [x] Implement and run the tests

### Task 4: Sidebar

**Files:** Create `Fractal/SavedFormulaEditor.swift`, `Fractal/NamePopover.swift`, `SavedSidebarTests.swift`;
modify `FractalGalleries.swift`, `FractalSidebar.swift`, `CustomFormulaSection.swift`, `ContentView.swift`,
`FractalSidebarTests.swift`

- [x] Test: + saves, names and marks; + is dimmed when there is nothing new; pencil and its name and Delete;
      the hint without Julia sets; the editor and its undo; nothing below moves with a second page of formulas
- [x] Implement and run the tests

### Task 5: Check

- [x] All tests, and in the app: light and dark, narrow and wide, and after quitting and opening again
