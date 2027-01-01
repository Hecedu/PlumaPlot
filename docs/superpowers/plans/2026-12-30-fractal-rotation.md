# Fractal Rotation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn the large fractal with a two-finger twist that snaps to quarter turns with a haptic tap.

**Architecture:** `GraphViewport` gets an angle, which its conversions between points and the plane use, so
that panning, zooming and moving the point follow. Pictures are calculated along turned rows. `FractalExplorer`
decides about snapping and says when to play the haptic.

**Tech Stack:** SwiftUI, AppKit, Metal, Swift Testing, macOS 26.4

**Spec:** docs/superpowers/specs/2026-12-30-fractal-rotation-design.md

## Global Constraints

- Angles are in radians, counterclockwise on screen, from -π to π. Quarter turns are exact.
- An angle of 0 gives the same numbers as before for the graph, and the same files.
- Snapping: caught at a multiple of 90°, held for 5°.
- Titles are exactly "Rotate Left" (⌘L) and "Rotate Right" (⌘R).
- Tests show no windows. Suites with windows run in one process.
- Not committed; the working tree has other unfinished work.

## Review Focus

- Pan or zoom while Rotate Left is still gliding: ends at the quarter turn, not in between.
- Zoomed in to the limit and turned: neighboring pixels still differ, and nothing drifts under the pointer.
- A fast twist past a quarter turn in one event: still caught.
- Old files and places without an angle, and ones with an angle that isn't a number: upright, no crash.
- Grid with both axes out of view at odd angles: no overlaps, nothing outside of its area.

### Task 1: View and pictures

**Files:** Modify `GraphViewport.swift`, `FractalRenderer.swift`, `FractalShader.swift`,
`FractalShaderSource.swift`; test in `GraphGeometryTests.swift`, `FractalRendererTests.swift`, `FractalShaderTests.swift`

**Interfaces:** Produces `GraphViewport.angle: Double`, `init(center:scale:angle:scaleRange:)`,
`turn(to: Double)`, `turn(to: Double, around: CGPoint, in: CGSize)`, `upright: GraphViewport`,
`turnedBack(to: Double) -> GraphViewport` (undoes `upright`); `FractalGrid.across`/`down: CGVector`, from one
point to the next.

- [x] Test: points go there and back at any angle; the pointer keeps its place when turning; panning follows
      the mouse; quarter turns are exact; `widen` keeps everything in place; `upright` and back
- [x] Test: a picture at 90° has the pixels of the upright one, turned; shader and processor agree at 30°
- [x] Implement and run the tests

### Task 2: What is on screen

**Files:** Modify `FractalLayers.swift`, `FractalView.swift`, `PlaneGrid.swift`; test in
`FractalLayersTests.swift`, `PlaneGridTests.swift`

**Interfaces:** Produces `FractalLayer.turn(on: GraphViewport) -> Double`, by which its frame turns about its
top left corner, clockwise; `PlaneGridLayout.Line` with `start` and `end` in place of `position`.

- [x] Test: a layer covers the same points of the plane after turning; room of a turned backdrop; lines go
      through their points, and numbers and names don't overlap or leave their area at any angle
- [x] Implement and run the tests

### Task 3: Twist, commands and glide

**Files:** Modify `FractalExplorer.swift`, `GraphInput.swift`, `FractalView.swift`, `SpaceGraphView.swift`,
`ContentView.swift`, `PlumaPlotApp.swift`; create `Fractal/FractalRotation.swift`; test in
`FractalRotationTests.swift`

**Interfaces:** Produces `FractalExplorer.twist(by: Double, around: CGPoint, in: CGSize) -> Bool` (whether it
was caught), `endTwist(around:in:glides:)`, `rotate(_: FractalTurn, around:in:glides:)`; `FractalTurn` (`left`, `right`,
`title`, `key`); `GraphInput.onRotate: (Double, CGPoint) -> Void`, `onRotateEnd: (CGPoint) -> Void`.

- [x] Test: held for 5°, then goes on; caught once per crossing; settles; the review focus; reset is upright;
      Reduce Motion counts as a jump
- [x] Implement and run the tests

### Task 4: Files, places and export

**Files:** Modify `FractalExplorer.swift` (`Content.View.angle`, `FractalPlace.Part.angle`), `WindowFile.swift`,
`FractalLibrary.swift`, `PictureSubjects.swift`; test in `WindowFileTests.swift`, `FractalLibraryTests.swift`,
`ExportTests.swift`

- [x] Test: angles are kept in files and places; none is written when upright; an export starts with the view of
      the window at its angle, and fits a turned set
- [x] Implement and run the tests

### Task 5: Check

- [x] All tests; pictures of the view at 0°, 30° and 90° with the grid
