# Fractal mode

**Intent.** Explore the Mandelbrot set and Julia sets by eye, in a mode of its own next to the graph.

## Approaches

How the pictures are calculated:

1. **On the graphics chip, and on the processor when zoomed in very far (picked).** The chip only has
   single precision, so each number is stored as two of them. That is accurate up to a zoom of about
   10⁹ and took 1 to 80 ms per picture there on an M4 Pro. Beyond, the processor takes over with
   double precision, up to about 10¹². It costs a second version of the calculation.
2. Only on the processor, with all cores. One version, but often 10 times slower or more. This came
   first.
3. Plain single precision on the graphics chip. Up to 4 times faster still, but it visibly differs
   after a zoom of a few hundred times.
4. As another kind of row in the function list. Formulas only handle real numbers, and a picture that
   fills the view would hide the curves.

Which formulas: only the classic z² + c (picked), rather than higher powers or typed formulas.
Others were added later, in [fractal formulas](2026-12-25-fractal-formulas-design.md).

## Behavior

- A Graph/Fractal switch at the top left, below the window's buttons, also in the View menu (⌘1 and ⌘2). Each mode
  stays as it was left.
- The Mandelbrot set fills the window, with a small Julia set in the bottom-left corner.
- The small picture can be dragged to any corner, and goes to the nearest one when let go. Its context
  menu has the corners too. In the bottom ones it stays above the window's buttons, and at the top left below the switch. A button on it hides
  it, and leaves two in the same corner: one to show it again, and one to swap the sets as below.
- The Julia set is for the marked point c of the Mandelbrot set. Only dragging the
  marker moves it, not a click.
- c starts at 3/16. In 1906, Fatou described two Julia sets of quadratic functions, the first to be
  studied as a whole except for the circle of z². (z + z²) / 2 is z² + 3/16, moved and scaled.
  z² / (z² + 2) is z² + 2, but that is all dust, and outside of the Mandelbrot set.
  Source: Audin, *Fatou, Julia, Montel*, examples I.4.2 and I.4.3 (which misprints 3/16 as 1/8).
- A button on the small picture swaps the two. While the Julia set is the large one, c stays the same
  and the small Mandelbrot set shows where it is.
- The marker can be dragged, on the large Mandelbrot set and on the small one, and the Julia set changes
  along with it. The pointer turns into a hand over it. The small Mandelbrot set always shows all of the
  set, so fine changes are for the large one.
- Drag to pan, scroll or pinch to zoom. The zoom buttons work as on the graph. Each set keeps its own
  position. The small picture always shows its whole set.
- Double-clicking and holding the mouse zooms in for as long as it is held, and out with Option. What is
  under the pointer stays there, also when the pointer moves. The scale doubles twice a second.
- The sidebar has, from top to bottom, and without scrolling at the window's default size:
  - A control that shows which set is the large one, and swaps them. Replaced by two pickers in
    [fractal pickers](2026-12-28-fractal-pickers-design.md), which make the sidebar longer.
  - Places of that set (for Julia sets changed by
    [places in Julia sets](2026-12-28-julia-places-design.md)), as small pictures in the current colors: the whole Mandelbrot set and 11 parts
    of it, or 12 Julia sets, with the one shown at first among them. The one that is shown has a ring
    around it until it is left. They are on pages of three by two at any width. Sliding two
    fingers to the side turns the page, as do the buttons below. Each set opens at the page with the
    place that is shown, or else at the first.
  - The real and imaginary part of c, to read, type, or change in steps. A step is a few pixels at any
    zoom, and ten times that with Shift. Text that isn't a number stays, outlined and with an
    explanation. Otherwise there is a hint on how to drag the point.
  - 30 color schemes, all visible at once as small gradients, similar ones next to each other. The name
    of the one in use, or under the pointer, is next to the title. The inside of a set is always black.
  - Detail: how many steps are tried before a point counts as inside. It rises by itself while zooming
    in, and a slider multiplies it.
- The sidebar follows Apple's Human Interface Guidelines: what is used most comes first, everything that
  can be clicked reacts to the pointer, and small text has a contrast of at least 4.5 to 1 in light and
  dark. It can also be hidden and shown from the View menu.

## Constraints

- No added library. The shader is compiled by the app when first needed, as building one into the app
  takes Xcode's separate Metal toolchain. The processor draws until it is ready, or if it can't be used.
- Both versions of the calculation give the same picture, so that the handover can't be seen.
- Work for the graphics chip is split up, so that a slow picture doesn't hold up the rest of the screen
  and can be abandoned.
- Drawing never blocks the window. A picture that is out of date is abandoned, and the last one is
  moved and scaled until the next is ready.
- The graph mode doesn't change, apart from the switch, and later a
  [button for the grid](2026-12-28-fractal-grid-design.md).

## Non-goals

Saving pictures, animation, other formulas, zooming beyond double precision, and search or the math
keyboard in this mode.

## Left to the builder

The color schemes, the choice of places, the numbers behind the detail, and marker styling.
