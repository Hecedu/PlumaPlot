# Saving and Export Implementation Plan

**Goal:** Windows are saved as files, and each mode exports what it shows.

**Spec:** docs/superpowers/specs/2026-12-29-saving-and-export-design.md

**Tech Stack:** SwiftUI documents, AppKit save panel, ImageRenderer, Metal, Swift Testing, macOS 26.4

## Global Constraints

- All tests stay as they are. Tests stay invisible (`HIDE_WINDOWS`). Panels for files are canceled there, as
  another process draws them.
- Not committed; the working tree has other unfinished work.

## Review Focus

- Files that were changed by hand, cut short, or come from a newer version.
- Typing that isn't finished when the file is saved or the window is closed.
- Undo in document windows, and windows that were only looked at.
- Exports while the sidebar covers a part, in dark mode, and at four times the size.

## Tasks

- [x] 1. `WindowContent` and `WindowFile`, with the state of fractals
- [x] 2. Document type, sandbox access, `DocumentGroup`, changes, name
- [x] 3. Pictures and PDFs of all modes
- [x] 4. STL
- [x] 5. Panel, command, progress, errors
- [x] 6. All tests, and a look at exported files of each mode
