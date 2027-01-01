# Fractal Sidebar Pages Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Split the fractal sidebar into three pages that fit the default window.

**Architecture:** The explorer knows which page is open, like the tabs of the pickers. The actions that lead
to something in the sidebar set it. The sidebar shows one page below a fixed page switcher.

**Tech Stack:** SwiftUI, Swift Testing, macOS 26.4

**Spec:** docs/superpowers/specs/2026-12-31-fractal-sidebar-pages-design.md

## Global Constraints

- Pages: "Formula", "Julia Set", "Style". Tabs: "Formulas" and "Places", "Julia Sets" and "Places".
- Not committed; the working tree has other unfinished work.
- Test windows stay hidden, and suites with windows run in one process.

## Review Focus

- A number is typed for the point, and the page changed without Return: the number is used.
- The page is changed while a formula is edited: its fields and text are there when coming back.
- A palette change is undone while on another page: the Style page opens.
- A place is saved from the menu while on another page: its page opens, and the name can be typed.
- The page was scrolled in a small window: the next page starts at its top.

### Task 1: Which page is open

**Files:** Modify `FractalExplorer.swift`, `FractalLibraryActions.swift`, `PaletteActions.swift`; test in
`FractalLibraryActionsTests.swift`, `PaletteLibraryTests.swift`

**Interfaces:** Produces `FractalExplorer.SidebarPage` with the cases `formula`, `juliaSet` and `style`, and
`FractalExplorer.sidebarPage`, at first `.formula`.

- [x] Write failing tests: each action and its undo opens its page from another one
- [x] Set the page where the actions set the tab or what is edited, and in the undo steps
- [x] Run both suites

### Task 2: The pages

**Files:** Modify `FractalSidebar.swift`, `JuliaPointFields.swift`; test in `FractalSidebarTests.swift`,
`SavedSidebarTests.swift`, `NaturalFormulaTests.swift`

- [x] Write failing tests: what each page has, that each fits windows of 528 points, or 564 with the widest sidebar, and
  the review focus
- [x] Add the page switcher and the pages. `NumberField` confirms when it disappears
- [x] Open the right page in the existing tests, without weakening what they check
- [x] Run all tests, and look at the pages in light and dark
