# Fractal sidebar pages

**Intent.** See all controls of a kind without scrolling. The fractal sidebar is about 990 points tall at its
usual width, and the default window shows about 590 of them.

This splits the sidebar of the [fractal pickers design](2026-12-28-fractal-pickers-design.md), which already
noted that it gets too long for a small window.

## Approaches

1. **Three pages: Formula, Julia Set and Style (picked).** About equally tall, and each fits.
2. Two pages. The formula and the Julia set together already need about 630 points.
3. Sections that open and close. Still scrolls once a few are open.

## Behavior

```
[ Formula | Julia Set | Style ]    always at the top
Formula            Julia Set             Style
[Formulas|Places]  [Julia Sets|Places]   Colors
 formula in use     three thumbnails      nine palettes
 six thumbnails     Julia Set Point       Detail
```

- Each page fits windows down to about 530 points, or 565 with the widest sidebar. It scrolls in smaller ones.
- The fields of a custom formula are on the Formula page, and those of a custom palette on the Style page.
  The other pages stay available, and the fields are still there when coming back.
- Menu commands that lead to something in the sidebar open its page. So does undoing or redoing a change to
  a formula, place, Julia set or palette.
- Changing pages never changes the picture. What was typed is kept, as when leaving a field.
- Each window remembers its page while it is open, also when switching to the graph. It isn't saved in files.
- The upper picker's first tab is called Formulas, as the page is called Formula.

## Guidelines

From Apple's Human Interface Guidelines, as of 2026-12-31:

- [Segmented controls](https://developer.apple.com/design/human-interface-guidelines/segmented-controls):
  to switch views in an inspector, with a few nouns of similar length.
- [Tab views](https://developer.apple.com/design/human-interface-guidelines/tab-views): closely related
  content, no more than six tabs, and no pop-up button to switch.
- [Layout](https://developer.apple.com/design/human-interface-guidelines/layout): show less at once, and the
  most important first.
- [Sidebars](https://developer.apple.com/design/human-interface-guidelines/sidebars): nothing critical at the
  bottom, which is why the pages are switched at the top.

**Where it departs:** the first two pages have tabs of their own below the page switcher, as both galleries at
once would barely fit. Tabs should only affect their own pane, but the Julia sets follow the formula.

## Non-goals

Menu commands or shortcuts for the pages, and pages in the sidebar of the graph.
