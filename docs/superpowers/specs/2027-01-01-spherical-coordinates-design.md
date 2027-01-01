# Spherical coordinates

**Intent.** Graph a distance from the origin in each direction, such as the heart
`ρ = 2 - 2sin(φ) + sin(φ) sqrt(abs(cos(φ)))/(sin(φ) + 1.4)`, without rewriting it in three coordinates. Requested on
2027-01-01, to be designed and built in one go. So far `ρ = …` was a mistake, and `ρ(θ, φ) = …` was drawn as a height
above x and y, which is wrong without saying so.

This adds what the [3D graph](2026-12-29-space-graph-design.md) design left out.

## The angles

| | | |
| --- | --- | --- |
| ρ | Distance from the origin | Negative ones are on the opposite side |
| θ | Around the z axis, from the x axis | 0 to 2π, as in cylindrical coordinates |
| φ | **Up from the plane of x and y** | −π/2 (straight down) to π/2 (straight up) |

So `x = ρ cos(φ) cos(θ)`, `y = ρ cos(φ) sin(θ)` and `z = ρ sin(φ)`.

There are two customs for φ. Many textbooks measure it down from the z axis, from 0 to π. The heart that was asked for
measures it up from the plane, "from bottom tip to top cleft", so this does too. A formula for the other custom
needs `sin(φ)` and `cos(φ)` to change places. The choice is in `SphericalFunction.point` and `SpacePoint.elevation`.

## Approaches

1. **A kind of row of its own, next to the cylindrical one (picked).** Precise meshes, tracing in ρ, θ and φ, and
   intersections, the same as for `r = …`.
2. Turn it into a parametric surface. Less to write, but it couldn't be searched for intersections with others.
3. Turn it into an equation in x, y and z. Nothing new to draw, but sharp tips get blunt, and surfaces that go around
   more than once, such as `ρ = θ`, lose all but the first turn.

## What can be graphed

- `ρ = 3`, `ρ = 2 + cos(3φ)`, `ρ(θ, φ) = …`, `ρ(φ) = …`, with pieces and conditions as elsewhere.
- θ goes around once if the surface repeats, and up to 20 times if it doesn't. Conditions change the range of both.
- ρ and φ in equations and inequalities: `φ = pi/4` is a cone, `ρ < 3` is a ball, and `ρ = 2 + z` works too.
- θ and φ as the two variables of a parametric surface.
- A height can't depend on ρ or φ, which depend on the height themselves. `z = ρ/2` is an equation, and
  `f(θ, φ) = …` says to write one.

## Typing

- `rho` and `phi` become ρ and φ on the 3D graph, like `theta`, as text and in natural input. ϕ and ϱ are the same letters.
- As text, a longer name that only contains them stays as it is, such as `rhombus = x + y`.
- `\rho`, `\phi`, `\varrho` and `\varphi` are read from LaTeX. The heart can be pasted the way websites copy it.
- On the 2D graph, the words mean nothing, as before.

## Searching and tracing

The same as for cylindrical surfaces: Value takes θ and φ, and Intersection works with everything but another
parametric surface. Tracing rounds both angles and shows ρ, θ and φ. Surface Grid has lines at round angles.

## Guidelines

From Apple's Human Interface Guidelines, as of 2027-01-01:

- [Entering data](https://developer.apple.com/design/human-interface-guidelines/entering-data): mistakes are explained
  right away, where the wrong surface was drawn silently before.
- [Charts](https://developer.apple.com/design/human-interface-guidelines/charts): values under the pointer have
  the names that were typed.
- [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility): both letters can be
  typed with any keyboard.

## Non-goals

A setting for the other custom of φ, keys for ρ and φ on the math keyboard, and points written in spherical coordinates.
