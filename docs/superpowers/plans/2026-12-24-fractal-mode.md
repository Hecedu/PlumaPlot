# Fractal Mode Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Explore the Mandelbrot set and Julia sets in a mode of its own next to the graph.

**Architecture:** `FractalRenderer` turns a `FractalRequest` (which set, viewport, size, detail,
colors) into a `CGImage` on all cores. `FractalPainter` keeps the picture of one view up to date: a
rough pass that always finishes, then a sharp one that is abandoned when something changes.
`FractalExplorer` holds the state of the mode, and `ContentView` owns it next to that of the graph.

**Tech Stack:** Swift, SwiftUI, AppKit, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-24-fractal-mode-design.md`

## Global Constraints

- No added library. Up to about 10¹² times zoom.
- Drawing never blocks the main thread.
- The graph mode doesn't change, apart from the switch.
- New files go in `PlumaPlot/Fractal/`. The Xcode project picks them up by itself.

## Review Focus

- Zooming without a pause: pictures still appear, rather than being abandoned forever (Task 2).
- Zoomed in all the way: neighboring pixels are still different points (Task 1).
- Moving the pointer to the small picture or over it doesn't change a held point (Task 3).
- A typed c far outside the set, such as 1e300: a plain picture, no crash (Task 1).
- Switching modes and back: functions, both positions and the point are as before (Task 4).

### Task 1: Calculations

**Files:** Create `FractalSet.swift`, `FractalPalette.swift`, `FractalRenderer.swift`; modify
`PlumaPlot/Analysis/GraphViewport.swift`; test `PlumaPlotTests/FractalRendererTests.swift`

**Produces:** `Complex { re, im }`; `FractalSet { .mandelbrot, .julia(c: Complex) }` with
`escapeTime(x:y:steps:) -> Double?` (smooth, nil inside) and `home(in: CGSize) -> GraphViewport`;
`FractalPalette.all`, `.colors: [UInt32]`, `.index(at: Double) -> Int`;
`GraphViewport(fitting: CGRect, in: CGSize, scaleRange:)`;
`FractalRequest { set, viewport, size, displayScale, steps, palette }`;
`FractalRenderer.image(for: FractalRequest, blockSize: Int) async -> CGImage?`, nil if cancelled.

- [x] Test known points (0, −1, −2 and i inside; 1 and 0.5 outside), that Julia for c = 0 is the unit
      disk, symmetry, smoothness across steps, huge c, distinct pixels at the zoom limit, and that a
      picture is black in the middle and colored at its corner; see it fail
- [x] Implement

### Task 2: Painter

**Files:** Create `FractalPainter.swift`; test `PlumaPlotTests/FractalPainterTests.swift`

**Produces:** `@Observable FractalPainter` with `picture: (image, request, blockSize)?` and
`paint(_: FractalRequest)` and `stop()`.

- [x] Test that it ends with the sharp picture of the last request, and that a picture appears while
      requests keep coming every few milliseconds; see it fail
- [x] Implement

### Task 3: State, view and sidebar

**Files:** Create `FractalExplorer.swift`, `FractalView.swift`, `FractalSidebar.swift`; modify
`PlumaPlot/Graph/GraphInput.swift` (adds `onMove`, `onClick` and `cursor`); test
`PlumaPlotTests/FractalExplorerTests.swift`, `PlumaPlotTests/GraphInputTests.swift`

**Produces:** `FractalExplorer { c, isHeld, isJuliaLarge, palette, detail }` with
`viewport(in: CGSize)`, `setViewport(_:in:)`, `home(in:)`, `follow(_: CGPoint, in:)`,
`hold(_: CGPoint, in:)`, `swap()`, `visit(_: FractalPlace, in:)`, `steps(for: GraphViewport)`.

- [x] Test following, holding and letting go, swapping with separate positions, places, that detail
      rises with the zoom, and that a click isn't a drag; see it fail
- [x] Implement the model and input, then the view and sidebar

### Task 4: Switch

**Files:** Create `PlumaPlot/Support/ModeSwitch.swift`; modify `ContentView.swift`,
`PlumaPlotApp.swift`, `Support/WindowControls.swift`; test `PlumaPlotTests/FractalViewTests.swift`

**Produces:** `AppMode { .graph, .fractal }`, a View menu with ⌘1 and ⌘2.

- [x] Implement. The function sidebar stays alive but hidden, so its keyboard and scroll position stay
- [x] Run all tests, then check both modes in the running app

### Task 5: Graphics chip

**Files:** Create `PlumaPlot/Fractal/FractalShader.swift`; modify `FractalRenderer.swift`,
`FractalPainter.swift`; test `PlumaPlotTests/FractalShaderTests.swift`

**Produces:** `FractalShader.load() async -> FractalShader?`, `FractalShader.ready` (nil until loaded),
`FractalShader.canDraw(_: FractalRequest, blockSize: Int) -> Bool`,
`image(for:blockSize:) async -> CGImage?`; `FractalRenderer.processorImage(for:blockSize:)`.

- [x] Test that both versions agree at several zooms up to the handover, that the processor gets what
      is too deep or too large for the shader, odd sizes, and cancelling; see it fail
- [x] Implement, with command buffers of at most 2.5 × 10⁸ steps
- [x] Measure through the painter, and check it in the running app
