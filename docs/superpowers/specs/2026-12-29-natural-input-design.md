# Natural input

**Intent.** Type functions the way they look on paper, as in most online calculators: `/` makes a fraction,
`^` an exponent, and the arrow keys move between their parts. An option next to typing plain text, which
stays as it is. Requested on 2026-12-29, to be built without further questions.

This adds what the [typeset functions](2026-12-24-typeset-functions-design.md) design left out: editing
inside of the math, and reading LaTeX.

## Approaches

1. **An editor of our own, over the plain text (picked).** A small tree of fractions, exponents, roots and
   brackets, drawn by the typesetter the app already has. Each change is written back as plain text, so
   graphs, sliders, search, errors and undo work as before, and both ways to type can be switched any time.
2. A web view with a library such as MathQuill or MathLive. Less to write, but the app has no added
   libraries, and focus, undo, fonts and VoiceOver would not match the rest.
3. Make the tree what a row stores. No conversion, but everything that reads a row would have to change.

## Behavior

```
 ①  x² + 1            ①  sin⁻¹(x) + √▯
    ──────
      2|
 [⌕] [▥]                        [√x] [⌨]      √x turns natural input on and off
```

- **The option** is a button next to the math keyboard's, filled while on, and Natural Input in the View
  menu. It is for all windows, functions and fractals, and remembered. Off at first, as what is there today shouldn't change by itself.
- Switching keeps the text of all rows, and the cursor in the row being edited.
- The row is edited in place, without a preview below. It looks the same after leaving it, except that a
  function in several pieces is shown with its brace.

**Formulas of fractals**

- The custom formula and saved ones use the same field for "Next z" and "z starts at". The name stays text.
- The button is at the same place, while there are such fields. The typeset preview is only there for text.
- They have their own names: z, c and i, `re` and `im`, and `conj`, which makes a line above. `floor` and `ceil`
  mean nothing there and stay words. `MathVocabulary` is what tells both kinds of math apart.
- The fields look like the text fields next to them, with a border and a focus ring, but grow with their math.
- What is wrong is said below as before, and "Fill in the empty box" while a part is empty.

**Typing**

| Typed | Makes |
|---|---|
| `/` `÷` | A fraction. What is multiplied right before it becomes the top, or the selection. |
| `^` `²` `³` | An exponent. |
| `(` | Both parentheses. `)` goes out of them. |
| <code>&#124;</code> | An absolute value. The second one goes out of it. |
| `sqrt` `cbrt` `abs` `floor` `ceil` | Their symbols, once the word is complete. |
| `pi` `tau` `theta` | π, τ, θ. |
| `*` `-` `<=` `>=` | ⋅ − ≤ ≥ |
| `=` `<` `>` at the end of a part | Goes out of all parts first, as they never have one. |
| Space at the end of an exponent, a root or the bottom of a fraction | Goes out of it. Elsewhere, a space. |
| Comma at the end of an exponent, a fraction or a root | Goes out of it first, as in `max(x^2, 1)`. |

- ⌘Z right after a word became a symbol brings back the word.
- `^` works at once on keyboards where it waits for another letter.
- With something selected, brackets, roots, `/` and `^` go around it.
- The math keyboard does the same as these keys, and `sin⁻¹` looks like its key.
- **LaTeX** can be pasted, such as `\frac{x}{2}`. Commands with a symbol or function in the app are read.
  A fraction ends what a function is of: `\sin\phi\frac{a}{b}` is sin(φ) times a/b, and gets parentheses to say so.
  Not after a plain number: `\sin 2\pi\frac{x}{3}` is the sine of all of it. Typed text has its own rule.

**Moving**

- ← and → go through every place, into and out of parts. ↑ and ↓ go between top and bottom, and into and
  out of exponents, and otherwise to the start and end.
- Tab goes to the next part, or out of the last one, and then to the next row's field as usual. ⇧Tab goes back.
- ⇧ selects. A selection that leaves a part has all of it. ⌘ and ⌥ with arrows work as in text.
- Clicking, dragging and double-clicking work as in text. Dragging over the math never moves the row.
- Home and End go to the start and the end.
- While a part is empty, the row says "Fill in the empty box".
- ⌫ after a fraction or root goes into it, and removes it if it is empty. At the start of a part, it takes the
  fraction or exponent apart and keeps what is in it. Nothing larger than a symbol disappears at once.
- Empty parts are small boxes.

**Plain text**

- Written with as few parentheses as possible: `(x+1)/2`, `x^2`, `sqrt(x)`.
- What a function is worth never changes by switching. Text that can't be read is kept, symbol by symbol.
- Opening a row or moving in it doesn't change its text.

## Constraints

No added library. Follows light and dark mode, Increase Contrast and the text size. Undo works like in a text
field: typing is undone in steps, and is one step after leaving the row.

## Guidelines

From Apple's Human Interface Guidelines, as of 2026-12-29:

- [Settings](https://developer.apple.com/design/human-interface-guidelines/settings): an option for a task
  belongs where the task is, not in a settings window.
- [Toggles](https://developer.apple.com/design/human-interface-guidelines/toggles): a button that looks clearly
  different while on, by its background.
- [Menus](https://developer.apple.com/design/human-interface-guidelines/menus) and
  [the menu bar](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar): the same command
  there, with a checkmark.
- [Text fields](https://developer.apple.com/design/human-interface-guidelines/text-fields): a hint while empty,
  and Tab in a logical order.
- [Focus and selection](https://developer.apple.com/design/human-interface-guidelines/focus-and-selection): a
  ring around the fields of formulas, and a highlight for the rows of the function list.
- [Entering data](https://developer.apple.com/design/human-interface-guidelines/entering-data): pasting, and
  mistakes explained right away.
- [Keyboards](https://developer.apple.com/design/human-interface-guidelines/keyboards): standard shortcuts keep
  their meaning.
- [Undo and redo](https://developer.apple.com/design/human-interface-guidelines/undo-and-redo): several steps,
  with names.
- [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility): VoiceOver reads
  the text of the function, and says which part the cursor gets to. The cursor and selection use the
  system's colors.

**Where it departs:** Tab first goes through the parts of a function, where it would leave a text field at
once. Online calculators do this, and it is the only key that skips to the next part. The focus ring of formulas
is drawn by the app in the system's color, as the system only draws one around its own fields. Fields of a
form have the same width, but not the same height, as fractions need more.

## Non-goals

The fields of tables and search. A math keyboard for fractals. Matrices, integrals and roots other than ² and ³. Copying
as LaTeX. Typing LaTeX commands letter by letter.
