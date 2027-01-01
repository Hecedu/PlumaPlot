# Fractal formulas

**Intent.** Explore other sets than those of z² + c: a few famous ones to pick, and one of your own to
type and see right away, as the graph does for functions.

This replaces the choice of only z² + c in the [fractal mode design](2026-12-24-fractal-mode-design.md).

## Approaches

1. **A menu with famous formulas and one Custom entry (picked).** Little space, and one formula to look
   after.
2. A list of typed formulas. Better to compare your own, but needs naming and deleting, and nothing in
   the app is kept after quitting anyway.
3. Only the famous ones. Less work, but nothing of your own.

How formulas are calculated:

1. **One list of simple steps for each formula, which the processor goes through and the graphics chip
   gets as a shader (picked).** The famous ones are typed formulas too, so there is one way for all.
2. A handwritten version of each famous one. Faster on the processor, but two more versions of
   everything, and typed ones still need the first.

z² + c keeps its own handwritten versions, so that it stays as it is.

## Findings

Measured on 2026-12-25 on an M4 Pro with a throwaway version, and nine formulas:

- The chip takes 12 to 25 ms to accept a new formula. The first one after launch took up to 140 ms.
- A picture of 2400×1600 points takes the chip 5 to 13 ms, and the processor 60 to 950 ms.
- With + − × ÷, powers, `conj`, `re`, `im` and `abs`, chip and processor agree as far as today.
- `sin`, `exp` and `ln` only have single precision on the chip. With those, both agree while neighboring
  points are at least 0.0004 apart, which in a full window is a zoom of about 6 times. Since 2026-12-28
  the shader has its own, which fill in the missing digits. They agree to about 14 digits, and pictures
  while points are at least 10⁻¹⁰ apart, a zoom of over 20 million. They take the chip 5 to 14 times as
  long as z² + c. Some formulas, such as `z^2.5 + c`, are chaotic long before that.
- Parts of the Burning Ship are chaotic: moving the picture by a billionth of a pixel changes them more
  than the chip's rounding does. Differences there are no mistake.

## Behavior

**Menu** (replaced by thumbnails, and Custom by a view of its own, in
[fractal pickers](2026-12-28-fractal-pickers-design.md))

- "Formula" is the first section of the sidebar, with a pop-up button: Mandelbrot, Cubic, Quartic,
  Burning Ship, Tricorn, and below a line, Custom.
- The formula is typeset below it:

  | Name | Formula |
  |---|---|
  | Mandelbrot | z² + c |
  | Cubic | z³ + c |
  | Quartic | z⁴ + c |
  | Burning Ship | (\|Re z\| − i\|Im z\|)² + c |
  | Tricorn | z̄² + c |

- The minus of the Burning Ship is a plus elsewhere. That gives the same set upside down here, as the
  imaginary axis points up.
- The control below that swaps the sets has the name of the formula in place of "Mandelbrot Set", which
  stays for z² + c. So do the small picture's buttons, hints and what VoiceOver reads.
- Each formula has its own 12 places and 12 Julia sets, on pages of six, and its own point c and
  positions, and is found again as it was left. Colors,
  detail, the small picture's corner, and which set is large are shared.
- Changing the formula fades to the new picture, like picking a place.

**Custom**

- The first time, it starts with the formula, point c and position that were shown until then.
- A field for the formula, which is typeset below while typing. A second one, "z starts at", is 0
  unless changed. Both can be complex numbers.
- The picture changes with each letter typed. The view and c stay where they are.
- If the text can't be read, the last picture stays, the field is outlined, and a message says why.
  VoiceOver only reads it out when the field is confirmed or left.
- No places. Reset View (⌘0) shows −3 to 3 across and −2.25 to 2.25 up.

**What can be typed**

- z, c, numbers, `i`, `e`, `pi`, `tau`, + − × ÷, powers, parentheses, and products without a sign, as
  in the function list.
- `conj`, `re`, `im`, `abs`, `sqrt`, `cbrt`, `exp`, `ln`, `log`, `log2`, `log10`, the trigonometric
  functions of the function list, their inverses, and `sinh`, `cosh`, `tanh`.
- Roots, logarithms and powers that aren't whole numbers have their principal value. So `cbrt(-8)` is
  1 + 1.73i here, not −2. 0 to a positive power is 0.
- Not `floor`, `ceil`, `round`, `sign`, conditions, equals signs, or the letters of sliders.

**Pictures**

- The large set shows for which c the starting value doesn't escape. For a Julia set, z starts at the
  point. Both as for z² + c.
- A point has escaped once it is farther than 256 from 0, or has no value, as after dividing by 0.
- Colors blend for any formula, however fast it grows. The fraction of a step comes from how far the
  last step went past 256, on a scale of log log.
- Beyond what the chip can do precisely, the processor takes over. With `sin` and the like that is
  early, and a sharp picture can then take up to about two seconds. A rough one is there sooner.

## Constraints

- z² + c looks the same as today, pixel by pixel, and takes no longer.
- Typed text never becomes part of the shader. Only the steps it was turned into do.
- No added library. Drawing never blocks the window. Slow pictures can be abandoned as today.
- The function list reads and shows everything as before.

## Guidelines

From Apple's Human Interface Guidelines, as of 2026-12-25:

- [Pop-up buttons](https://developer.apple.com/design/human-interface-guidelines/pop-up-buttons): for one
  of several choices where space is limited, with a label, a useful default, and Custom for what is
  needed less often.
- [Text fields](https://developer.apple.com/design/human-interface-guidelines/text-fields): a label in
  addition to the hint inside, fields of the same width below each other, a tooltip for text that
  doesn't fit, and checking when it makes sense. Here that is while typing, as the picture changes too.
- [Segmented controls](https://developer.apple.com/design/human-interface-guidelines/segmented-controls):
  nouns as labels. More than five to seven segments would be too many, hence no such control for the
  formulas.
- [Page controls](https://developer.apple.com/design/human-interface-guidelines/page-controls): centered
  below the pages. The dots aren't supported in macOS, hence two buttons and “1 of 2”.
- [Scroll views](https://developer.apple.com/design/human-interface-guidelines/scroll-views) and
  [gestures](https://developer.apple.com/design/human-interface-guidelines/gestures): a horizontal scroll
  view may be inside a vertical one, pages follow the fingers, and gestures only add to the buttons.
- [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility): errors have
  an icon and text, not only a color.

**Where it departs:** Sidebars should show what matters without scrolling where possible. The new section
may make this one scroll at the window's default size.

## Testing

- Reading: what can be typed, what can't with its message, and that the function list is unaffected.
- Values against known ones, such as `e^(i pi)` = −1, and known points of each famous set.
- Chip and processor give the same picture, up to where the processor takes over.
- Typing z² + c gives the same as the Mandelbrot entry.
- Each formula is found as it was left, and Custom starts with what was shown.

## Non-goals

Several typed formulas and saving (both since in
[saving in fractal mode](2026-12-29-fractal-saving-design.md)), formulas that settle rather than escape (Newton) or use earlier values
(Phoenix), finding where z should start, double precision for `sin` and the like on the chip, and the math
keyboard in this mode.

## Left to the builder

The famous sets' places and first c, spacing, and how the steps are stored.
