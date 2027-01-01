# Fractal palettes

**Intent.** Bigger previews of the fractal colors in a tidier sidebar, like the galleries above them, and
palettes of one's own that are there again the next time. Approved on 2026-12-28.

## Approaches

For where a palette is edited:

1. **In place of the grid (picked).** Like the custom formula. The picture stays in view and changes along.
2. A popover. It would close as soon as the color panel is clicked.
3. A sheet. It would cover the picture, and block it while choosing colors.

For how many there are, and whether they are kept:

1. **Several, kept after quitting (picked).** Choosing colors takes effort. The first thing the app saves.
2. Several, gone after quitting, like typed formulas.
3. One custom palette, gone after quitting.

## Behavior

```
Colors                    Dusk      ‹ Colors
  ◉        ◯        ◯               Custom Palette
 Dusk   Midnight  Delft             Name  [My Palette]
  ◯        ◯        ◯               (●)(●)(●)(●)(●)   − +
Glacier   Reef    Lagoon            [Delete]
  ◯        ◯        ◯
Peacock  Aurora   Firefly
       ‹ 1 of 4 ›          +
```

- **Grid.** Three by three, in pages, with the arrows and two-finger sliding of the galleries above. It opens
  at the palette in use. Pages that aren't full are as high as the others.
- **Previews** are circles. The colors run around them, as palettes repeat without a seam. The name is below,
  and that of the palette in use next to the title, also if it is on another page.
- **New.** The + is on every page. It copies the palette in use, uses the copy and opens the editor.
- **Editor.** A name, and two to eight colors, each a circle that opens the color panel. − removes the last
  color and + adds one. Every change shows in the picture and is saved right away. "Colors" goes back.
- **Names.** "My Palette", then "My Palette 2" and so on. A copy made with Duplicate is "Dusk Copy". If
  nothing is left of a name when leaving the field, it goes back to what it was, as in the Finder.
- **Edit.** A pencil next to the + while a palette of one's own is in use, as a menu that needs a
  Control-click can't be the only way.
- **Menu.** Control-click a palette of one's own for Edit…, Duplicate and Delete, and a built-in one for
  Duplicate. VoiceOver has them as actions.
- **Undo.** Adding, deleting, renaming and changing colors can each be undone. All choices in the color
  panel for one color are one step, until it is opened again.
- **Delete** needs no confirmation, as it can be undone. If the palette was in use, the one before it in the
  grid is used, and undoing uses it again.
- All windows have the same palettes. A palette in use in another window changes there too.

**Saved** as names and colors, in the app's preferences. What can't be read is skipped, never a crash.

## Non-goals

Uneven spacing of colors, reordering, sharing or exporting palettes, and saving which one is in use.

## Guidelines

From Apple's Human Interface Guidelines, as of 2026-12-28:

- [Collections](https://developer.apple.com/design/human-interface-guidelines/collections): a standard grid,
  with room around the pictures for the ring.
- [Color wells](https://developer.apple.com/design/human-interface-guidelines/color-wells): the color picker
  of the system, and a highlight on the color it is open for.
- [Popovers](https://developer.apple.com/design/human-interface-guidelines/popovers) and
  [sheets](https://developer.apple.com/design/human-interface-guidelines/sheets): neither fits, as above.
- [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility): controls of
  28 points, more than color to show a choice, and everything in the menu also elsewhere.

**Where it departs:** [page controls](https://developer.apple.com/design/human-interface-guidelines/page-controls)
are dots, but the galleries above have arrows and "1 of 4", which works with a mouse and any number of
palettes. The wells are circles rather than the system's, to match the previews and the colors of curves.
