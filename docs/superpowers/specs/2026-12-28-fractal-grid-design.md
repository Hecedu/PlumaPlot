# A grid on fractals

**Intent.** Read off where you are in the plane while exploring. Every point of the Mandelbrot set is a
value of c, and every point of a Julia set one that z starts with, so the grid is named after either.

This adds to the [fractal mode design](2026-12-24-fractal-mode-design.md).

## Approaches

1. **A layer of its own on top of the picture (picked).** It shares the graph's rules for spacing. Turning
   it on doesn't calculate anything again, and lines stay sharp while the picture is moved and scaled.
2. Drawn into the picture by the shader and the processor. Two more versions of it, recalculated each
   time, and blurred while zooming.
3. The graph's own drawing, reused as it is. Its colors are for a plain background, and its numbers
   overlap when zoomed in very far.

## Behavior

- A round button with a grid symbol shows and hides it. It is at the bottom left, next to the zoom buttons. It was a
  checkbox in the sidebar at first.
- It is off at first, and filled in the accent color while on. It stays as it is when swapping the sets or
  changing the formula.
- The graph has the same button. It hides the axes, numbers and names along with the lines, as on
  fractals. The graph's grid is on at first, and each mode keeps its own setting.
- Lines are 1, 2 or 5 times a power of ten apart, as on the graph, and adapt to the zoom. The axes stand
  out. There are no finer lines in between, as they would hide the details of the picture.
- The axes are named Re c and Im c on the Mandelbrot set and those of other formulas, and Re z and Im z on
  Julia sets.
- Numbers follow their axis, or stay at the edge if it is out of view. They keep clear of the
  sidebar, the window's buttons and the small picture.
- Zoomed in very far, numbers have so many decimals that they would overlap. Some are left out then, but
  all lines stay.
- Lines are light with a dark outline, and numbers are on a dark backing, to be seen on any colors.
- Only the large picture has a grid. The small one and those in the sidebar have no room for it.

## Guidelines

From Apple's Human Interface Guidelines, as of 2026-12-28:

- [Toggles](https://developer.apple.com/design/human-interface-guidelines/toggles): a button that is
  on or off has a symbol, and a fill that makes the difference obvious.
- [Buttons](https://developer.apple.com/design/human-interface-guidelines/buttons): a tooltip says what a
  button without text does.
- [Charts](https://developer.apple.com/design/human-interface-guidelines/charts): familiar sequences of
  numbers, and few enough lines not to distract from what they are for.
- [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility): numbers
  have a contrast of at least 4.5 to 1 on any picture, and lines are stronger with Increase Contrast.

**Where it departs:** the grid is white on black in light mode too, rather than in system colors, as it is
over a picture and not over the window. The button is 32 points high, like those next to it. That is more than
the smallest size for macOS, 20 points, but less than the 44 that the page on buttons gives as a general rule.

## Non-goals

A menu command, a grid on the small pictures, polar grids, and a choice of spacing.
