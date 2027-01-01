# Picture Under the Sidebar Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Opening or closing the sidebar leaves the graph and the fractals exactly as they are.

**Architecture:** The pictures ignore the top and trailing safe area. A `GraphViewport` is for the part
that was in view when it was last centered (`GraphFraming`). As that part shares its top left corner with
the whole picture and the part in view, points on screen are the same in all three, and only the middle
has to be converted (`GraphViewport.widen(by:)`).

**Tech Stack:** SwiftUI, Swift Testing, macOS 26.4

**Spec:** docs/superpowers/specs/2026-12-25-picture-under-sidebar-design.md

## Global Constraints

- Nothing moves, rescales or gets recalculated when the sidebar opens, closes or is resized.
- Existing tests stay as they are; without a sidebar everything works as before.
- Not committed; the working tree has other unfinished work.

## Review Focus

- Sidebar closed, then the window made narrower than the sidebar was: the size must not turn negative.
- Window opened with the sidebar: the origin is in the middle of the part in view.
- Results of a search are held after centering on one, then the sidebar closes: they stay.
- A contour only under the sidebar: "No solution in view".
- The pointer over the sidebar: no cursor of the graph.

### Task 1: The math

**Files:** Create `PlumaPlot/Analysis/GraphFraming.swift`, `PlumaPlotTests/GraphFramingTests.swift`;
modify `GraphViewport.swift`, `ContourFinder.swift`.

**Produces:**
- `GraphArea(size: CGSize, coveredWidth: Double)` with `visibleSize: CGSize`, `visibleFrame: CGRect`
- `GraphFraming`: `update(to: GraphArea) -> Double`, `center() -> Double` (both the change in width),
  `size(in: GraphArea) -> CGSize`, `hiddenWidth(in: GraphArea) -> Double`
- `GraphViewport.widen(by: Double)` and `widened(by: Double) -> GraphViewport`
- `Contour.isEmpty(in: CGRect) -> Bool`

- [x] Tests: points stay in place when widened; covering later doesn't change the size; centering does;
      contours outside a frame don't count
- [x] See them fail, implement, see them pass

### Task 2: Search and graph

**Files:** Modify `GraphSearch.swift`, `GraphView.swift`, `ContentView.swift`; test `GraphSearchTests.swift`.

**Produces:** `GraphSearch.outcome(in:viewport:size:widenedBy: Double = 0)`,
`GraphSearch.widenViews(by: Double)`, `GraphView.coveredWidth: Double = 0`

- [x] Tests: only what is in view counts; held results survive widening
- [x] See them fail, implement, see them pass

### Task 3: Fractals

**Files:** Modify `FractalExplorer.swift`, `FractalView.swift`, `ContentView.swift`; test
`FractalExplorerTests.swift`, `FractalViewTests.swift`.

**Produces:** `FractalExplorer.update(to: GraphArea)`, `.framing`;
`FractalView(explorer:onAreaChange: (GraphArea) -> Void)`

- [x] Tests: covering keeps the viewport; `goHome`, `visit`, `choose` and `swap` use the part in view;
      other sets that were moved stay in place; next to an inspector the picture keeps its size
- [x] See them fail, implement, see them pass

### Task 4: Check

- [x] All tests pass
- [x] In the app: open and close the sidebar in both modes, reset, search
