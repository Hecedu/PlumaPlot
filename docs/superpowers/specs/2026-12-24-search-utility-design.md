# Search utility

**Intent.** Get exact answers from a plotted function (value, max, min, Y intercept,
intersection) instead of reading them off the grid.

## Approaches

Where Max, Min and Intersection look:

1. **The visible part (picked).** The area is chosen by panning and zooming, and every answer is a
   point on screen.
2. **A typed range.** More precise, but two more fields to fill in each time.
3. **Beyond the screen.** No setup, but slower, and it can miss narrow features.

## Behavior

- A magnifying glass at the bottom of the sidebar (⌘F) opens a panel over the graph's top-left
  corner. It shows all the kinds of search as buttons, and a menu for the function when there is
  more than one. While the sidebar is hidden, the button is in the graph's bottom-right corner.
- With too few functions to search, the panel says what is missing (and that hidden functions don't
  count) and offers an Add Function button, which starts editing an empty function.
- **Value** takes a number or a constant such as `pi/2`. It says "Undefined here" where there is
  no value.
- **Max / Min** give the highest peak or lowest valley in view, including ties. They say so when
  the curve goes further at the edge of the view, and when there is no peak at all. Poles and jumps
  never count as peaks, but flat steps do if the curve drops on both sides.
- **Max / Min** search the visible part by default, and the panel shows which is on. They can search a typed
  range instead, in or out of view. Its ends count, and nothing is reported if the curve gets higher
  (or lower) next to a pole or jump. A range is searched only when asked to, with a button or
  Return. The results stay while panning, and clear when the range, search or function changes.
  The typed range is shaded on the graph in the function's color, with a dashed line at each end. It
  follows what is typed, before searching too; while only one end is valid, just its line is shown.
  If the function oscillates too rapidly for the samples, the panel says that some extrema may
  be missing.
- **Y intercept** works even when the point is off screen.
- **Intersection** takes a second function and lists every crossing in view from left to right.
  Curves that only touch count. Identical curves are reported as the same curve.
- Each result gets a dot on the graph with its coordinates. Clicking a result in the list centers
  the graph on it. The clicked result, or the one under the pointer, gets a larger dot and always
  has its label. Other labels are left out where they would cover a label or a dot.
- Each result has a button that copies it as `(-1.5, 2)`, with a plain hyphen as the minus sign.
- Results are listed six to a page.
- Max, Min and Intersection say so if the curve oscillates too rapidly for the zoom level, and
  suggest zooming in.
- Starting a Y Intercept or Intersection search (opening the panel, or picking a search or function)
  centers the graph on the result; with several, on the one closest to (0, 0). "Value" does so on
  Return. Max and Min leave the view alone.
- Centering keeps the results of the view that was searched, except for Max and Min. Answers refresh
  on every edit, pan and zoom. Closing the panel clears the markers.
- Functions that run sideways (`x = y^2`) take a y in "Value", have their max and min along x,
  and can have several Y intercepts.

## Constraints

- Calculated from the functions, not from drawn pixels. Answers are decimal approximations.
- No added library. Follows light and dark mode.

## Non-goals

Exact forms (√2), zeros, derivatives, areas.

## Left to the builder

The numerical method, tolerances, wording of messages, and marker styling.
