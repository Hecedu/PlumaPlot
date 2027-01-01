# Saving in fractal mode

**Intent.** Keep what was found or typed, to get back to it after quitting: formulas, places in a formula's
set, Julia sets, and places in a Julia set. Approved on 2026-12-29.

This adds what the [fractal formulas](2026-12-25-fractal-formulas-design.md),
[fractal pickers](2026-12-28-fractal-pickers-design.md) and
[places in Julia sets](2026-12-28-julia-places-design.md) designs left out.

## Approaches

For what a saved formula opens with:

1. **Both pickers, like a famous one, and the fields only to edit it (picked).** It can have places and
   Julia sets of its own.
2. Only the fields, as Custom does. Less work, but nothing can be saved in it.
3. The fields above both pickers. Everything at once, but a much longer sidebar.

For where saved things are:

1. **In the galleries, after those that come with the app (picked).** As with palettes, and nothing new to
   learn.
2. A list of favorites of its own. All in one place, but away from the formula they belong to.

## Behavior

```
[ Formula |  Places  ]       [ Julia Sets | Places ]
        z² + c
 ▢ Reeds  ▢ Bay  ▣ My Place   ▢ Spear  ▣ My Julia Set
     ‹ 3 of 3 ›      ✎ +          ‹ 5 of 5 ›      ✎ +
```

- **Saving.** + is below each gallery of places and Julia sets. It saves what the big picture shows, or in
  Julia Sets the point c in use, and lets a name be typed right away. The gallery goes to its page.
- + is dimmed if there is nothing new to save: the big picture shows the other set, or something that is in
  the gallery already. Places found in a Julia set have no names, so they can be saved.
- **Formulas.** Custom stays the place to type, and gets a Save Formula button, dimmed while the text can't
  be read. The saved formula is opened, with the point and position that Custom had. Custom keeps its text.
- Saved formulas follow Custom in the gallery, and have both pickers. Their places start with Whole Set.
  Their Julia sets are only one's own, with a hint while there are none.
- **Editing a formula.** Its fields take the place of the pickers, with a name. Changes show in the picture
  and are saved as soon as the text can be read. "Formulas" goes back to the pickers of that formula.
- **Places in a Julia set** are there whenever that exact set is in use, after those the app finds. Saving
  one in a set that isn't in the gallery also saves the set, as one step to undo.
- **What a place has:** its center and width. Not the colors or detail, which stay as they are.
- **Names.** "My Place", then "My Place 2" and so on, and the same with "My Julia Set" and "My Formula". If
  nothing is left of a name, it goes back to what it was.
- **Changing.** A pencil next to the + while one's own is in use, for renaming and deleting. Control-click
  has Rename… or Edit…, and Delete. VoiceOver has them as actions.
- **Undo.** Saving, renaming, editing and deleting can each be undone. Deleting needs no confirmation.
- **Deleting** a formula or Julia set also deletes the places in it, and undoing brings all of them back.
  Deleting the formula in use goes to the last famous one, also in other windows. The picture stays when
  deleting a place or Julia set.
- All windows have the same saved things.
- The typeset formula moves above the thumbnails, below the tabs, and stays there in either tab. The top
  picker is one line higher, so that both the formula and the page buttons have room.
- A found place that is saved is replaced by the saved one, as they would look the same.

**Saved** in the app's preferences, as text and numbers. What can't be read is skipped, never a crash.

## Guidelines

From Apple's Human Interface Guidelines, as of 2026-12-29:

- [Collections](https://developer.apple.com/design/human-interface-guidelines/collections): a standard grid.
- [Popovers](https://developer.apple.com/design/human-interface-guidelines/popovers): a small one for a name,
  which points to its button and keeps what was typed when it closes.
- [Context menus](https://developer.apple.com/design/human-interface-guidelines/context-menus): few items,
  hidden rather than dimmed, and all of them elsewhere too.
- [Undo and redo](https://developer.apple.com/design/human-interface-guidelines/undo-and-redo): names that say
  what is undone, and the result brought into view.
- [Text fields](https://developer.apple.com/design/human-interface-guidelines/text-fields): a label besides
  the hint inside.
- [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility): controls of
  28 points, and more than color to show a choice.

**Where it departs:** the sidebar gets one line longer, so more of it needs scrolling in a small window. The
+ and pencil have no commands in the menu bar, like those of the palettes.

## Non-goals

Saving pictures, colors or detail with a place, reordering, sharing or exporting, and opening where one left
off after quitting.
