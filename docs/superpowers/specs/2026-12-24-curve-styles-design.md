# Curve styles

**Intent.** Tell curves apart by more than the color they happened to get, or make one stand out.

- Right-clicking (or Control-clicking) the number of a function opens a popover. The curve changes
  along with its controls. A click still hides or shows the function.
- Color: the eight of the palette, or any other from the color panel of macOS.
- Thickness: a slider from 1 to 10 points, in steps of a half. The dots of points and of the ends
  of a curve grow with it.
- Style: solid, dashed or dotted. The boundary of a strict inequality such as `y < x` is never
  solid, as a solid one would be part of the area. Points have no line style.
- Sliders and notes have no popover, as they aren't on the graph.
- The color panel keeps changing the function it was opened for after the popover closes, which it
  does on a click in the panel.
- Dashes run on along a whole curve, also for equations in x and y, whose segments get joined first.
  Only the part of a curve in view is dashed. Steep ones would need millions of dashes otherwise.

## Approaches

- **A popover at the number**, which already stands for the curve and has its color.
- A menu, as in the first version. It can't hold a slider, and closes after each choice.
- SwiftUI's `ColorPicker` in the popover. It stops working once the popover closes.

## Non-goals

See-through colors. Different colors for light and dark mode, other than those of the palette.
