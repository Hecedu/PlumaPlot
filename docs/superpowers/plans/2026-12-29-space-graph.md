# 3D Graph Implementation Plan

**Goal:** A third mode that graphs in space, with the features of the 2D graph.

**Spec:** docs/superpowers/specs/2026-12-29-space-graph-design.md

**Tech Stack:** SwiftUI, Metal with shaders from source, Swift Testing, macOS 26.4

## Global Constraints

- The 2D graph reads and draws exactly what it did before. All of its tests stay as they are, except for the
  place of the Fractal button.
- Each mode keeps its own rows, view, grid setting and search.
- Tests stay invisible (`HIDE_WINDOWS`), and look at pictures drawn off screen.
- Not committed; the working tree has other unfinished work.

## Review Focus

- Poles, jumps and edges of the domain: no walls where there is nothing, and no gaps.
- Zoomed far in or far from the origin: single precision only gets numbers relative to the cube.
- A row with an error while typing, removed or hidden rows, and changing sliders while a mesh is calculated.
- Two sidebars at once: commands, undo and focus go to the one in front.
- The narrowest window, with and without the sidebar.

## Tasks

- [x] 1. Reading: `SpaceStatement`, `and`, the vocabulary, sliders, typesetting, rows and tables
- [x] 2. View: `SpaceViewport` and `SpaceProjection`
- [x] 3. Meshes: surfaces, solids, curves, and the updater
- [x] 4. Drawing: renderer, grid, labels, markers
- [x] 5. Input: turning, moving, zooming, tracing
- [x] 6. Search
- [x] 7. The mode: switch, sidebar, buttons, menus, notes
- [x] 8. All tests, and a look at pictures of each kind of row
