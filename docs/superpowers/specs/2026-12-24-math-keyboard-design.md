# Math keyboard

**Intent.** Write formulas the way they look on paper, without memorizing words like `sqrt` or
hunting for symbols a keyboard doesn't have.

## Approaches

1. **Keys type real symbols, and the app learns to read them (picked).** Pasted formulas with those
   symbols work too. `τ` can no longer be a variable.
2. **Keys type words** such as `sqrt(`. Less work, but not what was pressed.
3. **The macOS Character Viewer.** Nearly free, but cluttered, and full of symbols the app can't read.

## Behavior

- A button at the bottom right of the function list opens and closes the keys above it, inside the
  list. They hide along with it. (First built over the graph's corner; moved on request.)
- Keys: `π τ e θ ( )`, `x² x³ xⁿ √ ∛`, `× ÷ |x| ⌊x⌋ ⌈x⌉`, `sin cos tan ln log`,
  `sin⁻¹ cos⁻¹ tan⁻¹ eˣ ⌫`.
- A key inserts at the cursor, and the field keeps the focus. That includes the search panel's fields.
- With no field active, it goes at the end of the function edited last, or else the last one in the
  list. If there are no functions, one is added.
- Keys with parentheses put the cursor inside them, or wrap the selected text.
- `|x|`, `⌊x⌋`, `⌈x⌉` and `sin⁻¹` type `abs()`, `floor()`, `ceil()` and `asin()`, which the app
  already reads and typesets.
- The app reads `√` and `∛` like `sqrt` and `cbrt`, and `τ` like `tau`, typed or pasted.
- Typing with a key can be undone like any other typing.

## Constraints

No added library. Follows light and dark mode. Every key has a tooltip and an accessibility label.

## Non-goals

Symbols the app can't plot (≤, ∫, ∑), numbers and letters, reading `|x|` or `⌊x⌋` as typed.

## Left to the builder

Sizes, spacing, icon and wording of tooltips.
