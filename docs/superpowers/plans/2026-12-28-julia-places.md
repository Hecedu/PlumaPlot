# Places in Julia Sets Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A gallery of places inside the Julia set that is shown, for any point c and formula.

**Architecture:** `JuliaPlaceFinder` follows the edge of a set inwards from many starting points, rates
small samples of the picture, and keeps the best for each zoom. The explorer remembers the visited part of
each set. The sidebar's `PlaceGallery` is used twice for Julia sets, with one row each.

**Tech Stack:** SwiftUI, Swift Testing, macOS 26.4

**Spec:** docs/superpowers/specs/2026-12-28-julia-places-design.md

## Global Constraints

- Zooms are 5, 20, 100, 500 and 2,500, relative to a width of 4.
- The same set always has the same places.
- The Mandelbrot set's gallery and its tests stay as they are.
- Not committed; the working tree has other unfinished work.

## Review Focus

- A smooth set (c = 0, a disc): only Whole Set, and no crash.
- A point far away (c = 1e300), where nothing stays: no places.
- The point moves while places are looked for: the search stops, and old places can't be picked.
- A place that was visited, then another c: not marked any more.
- Custom formulas: places without the gallery of sets.

### Task 1: Finding places

**Files:** Create `PlumaPlot/Fractal/JuliaPlaceFinder.swift`, `PlumaPlotTests/JuliaPlaceFinderTests.swift`

**Interfaces:** Produces `JuliaPlaceFinder.places(in: FractalSet) async -> [FractalPlace]`, without the
whole set, and empty if cancelled. `FractalPlace.explanation: String?` is for tooltips and VoiceOver.

- [x] Test: detailed sets have five places at the given zooms, apart from each other, with inside or edge
      and outside to see; twice the same; smooth and far away sets have few or none; cancelling is quick
- [x] Implement, look at pictures of the results, and run the tests

### Task 2: Visiting them

**Files:** Modify `FractalExplorer.swift`; test in `FractalExplorerTests.swift`

**Interfaces:** Produces `isShowing(_:in:)` for parts of Julia sets, and `isShowingSet(of:) -> Bool`.

- [x] Test: a visited part of a Julia set is marked until it is left or c changes; the set stays marked
- [x] Implement and run the tests

### Task 3: The galleries

**Files:** Modify `FractalSidebar.swift`; test in `FractalSidebarTests.swift`

- [x] Test: both galleries and their pages; places of a new c; custom formulas; nothing below moves
- [x] Implement and run the tests

### Task 4: Check

- [x] All tests, and in the app: both galleries, dragging the point, a custom formula
