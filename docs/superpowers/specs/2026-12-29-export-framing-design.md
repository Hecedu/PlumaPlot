# Framing an export

**Intent.** Until now an export had the shape of the window. A picture for a phone, a post or a slide had to be
cropped in another app, which cuts off numbers and makes them too small or too large. Exporting should offer the
shapes people need, and let them place the plot in it until it looks as they want.

The goal was “preset aspect ratios for different purposes, devices and social media” and “UX functionality to
properly align the plots”, on all modes. The decisions below are my calls, as it was asked to go ahead without
questions. “Table” in the goal was read as tablet.

## Approaches

1. **A sheet with a live preview, then the save panel (picked).** The preview is the picture itself, so what is
   seen is what is saved. There is room for controls, and nothing in the window changes.
2. A crop frame on top of the window. It would compete with the sidebar, the search panel and the buttons, a tall
   phone would be tiny in a wide window, and the view of the graph would have to be put back afterwards.
3. A preview in the save panel's accessory view. There is little space, and the panel belongs to another process,
   which makes dragging in it unreliable.

## Shapes

| Group | Shape | Pixels |
| --- | --- | --- |
| | As in Window | as large as the graph, twice as many pixels |
| Devices | Phone, Tablet, Laptop, Desktop | 1206 × 2622, 2064 × 2752, 2880 × 1800, 3840 × 2160 |
| Social media | Square, Portrait Post, Story, Link Preview, Video Thumbnail, Banner | 1080 × 1080, 1080 × 1350, 1080 × 1920, 1200 × 630, 1280 × 720, 1500 × 500 |
| Documents | Slide, Classic Slide (4:3), A4, US Letter | 1920 × 1080, 1440 × 1080, 2480 × 3508, 2550 × 3300 |
| | Custom | typed, 16 to 8192 on a side |

- They are named after what they are for, not after companies, as those change their sizes.
- All but *Square* and *As in Window* can be turned to portrait or landscape.
- The picture isn't scaled to its shape but **laid out** for it: numbers and lines are as large as they should be on
  a phone, a page or a slide.
- *Medium* has exactly the pixels above. *Small* has half as many on a side, and *Large* twice as many, up to 8192.
- **Covered parts.** A phone's clock and a story's buttons cover the top and bottom. The preview shades those parts,
  and fitting stays clear of them. For stories they are 250 of 1920 pixels, which most guides agree on. For the
  lock screen of a phone they are an estimate.

## Placing the plot

- **Directly:** drag to move, scroll or pinch to zoom, arrow keys to nudge (with Shift by ten points). Dragging
  snaps to the alignments below and to thirds, with a line that shows where. ⌘ turns that off. In 3D, dragging turns
  the cube as in the window, and moves it with Shift or after choosing Move.
- **Turning a fractal** (added 2026-12-30): a two-finger twist on the preview, with the same quarter turns to feel as in
  the window, or the buttons Rotate Left (⌘L) and Rotate Right (⌘R) below it. It starts at the angle of the window, and
  only changes the picture. *Reset View* goes back to that angle. The buttons keep the alignment. A twist turns around
  the pointer and releases it, but for a *Whole Set* that is aligned both ways. Graphs in 2D and 3D have none of this.
- **Align** chooses what the rest is about:
  - *View in Window*, in all modes. The start: everything that was in the window is in the picture, with more of the
    plane around it if the shape is another.
  - *Plots*, the box around the curves that were in view and all points, or *Origin* in the 2D graph.
  - *Cube* in 3D, and *Whole Set* for fractals.
- **Horizontal and vertical alignment**, each on its own; **Fit** (all of it) or **Fill** (no space around it);
  and a **margin**.
- Alignment is a rule and not a single move: it still holds after choosing another shape, turning the cube or
  zooming with the buttons. Moving by hand releases it, which the controls show by having nothing selected.
- **Guides** for the center or thirds. They are never in the file.
- The grid can be left out, and the appearance chosen, as they change what a picture needs.

## How it works

All three modes are a plane with something on it: the plane of x and y, the complex plane, or that of the screen
with the middle of the cube at its origin. So one `GraphViewport`, a center and points per unit, places all of them,
and `PictureFraming` has no code for a mode.

- `Export/PictureShape.swift`: the shapes.
- `Export/PictureFraming.swift`: alignment, zoom, snapping. Only numbers.
- `Export/PictureSubjects.swift`: what there is to align in a scene.
- `Export/ExportModel.swift`: what is chosen in the sheet.
- `Export/ExportSheet.swift`, `ExportPreview.swift`: the sheet.
- `Export/ExportPanel.swift`: only the name and place are left.

Canceling the save panel leads back to the sheet, as it was. The format, shape and size are kept for the next export
of the window. Placement starts over, as the graph is another.

## Guidelines

From Apple's Human Interface Guidelines, as of 2026-12-29:

- [Sheets](https://developer.apple.com/design/human-interface-guidelines/sheets): one at a time, so the first closes
  before the save panel opens and comes back if that is canceled. Can be resized for a clearer view.
- [Pop-up buttons](https://developer.apple.com/design/human-interface-guidelines/pop-up-buttons): for the long list
  of shapes, with a useful default and Custom at the end.
- [Segmented controls](https://developer.apple.com/design/human-interface-guidelines/segmented-controls): alignment,
  with symbols only and a tooltip for each.
- [Sliders](https://developer.apple.com/design/human-interface-guidelines/sliders): the margin, with live feedback.
- [Gestures](https://developer.apple.com/design/human-interface-guidelines/gestures) and
  [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility): everything that can be
  dragged also has buttons, keys and VoiceOver actions.
- [Buttons](https://developer.apple.com/design/human-interface-guidelines/buttons): turning has symbols with tooltips,
  right below the preview they act on.
- [Layout](https://developer.apple.com/design/human-interface-guidelines/layout): related options in groups; the
  fields for a custom size only show up when they are needed.

**Where it departs:** the guidelines suggest a panel rather than a sheet for changing something repeatedly while
watching the result. Here the result is in the sheet itself, and it belongs to one window. Controls that a shape
doesn't have are dimmed rather than hidden, but for the fields of a custom size.

## Non-goals

Titles, captions and watermarks, several shapes in one export, own presets with names, sharing straight to other
apps, cropping a 3D model.
