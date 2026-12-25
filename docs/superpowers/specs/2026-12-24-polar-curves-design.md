# Polar curves

**Intent.** Graph curves such as `r = 2cos(θ)` around the origin, instead of as a wave.

## Approaches

- **Follow the angle, and split it until each piece is straight.** Precise at every zoom level, and
  only looks closer where the curve is in view.
- Contours of an equation in x and y, as for circles. They would find `r^2 = cos(2θ)` as well, but
  one place has endlessly many angles, so spirals wouldn't work.
- A fixed number of steps. Simple, but has corners when zoomed in.

## What counts as polar

- A function called r (or R) that uses only θ, or nothing: `r = 2cos(θ)`, `r(θ) = θ`, `r = 3`.
  `theta` can be typed for θ.
- `r = 2t` and `cos(θ)` are still functions along x. `r^2 = cos(2θ)` is an error that says how to
  write polar curves.

## Drawing

- Angles start at 0 and go on until the curve repeats, so nothing is drawn twice: half a turn for
  `2cos(θ)`, one turn for `1 + cos(θ)`, two for `cos(θ/2)`. Curves that never repeat, like spirals,
  stop after 20 turns.
- Angles are in radians. A negative r is on the opposite side.
- Poles and jumps aren't joined, and undefined parts are left out.
- Lines are kept (`ParametricCache`), as moving the pointer needs them too.

## Tracing and search

- The point follows the place on the curve closest to the pointer. The popup shows r, θ, x and y,
  with θ rounded to the decimals that make a difference on screen.
- Value takes an angle. The other searches say that they don't work for polar curves.

## Non-goals

Equations like `r^2 = cos(2θ)`, inequalities in r and θ, a choice of angles, a polar grid, degrees.
