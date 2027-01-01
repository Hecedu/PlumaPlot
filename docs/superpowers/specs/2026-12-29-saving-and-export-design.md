# Saving and exporting

**Intent.** What someone made should still be there tomorrow, and be usable elsewhere. Until now, closing a
window lost its rows and views, and nothing could leave the app but numbers.

The goal was "versions of saving and export on all modes". The decisions below are my calls, as it was asked to
go ahead without questions.

## Approaches

1. **Document windows from the system, `DocumentGroup` with `ReferenceFileDocument` (picked).** New, Open, Open
   Recent, Save, Duplicate, Rename, Move To, Revert To, versions, autosaving and restoring come with it, and
   work like in other apps. The new `Document` protocols need macOS 27, and the app runs on 26.4.
2. `NSDocument` with a hosting view. The same features, but the menus get what they do from SwiftUI's focused
   values, which need a SwiftUI scene.
3. Own Save and Open commands for the windows there are. Autosaving, versions and recent files would be missing
   or made again.

`FileDocument` isn't used, as it makes every change to the file one to undo, and the sidebar has its own.

## Saving

- **One file is one window**, with all three modes: the rows of both graphs, where each is looked at from, and
  the fractal. It opens in the mode it was left in. A file for each mode would need three names for what is one
  window.
- Kept: rows of all kinds with their color, line and visibility; views; grids; orthographic and surface grid;
  the formula, point, colors, detail and place of the fractal, and how other formulas were left.
- Not kept: searches, the sidebar, and which row is being edited. They are about working, not about the graph.
- **Own formulas and palettes** are shared by all windows and not in the file's care, so the file has a copy of
  the ones in use. If the app doesn't have them, or has changed them since, the formula opens as the custom
  one, and the palette is used without being added to one's own.
- The format is JSON with a version, in files ending in `.plumaplot`. Files of a newer version aren't opened,
  with an explanation, as saving them would lose what this version doesn't know. Numbers out of range are
  brought back into it, and unknown values get the usual ones.
- A change to a row counts as a change to the file at once, also while typing. Moving the view, changing modes
  and exploring fractals are saved by themselves in a file. In a window that was never saved they don't count
  as a change, so closing it only asks to keep it if something was typed or changed in a row. (AppKit's
  “discardable” changes don't do that: it still asks about them, except for locked files.)
- The window has no title bar, so the name is shown at the top left next to the window's buttons, once there is one.
- Files can share a window as tabs. The system's bar would go across the sidebar and push it down, and can't be
  made narrower, so it is hidden and `WindowTabBar` shows the same tabs above the graph only. The sidebar keeps
  all of the height, and the name is only on the tab. The windows are still grouped by the system, so its menu
  commands and shortcuts for tabs work. Dragging a tab out of the window, or a window onto the tabs, doesn't;
  Move Tab to New Window and Merge All Windows do that.
- The app starts with an empty graph as before, not with a panel to choose a file.

## Exporting

**File > Export… (⇧⌘E)** exports what the mode in front shows. The format, shape and placement are chosen in a
sheet with a preview before the save panel; see [Framing an export](2026-12-29-export-framing-design.md), which
replaced the options in the panel.

| Mode | Formats |
| --- | --- |
| Graph | PNG, PDF with sharp lines and text at any size |
| 3D Graph | PNG, PDF, and STL for 3D printing, if a surface or solid is visible |
| Fractal | PNG, JPEG |

- A picture has the part in view, without the sidebar, buttons, search results and the point c. The grid is there
  if it is shown.
- **Size**: for the shape of the window, as on screen, twice and four times as many pixels, up to 8192 on a side. It
  starts at twice.
- **Appearance**: light or dark, for graphs. It starts with the one on screen. Paper wants light.
- The PDF of a 3D graph has numbers and names as text, and the graph itself as a picture.
- **STL**: triangles of all visible surfaces and solids, with z up. The format has no units, and slicers read
  millimeters, so the cube always becomes 100 mm wide. Solids are closed. Surfaces have no thickness, which the
  panel says. Curves, points and colors aren't in it.
- Fractals are calculated again at the size of the picture, which can take a while zoomed in far. A small
  indicator with Cancel shows up when an export takes longer than a moment. Other work goes on meanwhile, and the
  export is of what was there when it began.

## Parts

- `Document/WindowContent.swift`: what is kept, with the types of the app.
- `Document/WindowFile.swift`: the same as JSON.
- `Document/GraphDocument.swift`: between the system and the window; tells the system about changes.
- `Export/ExportOptions.swift`, `ExportPanel.swift`: the choices.
- `Export/PictureExporter.swift`: pictures and PDFs from the views that are on screen, without their controls.
- `Export/STLWriter.swift`: triangles.
- `Export/WindowExporter.swift`: the command, progress and errors.

## Guidelines

From Apple's Human Interface Guidelines, as of 2026-12-29:

- [File management](https://developer.apple.com/design/human-interface-guidelines/file-management): saves by
  itself, uses the system's panels, offers the format in the save panel, with options in its accessory view.
- [The menu bar](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar): the standard File
  menu; Export is only for formats that the app doesn't open. It is dimmed rather than hidden without a window.
- [Layout](https://developer.apple.com/design/human-interface-guidelines/layout): controls stay in the safe area,
  clear of the window's tabs, while the picture goes on behind them.
- [Progress indicators](https://developer.apple.com/design/human-interface-guidelines/progress-indicators): a
  spinner for work in the background, in one place, with Cancel.
- [Alerts](https://developer.apple.com/design/human-interface-guidelines/alerts): only when an export fails.

**Where it departs:** the name of the file is a label of its own rather than the title of the window, as there is
no title bar, so it can't be clicked to rename the file. File > Rename does that. The menu item is called Export…
rather than Export As…, as in Apple's own apps.

## Non-goals

Movies, animations, printing, Quick Look previews, colored 3D models, thickening surfaces, importing data, and
sharing links.
