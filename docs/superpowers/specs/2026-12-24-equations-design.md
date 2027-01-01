# Equations and inequalities

**Intent.** Graph equations such as `x^2 = 9` and `x^2 + y^2 = 9`, and inequalities such as
`y > x^2`, not only functions.

## Approaches

- **One variable: a line at each solution.** Solutions are found with the search's zero finder, so
  they are precise at every zoom level, and each line works like any other curve.
- **x and y: contours.** The two sides are compared on a grid of 4 points. Where the larger one
  changes, a curve passes between, which is then located exactly. Solving for y instead would only
  work for some equations, and scanning every column of the screen would be far slower.

## What counts as an equation

- A name on the left still defines a function: `y = x^2`, `f(t) = t^2`, `speed = 3t`, `cost = 5t`.
  Anything else is an equation, including `sin(x) = 0`, `sin x = 0`, `9 = x^2`, `x = cos(x)` and
  `y = x + y`.
- With two variables they have to be x and y, or it is an error: "Use only x and y, not x and t".
  `xy` is x times y.

## One variable

- An equation in x is a vertical line at each solution, and one in y a horizontal line. Other
  variables run across like x. `x^2 = 9` is the lines x = −3 and x = 3.
- Where every number is a solution, as in `floor(x) = 2`, the area is shaded.

## x and y

- Poles and jumps aren't drawn as curves. Areas where every point is a solution are shaded.
- A single point, as in `x^2 + y^2 = 0`, is a dot. So is a circle too small to see.
- Curves where the sides only touch, without one getting larger than the other, are not found, except
  for powers, roots and absolute values that equal zero, such as `(x - y)^2 = 0`.
- Curves too dense to make out are drawn roughly, to keep panning smooth.
- Contours are kept (`ContourCache`), as drawing, tracing and notes all need them.
- They are found on all cores (`ContourFinder`), and in the background (`ContourUpdater`), so panning
  doesn't wait for them. Until there is a new one, the last contour moves along with the graph. What
  comes into view at the edge can be a frame late.
- Only the first contour of a function is waited for, which would flash otherwise. So is one that
  tracing or a search needs before it is known.

## Inequalities

- `<`, `>`, `≤` and `≥` (or `<=` and `>=`) shade the area where they are true. They can have x, y or
  both. Another single variable runs across like x.
- The edge is dashed for `<` and `>`, as it isn't part of the area, and solid for `≤` and `≥`.
- They use the same contours as equations in x and y. Cells away from the edge are shaded whole, and
  cells on it up to the curve. Places where a side is undefined, as in `y > sqrt(x)` left of 0,
  aren't shaded.
- The pieces of the edge are joined to long lines, or the dashes would start over at each one.
- The pieces of the area are joined to larger shapes (`AreaJoiner`), in the background too. A dense
  area has tens of thousands of them, which take several times as long to draw one by one.
- Only one sign for now: `0 < x < 3` is an error. Inequalities aren't traced or searched.

## On the graph

- Only solutions in view are looked for, as there can be endlessly many. Without any, the row says
  "No solution in view".
- Lines are traced like curves. On an equation in x and y, the point follows the place closest to the
  pointer, so it can go all the way around a circle. The coordinate that changes the most is rounded,
  and the other calculated.
- Search: Value gives all points with an x, or the point on each line. Y Intercept and Intersection
  work as for functions. Max and Min say that they need a function.

## Non-goals

Double inequalities such as `0 < x < 3`, combining several, a list of the solutions in the sidebar, Max and Min of equations.
