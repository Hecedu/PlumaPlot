# Curve tracing

**Intent.** Read values off a curve by dragging along it, without opening the search panel.

## Behavior

- Pressing the mouse on a curve grabs it. The area that counts reaches 10 points to
  either side of it (`CurveTracer.grabWidth`), so it is easy to hit. The pointer turns into a pointing hand over it.
- Of several curves in reach, the closest is grabbed, or the one drawn on top if equally close.
  Hidden functions and the gaps at poles and jumps can't be grabbed.
- While the mouse is held, a point follows the curve along its input axis: the pointer's x, or its y
  for sideways functions (`x = y^2`). A popup shows x and y. Both go away on release.
- The input is rounded to the decimals that make a difference on screen, so it stops at 2 and not at
  2.016667. The value is calculated from the function at that input.
- Where the function is undefined there is no point, and the popup says "Undefined". Where the curve
  leaves the view, the popup stays at the edge and still shows the value.
- Dragging anywhere else pans, as before.
