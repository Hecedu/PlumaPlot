# Fractal Grid Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A button that shows a grid with numbers and named axes on the large fractal.

**Architecture:** `PlaneGridLayout` decides where lines, numbers and names go, without drawing, so that
it can be tested. `PlaneGrid` draws it in a `Canvas` between the picture and the mouse input.

**Tech Stack:** SwiftUI, Swift Testing, macOS 26.4

**Spec:** docs/superpowers/specs/2026-12-28-fractal-grid-design.md

## Global Constraints

- Spacing comes from `GridSpacing`. The graph stays as it is.
- Axis names are exactly "Re c", "Im c", "Re z" and "Im z"; the button is "Grid".
- Not committed; the working tree has other unfinished work.

## Review Focus

- Zoomed in to the limit: numbers with 13 decimals neither overlap nor look the same.
- Zoomed in very far from the origin, where lines have no exact place: no lines, and no crash.
- Both axes out of view: numbers at the edges, without covering each other in the corner.
- The sidebar open: nothing behind it.
- A bright picture: numbers and lines can still be seen.

### Task 1: Layout

**Files:** Create `PlumaPlot/Fractal/PlaneGrid.swift`, `PlumaPlotTests/PlaneGridTests.swift`

**Interfaces:** Produces `PlaneGridLayout(viewport: GraphViewport, size: CGSize)` with `columns` and
`rows: [Line]` (`value`, `position`, `isAxis`), `nameFrames(re: CGSize, im: CGSize, in: CGRect)`, and
`numbers(in: CGRect, avoiding: [CGRect], measure: (String) -> CGSize) -> [Number]` (`text`, `frame`).

- [x] Test: the whole Mandelbrot set has lines every 0.5; the first four cases of the review focus
- [x] Implement and run the tests

### Task 2: Drawing and the button

**Files:** Modify `FractalExplorer.swift` (`var isGridShown = false`), `FractalSet.swift`
(`var variableName: String`, "c" or "z"), `FractalView.swift`, `ContentView.swift`, `WindowControls.swift` (`GridButton`); test in
`PlaneGridTests.swift`, `FractalExplorerTests.swift` and `FractalSidebarTests.swift`

**Interfaces:** Consumes the layout. Produces `PlaneGrid(viewport:variableName:coveredWidth:topInset:bottomInset:coveredFrame:)`.

- [x] Test: off at first, and kept when swapping and changing the formula; the names; pressing the button
      changes the explorer; lines are drawn where the layout has them, visible on white and on black
- [x] Implement and run the tests

### Task 3: Check

- [x] All tests, and in the app: both sets, zoomed in very far, with the sidebar open and closed
