# Places in Julia sets

**Intent.** Suggest where to go inside a Julia set, as the sidebar does for the Mandelbrot set. Until now
its gallery only had whole Julia sets to choose from.

This changes the places in the [fractal mode design](2026-12-24-fractal-mode-design.md). How the galleries
are arranged was later changed by [fractal pickers](2026-12-28-fractal-pickers-design.md).

## Approaches

1. **Places found by the app (picked).** They work for any point c, also a dragged or typed one, and for
   custom formulas. They can't have names, so they are labeled by zoom.
2. Places picked by hand. They would have names, but there would be about 300 to pick for the 60 famous
   Julia sets, and none for other points.
3. One gallery, in which the places of a set replace the sets, with a button to go back. It takes less
   space, but more clicks to compare sets.

## Behavior

- While the Julia set is the large one, the sidebar has two galleries in place of one. The Mandelbrot
  set's stays as it is.
- **Julia Sets:** the 12 sets, in pages of three. The one that is shown stays marked while exploring it,
  and its name is next to the title. Picking one shows all of it. Custom formulas don't have this gallery.
- **Places in This Set:** Whole Set, and up to five places at 5×, 20×, 100×, 500× and 2,500×, in pages of
  three. The one that is shown is marked until it is left.
- Places without much to see are left out, and after two of them the search ends. Smooth sets, such as the first one, have fewer or none.
- The same set always has the same places.
- After the point c or the formula changes, places are looked for again, but not before the mouse button
  is let go. Until they are found, the last ones stay but can't be picked, as they are for another set.
- Nothing below moves when the number of places changes.

## Findings

Measured on 2026-12-28 with the 60 famous Julia sets and six custom ones, on one core:

- 80 ms per set on average, and at most 0.6 s. A debug build that counts code coverage, as this project's
  does, takes up to 4 s for the Burning Ship.
- Spreading a search over all cores made it up to 8 times slower in such a build, as the cores share the
  counters.

## Guidelines

From Apple's Human Interface Guidelines, as of 2026-12-28:

- [Sidebars](https://developer.apple.com/design/human-interface-guidelines/sidebars): no more than two
  levels, each group with a short title.
- [Collections](https://developer.apple.com/design/human-interface-guidelines/collections): a standard row
  or grid for pictures, and no change of layout that wasn't asked for.
- [Page controls](https://developer.apple.com/design/human-interface-guidelines/page-controls): centered
  below the pages, for lists in order.

**Where it departs:** the sidebar gets longer, so more of it needs scrolling at the window's default size.

## Non-goals

Names for places that were found, finding places in the Mandelbrot set, and saving places, which was added
later in [saving in fractal mode](2026-12-29-fractal-saving-design.md).

## Left to the builder

How places are found and rated.
