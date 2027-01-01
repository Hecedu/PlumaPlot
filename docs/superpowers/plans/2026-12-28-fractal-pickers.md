# Fractal Pickers Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Two stacked thumbnail pickers, for the formula and the Julia set, which Custom replaces with its fields.

**Architecture:** The explorer decides what a pick does, what is marked and which tab is open. The galleries
move from `FractalSidebar.swift` to a file of their own, and a `FormulaGallery` joins them. The sidebar only
arranges them.

**Tech Stack:** SwiftUI, Swift Testing, macOS 26.4

**Spec:** docs/superpowers/specs/2026-12-28-fractal-pickers-design.md

## Global Constraints

- Tabs: "Formula" and "Places", "Julia Sets" and "Places". The button: "Formulas".
- Three columns at any width. Six formulas or places per page, three Julia sets or places in one.
- Changing tabs or formulas moves nothing below.
- Not committed; the working tree has other unfinished work.

## Review Focus

- The formula in use is picked while its Julia set is big: its set gets big again, where it was left.
- Custom is picked while a Julia set is big: the custom set is shown, with the point c kept.
- Going back with text that can't be read: the text is still there next time.
- The point is dragged while the Julia places are shown and the Mandelbrot set is big: places follow.
- The Burning Ship's formula is the tallest and widest: nothing below moves, also at a width of 240.

### Task 1: What picking does

**Files:** Modify `FractalExplorer.swift`; test in `FractalFormulaTests.swift`, `FractalExplorerTests.swift`

**Interfaces:** Produces, on `FractalExplorer`:
- `choose(_:in:)`, which also makes the set of all c the large one
- `leaveCustom(in: CGSize)`, to the last famous formula
- `isUsingJuliaSet(of: FractalPlace) -> Bool`, in place of `isShowingSet(of:)`, for either size
- `juliaSet: FractalSet`, readable from outside
- `customSet: FractalSet?`, missing until a formula was typed
- `formulaTab` and `juliaTab: PickerTab`, with the cases `sets` and `places`

- [x] Test: choosing from a big Julia set; choosing the same formula; leaving Custom; `customSet`; the mark
- [x] Implement and run the tests

### Task 2: The pickers

**Files:** Create `FractalGalleries.swift`; modify `FractalSidebar.swift`; test in `FractalSidebarTests.swift`

- [x] Test: six formulas, one marked; tabs change thumbnails and not the picture; both levels at once;
      Julia places while the Mandelbrot set is big; nothing below moves for any formula, tab and width
- [x] Implement and run the tests

### Task 3: Custom

**Files:** Rename `FractalFormulaSection` to `CustomFormulaSection`; modify `FractalSidebar.swift`; test in
`FractalSidebarTests.swift`

- [x] Test: Custom hides both pickers and shows the fields; the button brings back the last formula
- [x] Implement and run the tests

### Task 4: Check

- [x] All tests, and pictures of the main window: each tab, both levels, Custom and back, light and dark
- [x] Point the older designs to the new one
