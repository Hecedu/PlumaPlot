# Fractal Formulas Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a menu of famous formulas and one typed formula to the fractal mode.

**Architecture:** The function list's parser also reads complex formulas into `MathSyntax`.
`FractalProgram` turns that into a flat list of steps, which the processor goes through and
`FractalShader` gets as generated source. `FractalSet` becomes a rule and an optional c, and
`FractalExplorer` keeps a state for each formula.

**Tech Stack:** Swift, SwiftUI, Metal, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-25-fractal-formulas-design.md`

## Global Constraints

- z² + c looks the same as today, pixel by pixel. It keeps its own code in `FractalSet` and `FractalShader`.
- Typed text never becomes part of the shader, only the steps it was turned into.
- No added library. Drawing never blocks the main thread.
- The function list reads and shows everything as before.
- New files go in `PlumaPlot/Fractal/`. The Xcode project picks them up by itself.
- UI work starts with the current pages of Apple's Human Interface Guidelines, as `CLAUDE.md` says.
- Nothing is committed unless the user asks.

Tests of one suite, here called `SUITE` (add more `-only-testing` for several):

```bash
xcodebuild test -project PlumaPlot.xcodeproj -scheme PlumaPlot -destination 'platform=macOS' -quiet -only-testing:PlumaPlotTests/SUITE
```

## Review Focus

- Typing quickly: each letter may compile a shader. The last formula wins, and the memory for old
  ones is bounded (Task 3).
- Formulas without a value at the start, such as `1/z + c` from 0: a plain picture, no hang (Task 2).
- Text that is unreadable for a moment, such as `z^`: the last picture stays, also after switching to
  another formula and back (Task 4).
- Very long or nested text, and powers like `z^1000000`: a message or a picture, no crash (Tasks 1, 2).
- Dragging c, or a double-click zoom, right after changing the formula: only that formula's c and
  position change (Task 4).

### Task 1: Reading complex formulas

**Files:** Modify `PlumaPlot/Math/MathExpression.swift`, `PlumaPlot/Math/MathTypesetter.swift`; create
`PlumaPlotTests/ComplexFormulaTests.swift`

**Produces:** `extension MathSyntax { init(parsingComplex text: String) throws(MathExpression.ParseError) }`.
Only `.variable("z")` and `.variable("c")` occur; `i` is `.constant("i")`.

- [x] Write the failing tests:
  - `z^2 + c`, `cz(1-z)`, `(abs(re(z)) - i abs(im(z)))^2 + c`, `conj(z)²+c`, `e^(iz)`, `Z^2+C` and
    `2pi i z` are read. `cz` is a product of the two variables, `iz` of `i` and z. `Z` and `C` count as z and c
  - `z^2 + c` gives `.sum(.power(.variable("z"), .number(2, text: "2")), .variable("c"))`
  - Messages, exactly:

    | Text | Message |
    |---|---|
    | `z^2 + x` | Use z and c, not “x” |
    | `floor(z) + c` | Unknown name “floor” |
    | `z = z^2 + c` | Write only what z becomes, like z^2 + c |
    | `z^2 for z < 3`, `z < c` | Formulas for fractals can’t have conditions |
    | `z^` | This function is incomplete |
    | 501 letters | This function is too long |

  - In the function list, `conj(x)` and `re(x)` are still errors, and `i` is still an unknown letter
- [x] Run `ComplexFormulaTests`. Expected: it doesn't build, as the initializer is missing
- [x] Implement in `MathExpression.swift`, where the tokenizer and parser are private. Give `splitNames` and
      `tokenize` the names to look for as a parameter, whose default is today's `knownNames`. The complex
      names are those of the spec, with `arcsin`, `arccos` and `arctan` as in the function list
- [x] Typeset `conj` as a bar above its argument, without parentheses, and `re` and `im` as "Re" and "Im".
      Test that `conj(z)` is higher than z and no wider than z with 0.2 em added
- [x] Run `ComplexFormulaTests`, `MathExpressionTests`, `MathSyntaxTests`, `MathTypesetterTests`,
      `MathKeyTests`, `EquationTests` and `SliderTests`. Expected: all pass

### Task 2: Steps and the processor

**Files:** Create `PlumaPlot/Fractal/FractalProgram.swift`, `PlumaPlotTests/FractalProgramTests.swift`;
modify `FractalSet.swift`, and `FractalExplorer.swift`, `FractalView.swift` and `FractalShader.swift` where
they match on the old enum

**Consumes:** `MathSyntax(parsingComplex:)`.

**Produces:**

```swift
nonisolated struct FractalProgram: Hashable, Sendable {
    /// Refers to values by index: 0 is z, 1 is c, and 2 is the result of the first step.
    enum Step: Hashable, Sendable { /* constant, add, subtract, multiply, square, divide, negate, conjugate,
        real, imaginary, absolute, absoluteReal, squareRoot, exponential, logarithm, power,
        sine, cosine, tangent */ }
    let steps: [Step]
    /// Whether the graphics chip can do all of it with double precision.
    let isPrecise: Bool
    init(_ syntax: MathSyntax)
    func value(z: Complex, c: Complex) -> Complex
}
nonisolated struct FractalRule: Hashable, Sendable {
    /// Missing for z² + c, which has code of its own.
    let program: FractalProgram?
    let start: Complex
    /// The part of the plane that the set of all c is in, with some space around it.
    let bounds: CGRect
    static let classic: FractalRule
}
nonisolated struct FractalSet: Equatable {
    var rule = FractalRule.classic
    /// Missing for the set of all c.
    var c: Complex?
    static let mandelbrot: FractalSet
    static func julia(_ rule: FractalRule = .classic, c: Complex) -> FractalSet
}
```

`Complex` becomes `Hashable`. `home(in:)` and `escapeTime(x:y:steps:)` keep their signatures. `.mandelbrot`
and `.julia(c:)` keep working in the existing tests, which must not change.

- [x] Write the failing tests:
  - `value`, to within 1e-12: `e^(i pi)` is −1, `i^i` is e^(−π/2), `cbrt(-8)` is 1 + √3 i, `conj(3+4i)` is
    3 − 4i, `abs(3+4i)` is 5, `sin(i)` is i sinh 1, `tan(100i)` is i, `asin(2)` has the sine 2, `0^3` and
    `0^0.5` are 0, `0^0` is 1, and `z^-2` at 2 is 0.25
  - Without z and c everything is one constant step: `2pi/3 - i` has 1 step. `z^1000000` has fewer than 50
  - `isPrecise` is true for the five famous formulas, `z^-3 + c`, `sqrt(2)z` and `c z (1 - z)`, and false for
    `sin(z)`, `e^z` and `z^c`
  - `z^2 + c` as a program has the same escape time as `.mandelbrot` within 0.001 at 200 points of
    |c| < 1.5, and is inside for the same points of −2, −1, 0, i, 0.26 and 0.5
  - The set of `c z (1 - z)` with start 1/2 has 1, 3 and −1 inside, and 4.1 and −2.1 outside. With start 0
    everything is inside
  - Escape time has no jumps, as in `escapeTimeIsSmooth`, for `z^3 + c` along the real axis from 2 to 1, and
    for `z^8 + c` from 2 to 1.3
  - `1/z + c`, `ln(z) + c` and `z^1000000 + c` give a finite time or `nil` at 100 points and c = ±1e300
- [x] Run `FractalProgramTests`. Expected: it doesn't build, as the types are missing
- [x] Implement `FractalProgram`. Steps whose operands are all constant are calculated right away. Whole powers
      up to 2²⁰ use repeated squaring, and `divide` if negative; others use `power`, which is
      exp(b ln a). Functions without a step are put together from others: `sinh z` = −i sin(iz),
      `cosh z` = cos(iz), `tanh z` = −i tan(iz), `asin z` = −i ln(iz + √(1 − z²)), `acos z` = π/2 − asin z,
      `atan z` = i/2 (ln(1 − iz) − ln(1 + iz)). `absoluteReal` is for operands known to be real, such as those
      of `re` and `im`. `tangent` is (sin 2x + i sinh 2y) / (cos 2x + cosh 2y) with y limited to ±20, which
      wouldn't overflow in single precision either. `isPrecise` is false with a step of `exponential`,
      `logarithm`, `power`, `sine`, `cosine` or `tangent`
- [x] Implement `escapeTime` for rules with a program. For the set of all c, z is the program's value at
      `start` before the first step is counted, as today's code starts with z = c. The rest is as for z² + c,
      except for when and how it escapes:

```swift
/// How far a value is on a scale of log log, on which powers take steps of the same length. Limited to
/// what single precision can tell, so that the graphics chip gets the same.
func level(_ distanceSquared: Double) -> Double {
    distanceSquared.isNaN ? log2(120) : log2(min(120, max(1, log2(distanceSquared))))
}
// 65536 has the level 4. `last` is the distance before the step that led here, or 0.
if !(distanceSquared <= 65536) {
    let now = level(distanceSquared)
    return max(0, Double(step) + 1 - (now - 4) / (now - min(4, level(last))))
}
```

- [x] Run `FractalProgramTests`, `FractalRendererTests`, `FractalExplorerTests`, `FractalLayersTests` and
      `FractalPainterTests`. Expected: all pass, without changes to the last four

### Task 3: The graphics chip

**Files:** Create `PlumaPlot/Fractal/FractalShaderSource.swift`; modify `FractalShader.swift`; test
`PlumaPlotTests/FractalShaderTests.swift`

**Consumes:** `FractalProgram.steps`, `isPrecise`, `FractalRule`, `FractalSet.c`.

**Produces:** `FractalShaderSource.source(for: FractalProgram) -> String`; `FractalShader.image(for:blockSize:)`
and `canDraw(_:blockSize:)` for any set, with the same signatures.

- [x] Write the failing tests, with the suite's `expectSamePicture`:
  - The whole set and the Julia set for c = −0.5 + 0.5i of each famous formula, with block sizes 1 and 4
  - `c z (1 - z)` with start 1/2, `z^2 + 0.01/z^2 + c` with start 0.6, and `z^-2 + c`
  - `c sin(z)` with start π/2 and `c e^z` with neighboring points 0.0004 apart; `canDraw` is false for them
    at 0.0003
  - The cubic set with neighboring points 1e-9 apart, at a point of its edge that the test finds by
    halving the way from 0 to 1 + i. For the ship, only
    (−1.755, 0.03) at a width of 0.1, as other parts are chaotic
  - 100 different formulas one after the other, `z^2 + 0.001 k z + c`: the shader keeps at most 16
  - `canDraw` is false if a constant of the program is beyond 1e6
- [x] Run `FractalShaderTests`. Expected: the new ones fail
- [x] Implement the source. A complex value is `struct { float2 re, im; }`, on top of today's `sum` and
      `product`. Constants are written as `as_type<float>(…u)` of both halves. `quotient(a, b)` takes
      q = a.x / b.x, then adds (a − q b).x / b.x. `squareRoot` refines the single one the same way. Steps
      that aren't precise use the first halves. The kernel is a second one, and z² + c keeps today's.
      `level` is the name of something in Metal, so call it differently
- [x] Implement a cache in `FractalShader`: a task for each program that ends with its pipeline or `nil`,
      so that it is only compiled once at a time. With more than 16, the one used longest ago goes. If compiling
      fails, `image` returns `nil`, and `FractalRenderer` uses the processor as today
- [x] In `canDraw`, the smallest distance is 4e-4 if the program isn't precise. Divide `stepsAtOnce` by
      half the number of the program's steps, with imprecise ones counted 4 times, and at least by 1
- [x] Run `FractalShaderTests` and `FractalRendererTests`. Expected: all pass

### Task 4: Formulas and their state

**Files:** Create `PlumaPlot/Fractal/FractalFormula.swift`, `PlumaPlotTests/FractalFormulaTests.swift`;
modify `FractalExplorer.swift`

**Consumes:** `FractalRule`, `FractalSet`, `MathSyntax(parsingComplex:)`.

**Produces:**

```swift
nonisolated struct FractalFormula: Equatable, Identifiable {
    enum ID: CaseIterable { case mandelbrot, cubic, quartic, burningShip, tricorn, custom }
    let id: ID
    let name: String        // "Mandelbrot", "Cubic", "Quartic", "Burning Ship", "Tricorn", "Custom"
    let setName: String     // "Mandelbrot Set", otherwise the same as the name
    let text: String        // as it would be typed
    let syntax: MathSyntax
    let rule: FractalRule
    let places: [FractalPlace], juliaPlaces: [FractalPlace]   // both empty for Custom
    static let famous: [FractalFormula]
}
// In FractalExplorer:
private(set) var formula: FractalFormula
private(set) var customText: String, customStart: String
private(set) var customMessage: String?, customStartMessage: String?
mutating func choose(_ id: FractalFormula.ID, in size: CGSize)
mutating func editCustom(text: String)
mutating func editCustom(start: String)
```

| Formula | Text | Bounds: x, y, width, height |
|---|---|---|
| Cubic | `z^3 + c` | −1.45, −1.45, 2.9, 2.9 |
| Quartic | `z^4 + c` | −1.45, −1.45, 2.9, 2.9 |
| Burning Ship | `(abs(re(z)) - i abs(im(z)))^2 + c` | −2.2, −0.7, 3.5, 2.6 |
| Tricorn | `conj(z)^2 + c` | −2.25, −1.95, 3.5, 3.9 |
| Custom | | −3, −2.25, 6, 4.5 |

- [x] Write the failing tests:
  - Each famous set has 0 inside. Outside of its bounds, 100 points at the edge escape. Cubic is
    symmetric in both axes, quartic and tricorn when turned by a third, and the ship has
    −1.7633 + 0.0113i inside but not −1.7633 − 0.0113i, so it is upright
  - Each famous formula but Mandelbrot has 3 to 6 places, the first "Whole Set", and 3 to 6 Julia places,
    with names used once per list. Its first c is inside its set, and is that of its first Julia place
  - `choose` and back: c, both positions, and the place that is shown are as before; palette, detail and
    `isJuliaLarge` are shared; `jumpCount` goes up by one; a glide ends; choosing the same one does nothing
  - Custom starts with the text, start, c and position of the Burning Ship if that was shown. After
    leaving it, it keeps its own, whatever was shown in between
  - `editCustom(text: "z^")` keeps `formula` and sets `customMessage` to "This function is incomplete".
    The text is still there after `choose(.cubic)` and back. A readable text clears the message
  - `editCustom(text: "c^2")` has the message "Use z, so that each step goes on from the last"
  - `editCustom(start: "1/2")` and `"i/2"` set the start. `"z"`, `"1/0"` and `""` have the message "Enter a
    number, like 1/2 or i", and keep the last one
  - Editing keeps c and the position. Adding a space to the text changes nothing that is drawn
  - `placePoint`, `movePoint` and `undoPlacing` after `choose` only change the c of the new formula
- [x] Run `FractalFormulaTests`. Expected: it doesn't build
- [x] Implement. What each formula keeps (c, both viewports, the visited part) goes into a private struct, in a
      dictionary by ID. `c` stays a settable property of the explorer. `choose` also forgets
      `pointBeforePlacing`
- [x] Pick places by drawing them with `FractalRenderer` and looking at the pictures. "Armada" of the ship
      is at −1.755 + 0.03i with a width of 0.1
- [x] Run `FractalFormulaTests` and `FractalExplorerTests`. Expected: all pass, the latter without changes

### Task 5: Sidebar and names

**Files:** Create `PlumaPlot/Fractal/FractalFormulaSection.swift`; modify `FractalSidebar.swift`,
`FractalView.swift`, `FractalThumbnail.swift`, `FractalPointFields.swift`, `Sidebar/FormulaView.swift`; test
`PlumaPlotTests/FractalViewTests.swift`

**Consumes:** everything Task 4 produces.

**Produces:** `FormulaView(syntax: MathSyntax, text: String?)` next to the present initializer;
`FractalFormulaSection(explorer: Binding<FractalExplorer>, size: CGSize)`.

- [x] Read Apple's pages on pop-up buttons, text fields, sidebars and accessibility again
- [x] Write the failing tests, in the way of `FractalViewTests`: the sidebar has 2 editable fields for
      Mandelbrot and 4 for Custom; typing `z^3 + c` into the first field changes `explorer.formula.rule`
      without Return; typing `z^` leaves it as it is
- [x] Run `FractalViewTests`. Expected: the new ones fail
- [x] Implement the section "Formula" as the first one: a `Picker` in the menu style with the famous
      formulas, a divider and Custom, and the typeset formula below. For Custom also the fields "Formula"
      (hint `z^2 + c`) and "z starts at" (hint `0`), both with a visible label, a tooltip with all of the
      text, and the red outline and message of `FractalPointFields`. Announce a message when the field is
      confirmed or left, not while typing. Messages have room kept for them, so that nothing moves
- [x] Use `setName` in place of "Mandelbrot Set" in the segmented control, the small picture's buttons and
      help, the hints of `FractalPointFields`, and the picture's accessibility label. Lowercase "set" follows
      other names where a sentence needs it, as in "small Tricorn set". Custom is "custom set" in sentences.
      The note next to "Julia Set Point" becomes "c in the formula". Hide the gallery if it is empty
- [x] Mark the point on a picture if `set.c` is missing, rather than if it is `.mandelbrot`
- [x] Run `FractalViewTests`, `SidebarTests` and `WindowTests`. Expected: all pass

### Task 6: Check

- [x] Run all tests, with separate suites at the same time where they don't need the window
- [x] Compare z² + c with the version before this change, at the whole set, Seahorse Valley, Deep Spiral and
      two Julia sets, on the chip and on the processor. Expected: not one pixel differs
- [x] In the running app: each menu entry with its fade, typing a formula letter by letter, `c sin(z)` zoomed
      in past the handover, errors, light and dark, the sidebar at its smallest width, and VoiceOver's
      names. Say whether the sidebar scrolls at the window's default size
- [x] Measure how long a sharp picture of `c e^z` takes on the processor in the app, and compare it with
      the second that the spec expects
- [x] Say which guidelines shaped the result, and where it departs from them
