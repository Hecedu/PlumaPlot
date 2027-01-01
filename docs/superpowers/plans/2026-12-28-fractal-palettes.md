# Fractal Palettes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The fractal colors as circles in pages of three by three, and palettes of one's own that are saved.

**Architecture:** `FractalPalette` gets an identity apart from its name. `PaletteLibrary`, shared by all
windows, keeps and saves one's own. The pages of `PlaceGallery` move to `GalleryPages`, which the new
`PaletteGallery` uses too. `PaletteEditor` takes the grid's place in the sidebar.

**Tech Stack:** SwiftUI, AppKit's color panel, Swift Testing, macOS 26.4

**Spec:** docs/superpowers/specs/2026-12-28-fractal-palettes-design.md

## Global Constraints

- Nine per page, two to eight colors, controls of at least 28 points.
- Names are exactly "My Palette", "My Palette 2", "Dusk Copy".
- Tests never touch the palettes saved by the app: they use a library with preferences of its own.
- Not committed; the working tree has other unfinished work.

## Review Focus

- Saved data that is damaged or has too few colors: the readable palettes stay, no crash.
- Two palettes with the same name: each is marked, edited and deleted by itself.
- Deleting the palette in use, also from another window: another one is used, and nothing is left behind.
- The color panel still open after its color or palette is gone: choosing changes nothing.
- An empty name when leaving the field: it goes back to what it was.

### Task 1: Palettes and the library

**Files:** Modify `FractalPalette.swift`, `FractalLayers.swift`, `FractalExplorer.swift`; create
`PaletteLibrary.swift`, `PaletteLibraryTests.swift`

**Interfaces:** Produces `FractalPalette(id: String, name: String, stops: [Int])`, `isCustom`,
`stopCounts = 2...8`, `stopsWithAnother`; `PaletteChange`; `PaletteLibrary(defaults:)`, `.shared`,
`custom`, `all`, `copy(of:named:)`, `apply(_:) -> PaletteChange?`;
`FractalExplorer.updatePalette(from:to:)`.

- [x] Test: saving and reading again, damaged data, same names, limits, and what replaces a deleted one
- [x] Implement and run the tests

### Task 2: Grid

**Files:** Modify `FractalGalleries.swift`, `FractalSidebar.swift`; create `PaletteGallery.swift` and
`PaletteActions.swift`; test in
`FractalSidebarTests.swift`

**Interfaces:** Produces
`GalleryPages(items:rowCount:firstIndex:followsFirstIndex:keepsRoomForButtons:thumbnail:accessory:)`,
`PaletteGallery(palettes:actions:)` and `PaletteActions(library:explorer:undoManager:onReveal:)`.

- [x] Test: nine per page in three columns at 240, 300 and 480 points; round; opens at the palette in use;
      the last page is as high as the others; places still page as before
- [x] Implement and run the tests

### Task 3: Editor

**Files:** Create `PaletteEditor.swift`; modify `FractalSidebar.swift`, `ContentView.swift`; test in
`FractalSidebarTests.swift`

- [x] Test: + copies, uses and opens; name and colors change the picture and are saved; − and + stop at two
      and eight; delete and undo; the last three cases of the review focus
- [x] Implement and run the tests

### Task 4: Check

- [x] All tests, and in the app: light and dark, narrow and wide, and after quitting and opening again
