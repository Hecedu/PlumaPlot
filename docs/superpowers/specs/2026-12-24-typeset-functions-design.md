# Typeset functions in the sidebar

**Intent.** Functions should look as if they were written in LaTeX, so they can be read and
checked at a glance.

## Approaches

1. **Text plus preview (picked).** Plain text while editing with a live typeset preview below;
   finished rows show only the math.
2. **Typeset as you type.** Nicest to use, but cursor, selection and undo must all work inside
   fractions and powers. Much bigger.
3. **Always show both.** Simplest, but rows are taller and say everything twice.

## Behavior

- Clicking the math of a finished row edits it. Leaving the row returns to math.
- An unreadable or empty row keeps its text field, with the error message as today.
- Variables are italic; numbers and names are upright. `pi` becomes π, `tau` becomes τ.
- `/` is a stacked fraction. Parentheses that only grouped a numerator, denominator, exponent or
  the contents of a root are dropped; all others stay and grow with their contents.
- Powers are raised, including `sin^2(x)`. `sqrt` and `cbrt` get stretching root signs.
- `abs` is bars, `floor` and `ceil` get their brackets, `log2` and `log10` get lowered bases.
- `*` is a centered dot. Implicit products stay implicit.
- The left side (`f(t) =`) is typeset as typed, with these assumptions:
  - Without one, `x^2` is `f(x) = x^2`. Another variable takes the place of x. Only `f(y)` is
    graphed sideways.
  - `y = x^2` stays as typed. With a variable on the left, only `x = ` is graphed sideways.
  - `e` is always Euler's number.
- Long functions shrink slightly to fit, then scroll sideways.
- VoiceOver reads the typed text.

## Constraints

- Nothing is simplified or reordered. Numbers appear as typed.
- Curves and error messages do not change.
- No added library. Follows light and dark mode.

## Non-goals

LaTeX input (`\frac{1}{x}`), editing inside the math, typeset labels on the graph.

## Left to the builder

Spacing, fonts, metrics, and how the structure is represented.
