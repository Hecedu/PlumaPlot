# Fractal pickers

**Intent.** Choose everything in the fractal sidebar by its picture, and see the formula and the Julia set
at once. Until now the formula was in a menu, and the big picture decided which gallery was there.

This replaces the menu of the [fractal formulas design](2026-12-25-fractal-formulas-design.md), and the
control that swaps the sets and the galleries below it of the
[fractal mode](2026-12-24-fractal-mode-design.md) and
[places in Julia sets](2026-12-28-julia-places-design.md) designs.

## Approaches

1. **Two pickers below each other, each with two tabs (picked).** One for the formula and its places, one
   for the Julia set and its places. Both levels are always there.
2. All four galleries below each other. Nothing to switch, but about twice as long.
3. Keep swapping the galleries with the big picture. Shorter, but a Julia set can't be chosen while looking
   at the Mandelbrot set.

For the way out of Custom, as its fields take the place of the pickers:

1. **A button above the fields that goes back to the formulas (picked).**
2. Keep the formula gallery, and hide only the rest. Not what was asked for.

## Behavior

```
[ Formula |  Places  ]           Custom chosen:
 ▣ Mandel  ▢ Cubic   ▢ Quartic    ‹ Formulas
 ▢ Ship    ▢ Tricorn ▢ Custom     Custom Formula
        z² + c                    Next z      [z^2 + c]
[ Julia Sets | Places ]           z starts at [0      ]
 ▣ Fatou   ▢ Rabbit  ▢ Dendrite   z² + c
       ‹ 1 of 4 ›
```

- **Top picker.** *Formula* has the five famous ones and Custom, and the typeset formula in use below.
  *Places* has the 12 places of that formula, in pages of six.
- **Bottom picker.** *Julia Sets* has the 12 of the formula in use. *Places* has those found in the Julia set
  in use, also while that is the small picture. Both in pages of three.
- The tabs only change the thumbnails, never the big picture. They stay as they were left when switching to
  the graph and back.
- Picking a formula or one of its places makes that formula's set the big picture. A formula opens where it
  was left, also if it is the one in use and its Julia set was big.
- Picking a Julia set or a place in it makes the Julia set the big picture.
- The formula and the Julia set in use are marked, also while they are in the small picture. A place is
  only marked while the big picture shows it.
- The button on the small picture is what swaps the two without picking anything.
- **Custom** hides both pickers. In their place are a button, "Formulas", and the fields and typeset formula
  as before. The button goes back to the last famous formula, where it was left. What was typed is kept.
- Custom's thumbnail has a symbol until a formula was typed, and then its picture. The first time, it still
  starts with the formula, point and position that were shown.
- The point, colors and detail stay below in both.
- Changing tabs or formulas moves nothing below.

**What goes away:** places found in the Julia sets of a custom formula, and the note with the Julia set's
name, which is below its marked thumbnail.

## Guidelines

From Apple's Human Interface Guidelines, as of 2026-12-28:

- [Segmented controls](https://developer.apple.com/design/human-interface-guidelines/segmented-controls):
  to switch views in an inspector, with nouns of similar length.
- [Tab views](https://developer.apple.com/design/human-interface-guidelines/tab-views): no pop-up button to
  switch, and similar content in each tab.
- [Collections](https://developer.apple.com/design/human-interface-guidelines/collections): a standard grid
  for pictures, and no change of layout that wasn't asked for.
- [Toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars): the standard symbol to
  go back, and no label that says Back.
- [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility): controls of
  28 points, and more than color to show a choice. The marked name is bold as well.

**Where it departs:** the sidebar gets longer, so more of it needs scrolling in a small window. Tabs should
only affect their own pane, but the bottom picker follows the formula of the top one.

## Non-goals

Several custom formulas, saving, and places in the sets of a custom formula. They were added later, in
[saving in fractal mode](2026-12-29-fractal-saving-design.md).
