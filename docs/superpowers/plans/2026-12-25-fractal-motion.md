# Fractal in Motion Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Make the fractal look like one continuous picture while it is dragged and zoomed.

**Architecture:** `FractalLayers` is a value with up to three pictures and the rules for combining them.
`FractalPainter` fills it. `FractalExplorer` holds where a glide goes, and `FractalView` advances it
with each frame. Jumps are counted by the explorer, and make the painter keep the old layers to fade from.

**Tech Stack:** Swift, SwiftUI, AppKit, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-25-fractal-motion-design.md`

## Global Constraints

- The graph mode doesn't change, though it shares the zoom buttons and the input view.
- Drawing never blocks the window, and nothing is calculated at rest.
- The picture at rest is the same as today, pixel by pixel.
- Nothing is committed, as the fractal mode itself isn't yet.

## Review Focus

- Dragging the point while pictures are quick: no blocky flash between two sharp ones (Task 1).
- Moving the detail slider while pictures are slow: it still shows its effect right away (Task 1).
- Picking a place while the old one is still being calculated: the old one doesn't appear in the new
  place (Task 3).
- Reset View when already there, or picking the same place twice: the picture stays (Task 3).
- Swapping the sets in the middle of a glide: the other set doesn't move (Task 2).

### Task 1: Layers

**Files:** Create `PlumaPlot/Fractal/FractalLayers.swift`, `PlumaPlotTests/FractalLayersTests.swift`;
modify `FractalPainter.swift`, `FractalView.swift`, `PlumaPlotTests/FractalPainterTests.swift`

**Produces:** `FractalPicture` is a view, so the value is `FractalLayer { image, request, blockSize }`;
`FractalLayers { backdrop, rough, sharp }` with `add(_: FractalLayer)` by block size (16, 4, 1),
`visible(at: GraphViewport) -> [FractalLayer]`, `match(_: FractalRequest) -> Bool`, `hasRoom(for:)`;
`FractalLayer.frame(on: GraphViewport, in: CGSize) -> CGRect`;
`FractalPainter(isExplorable: Bool)` with `layers`; `FractalPicture(isExplorable:)`.

- [x] Test the layers: order from back to front; a rough one doesn't remove a sharp one; another set, colors
      or detail at the same position removes the others; sharp is hidden from 4 times on; see it fail
- [x] Test the painter: at rest it has the sharp picture and a backdrop 4 times the size; layers cover the
      view while it moves; a quick picture with another point never shows a rough one alone; small ones get
      neither backdrop nor extra width; see it fail
- [x] Implement. Sharp pictures expected to take under 200 ms are finished while the look stays the same

### Task 2: Glide

**Files:** Modify `FractalExplorer.swift`, `FractalView.swift`, `Graph/GraphInput.swift`,
`Support/WindowControls.swift`, `ContentView.swift`; test `FractalExplorerTests.swift`,
`GraphInputTests.swift`, `FractalViewTests.swift`

**Produces:** `FractalExplorer.zoom(by: Double, around: CGPoint, in: CGSize, glides: Bool)`, `isGliding`,
`advanceGlide(by: Double, in: CGSize)`; `GraphInput.onZoomStep: ((Double, CGPoint) -> Void)?`, used for lines
of the mouse wheel instead of `onZoom` if set; `ZoomControls(onZoom:onHome:homeHelp:)`.

- [x] Test that a glide ends at the goal, keeps the anchor in place, adds up, stops at the limits, ends with
      `setViewport`, `swap` and `visit`, and doesn't happen without `glides`; that wheel lines are steps and
      trackpad scrolling isn't; see it fail
- [x] Implement. The rest of the way shrinks by a constant share per time, with 40 ms as the time constant

### Task 3: Fades

**Files:** Modify `FractalExplorer.swift`, `FractalPainter.swift`, `FractalView.swift`, `ContentView.swift`;
test `FractalPainterTests.swift`, `FractalExplorerTests.swift`

**Produces:** `FractalExplorer.jumpCount`, `goHome(in:)`; `FractalPainter.paint(_:leaving: GraphViewport?)`,
`old: Old?`, `dropOld(_: Int)`.

- [x] Test that a jump keeps the old layers until dropped, that the new ones only have the new place, and
      that a jump to the same place changes nothing; see it fail
- [x] Implement

### Task 4: Check

- [x] Run all tests
- [x] Measure again with the finished painter, and compare the picture at rest with the renderer's
- [x] Look at panning, wheel zoom, buttons and places in the app's views, in a window of their own
- [ ] Look at it with Reduce Motion on. Only the zoom without a glide is tested
