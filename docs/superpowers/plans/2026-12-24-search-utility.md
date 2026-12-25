# Search Utility Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Find values, maxima, minima, Y intercepts and intersections, and mark them on the graph.

**Architecture:** `FunctionScanner` samples a plain `(Double) -> Double` and refines peaks and
zeros. `CurveAnalyzer` applies it to curves in a viewport and returns points plus a message.
`ContentView` runs the search and hands the outcome to the panel and to `GraphView`.

**Tech Stack:** Swift, SwiftUI, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-24-search-utility-design.md`

## Global Constraints

- Calculated from the functions, not from drawn pixels. No added library.
- Max, Min and Intersection only return points in view.

## Review Focus

- `1/x^2`, `ln(abs(x))`, `x - floor(x)`: poles and jumps are not peaks, at any zoom (Task 1).
- `sqrt(x)`, `sqrt(2 - x^2)`: the end of a curve can be its lowest point (Task 1).
- `sin(x)/x`: the peak sits on an undefined point, and is labeled as such (Task 1).
- `x^2` with `0`, and `y = x` with `x = y^2`: touching and sideways curves intersect (Task 1).
- Editing, hiding or removing the searched function: no crash, no stale markers (Task 2).

### Task 1: Calculations

**Files:** Create `PlumaPlot/FunctionScanner.swift`, `PlumaPlot/CurveAnalyzer.swift`; modify
`PlumaPlot/MathExpression.swift`, `PlumaPlot/MathSyntax.swift`; test
`PlumaPlotTests/CurveAnalyzerTests.swift`

**Produces:** `CurveAnalyzer(viewport:size:)` with `value(of:at:)`, `extrema(_:of:)`,
`yIntercepts(of:)`, `intersections(of:and:)`, each returning `SearchOutcome { points:
[SearchPoint], message: String? }`; `SearchPoint { x, y: Double, note: String? }`;
`MathExpression.constant(parsing:) throws(ParseError) -> Double`.

- [x] Test every behavior in the spec and the first four Review Focus lines; see it fail
- [x] Implement

### Task 2: Panel and markers

**Files:** Create `PlumaPlot/GraphSearch.swift`, `PlumaPlot/SearchPanel.swift`; modify
`PlumaPlot/ContentView.swift`, `PlumaPlot/GraphView.swift`, `PlumaPlot/GraphViewport.swift`; test
`PlumaPlotTests/GraphSearchTests.swift`

**Produces:** `GraphSearch { kind, inputText, firstID, secondID }` with
`outcome(in: [PlottedFunction], viewport:, size:) -> SearchOutcome`; `GraphViewport.center(on:)`.

- [x] Test which functions are searched, including after edits, hiding and removal; see it fail
- [x] Implement the model, then the panel, markers, toolbar button and ⌘F
- [x] Check every kind of search in the running app
