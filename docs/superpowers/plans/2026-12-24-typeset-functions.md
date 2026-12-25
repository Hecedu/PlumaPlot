# Typeset Functions Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Show functions in the sidebar as typeset math, with a live preview while editing.

**Architecture:** The parser returns a syntax tree that keeps notation (typed digits, parentheses,
explicit dots) and is compiled to the closure used for curves. A pure typesetter turns the tree
into one `CGPath` plus metrics, following TeX's placement rules. A SwiftUI view fills that path.

**Tech Stack:** Swift, SwiftUI, Core Text, Swift Testing. Fonts: STIX Two Math and STIX Two Text
Italic, both shipped with macOS.

**Spec:** `docs/superpowers/specs/2026-12-24-typeset-functions-design.md`

## Global Constraints

- Nothing is simplified or reordered. Numbers appear as typed.
- Curves and error messages do not change. No added library.

## Review Focus

- `.50x`, `2.50`: digits appear as typed (Task 1).
- `1/2x` means (1/2)·x: the x sits beside the fraction, not under it (Task 1).
- 500 characters of nesting: no crash, finite size (Task 2).
- Italic `f` overhangs its advance: must not collide with the parenthesis in `f(t)` (Task 2).
- Tabbing or pressing Return into a finished row: its field takes focus and appears (Task 3).

### Task 1: Syntax tree

**Files:** Create `PlumaPlot/MathSyntax.swift`; modify `PlumaPlot/MathExpression.swift`;
test `PlumaPlotTests/MathSyntaxTests.swift`

**Produces:** `indirect enum MathSyntax: Equatable, Sendable` with `number(Double, text: String)`,
`constant(String)`, `variable(String)`, `parentheses`, `positive`, `negative`, `sum`, `difference`,
`product(_, _, isExplicit: Bool)`, `quotient`, `power`, `call(String, power: MathSyntax?, argument:
MathSyntax)`; `struct MathFormula: Equatable, Sendable { name: String?, parameter: String?, body:
MathSyntax }`; `MathExpression.formula: MathFormula`.

- [ ] Test the tree for `.50x`, `1/2x`, `2*x`, `(x+1)/2`, `sin^2(x)`, `sin 2x`, `f(t) = t`; see it fail
- [ ] Parser returns `MathSyntax`; compile it to the closure; all existing tests still pass

### Task 2: Typesetter

**Files:** Create `PlumaPlot/MathTypesetter.swift`; test `PlumaPlotTests/MathTypesetterTests.swift`

**Produces:** `struct MathBox: Equatable { width, ascent, descent: CGFloat; path: CGPath }` (baseline
at y = 0, y up) and `MathTypesetter.box(for: MathFormula, fontSize: CGFloat) -> MathBox`.

- [ ] Test: grouping parentheses vanish in fractions, exponents and roots but stay elsewhere;
      fractions extend above and below the line; powers rise and are smaller; delimiters cover tall
      contents; `f` clears its parenthesis; deep nesting stays finite; see it fail
- [ ] Implement

### Task 3: Rows

**Files:** Create `PlumaPlot/FormulaView.swift`; modify `PlumaPlot/FunctionSidebar.swift`

- [ ] `FormulaView(formula:)` shrinks to 80% to fit, then scrolls sideways
- [ ] Finished rows show the math; the field stays in place, transparent, so keyboard focus works
- [ ] Run all tests, then check the app in light and dark, editing and finished
