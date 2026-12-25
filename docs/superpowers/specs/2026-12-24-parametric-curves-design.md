# Parametric curves and points

**Intent.** Graph curves such as `(cos(t), sin(t))`, and single points such as `(2, 3)`.

## How to write them

- Two coordinates in parentheses. With a variable they are a curve, and without one a point.
- A name is optional: `A = (2, 3)`, `c(t) = (cos(t), sin(t))`, `(x, y) = (cos(t), sin(t))`.
- The variable can have any name, but there can only be one.
- Several points can share a line: `(1, 2), (3, 4)`. Curves need a line each.
- A curve can have a condition for its range: `(t, t^2) for 0 <= t <= 2`.

## Approaches

- **Share the drawing, tracing and Value search with polar curves** (`ParametricCurve`). Both follow
  an input, and only calculate the point differently.
- Equations in x and y. There often is none, or it has more than the curve.

## Range

- Without a condition, t goes around once if the curve repeats after a whole number up to 40 or a
  multiple of π, starting at 0. Otherwise it goes from −100 to 100.
- A condition can shorten that range, or go beyond it, as in `0 <= t <= 500`.

## On the graph

- Ends that come from a condition have dots like those of piecewise functions, unless the curve closes
  there, as a circle for `0 <= t <= 2pi` does.
- The point follows the place on the curve closest to the pointer, with t, x and y in the popup.
  Points can be held as well, to see their coordinates.
- Value takes a t. The other searches say that they don't work, and points can't be chosen.

## Non-goals

Names next to points, tables, lines between points, several parts in one curve, arrows for the direction.
