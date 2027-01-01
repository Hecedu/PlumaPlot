# Newton's fractal, and + for formulas

**Intent.** Asked for on 2026-12-30: Custom should not be a thumbnail, but a + like in the other galleries,
with Newton's fractal in its place, and a custom formula needs a field for its name.

This replaces what the [fractal saving](2026-12-29-fractal-saving-design.md) design says about Custom and its
Save Formula button.

## New Formula

- + below the formulas makes "My Formula" from the one in use, without a change to the picture, and shows its
  fields: Name, Next z and z starts at. It is saved right away, as with palettes. Undo takes it back.
- There is no unsaved custom formula anymore, and no Save Formula button.
- A formula that came with a file and isn't among one's own is in the gallery of that window, with its name.
  + adds it as it is. Until then, nothing can be saved in it, and it can't be edited.
- Files from before still open. Their custom formula is called "My Formula".

## Newton

- (2z³ + c)/(c − 1 + 3z²) is Newton's method for (z − 1)(z² + z + c). For c = 1 that is z³ − 1, the famous
  picture. That is a Julia set, so it is the small picture at first. Like the others, the formula opens with
  the whole set of all c, which is also on its thumbnail (changed later on 2026-12-30, as asked).
- Its points don't get away, but settle at a root. The color is for how long that takes, and starts elsewhere
  in the palette for each root, by its direction. Black is for points that never settle.
- **Found from the formula:** if far away values come closer by the same factor from everywhere, nothing can
  get away, and points are colored by where they settle. So copies, and Newton's method for other equations,
  work as well. A setting for each formula would have to be saved, and explained.

## Guidelines

From Apple's Human Interface Guidelines, as of 2026-12-30:

- [Collections](https://developer.apple.com/design/human-interface-guidelines/collections): only things to
  pick are in the grid.
- [Buttons](https://developer.apple.com/design/human-interface-guidelines/buttons): a familiar symbol, with a
  tooltip that says what it does.
- [Text fields](https://developer.apple.com/design/human-interface-guidelines/text-fields): a label for each,
  stacked, with the same width.
- [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility): VoiceOver reads
  the + as New Formula.

**Where it departs:** the + is 28 points, not 44, like the other buttons of the sidebar.
