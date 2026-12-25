# Piecewise functions

**Intent.** Limit a function to a range, as in `x^2 for 0 < x < 3`, and give it several parts.

## How to write them

- A part is a value and a condition: `x^2 for x < 3`, `x^2 if x < 3` or `x^2 {x < 3}`.
- Commas or semicolons separate parts: `-x for x < 0, x^2 for x >= 0`. The last one can go without a
  condition, or say `otherwise`.
- The way Desmos writes them works too, with the condition first: `{x < 0: -x, x >= 0: x^2}`.
- Conditions compare with `<`, `>`, `≤`, `≥` and `=`, and can go on, as in `0 < x < 3`. Both sides can
  be any math with the function's variable.
- The first part whose condition is true counts. Where none is, the function is undefined.

## Approaches

- **Parts are a kind of expression, undefined outside of their conditions.** Drawing, tracing and
  searching already handle functions with undefined places and jumps, so they work without changes.
- A list of functions with a range each. Every feature would have to put them together again.

## On the graph

- Where a part ends, a dot shows whether that point counts: filled if it does, and hollow if not.
  Without them, `x < 3` and `x ≤ 3` would look the same. There is none where parts meet.
- Only conditions that compare the variable itself with a number get dots, so not `x^2 < 4`.
- Polar curves can have parts as well. Conditions with negative angles make them start there.

## Non-goals

Conditions on equations and inequalities, `and` and `or`, parts inside of other math such as
`2 * {x < 0: 1, 3}`.
