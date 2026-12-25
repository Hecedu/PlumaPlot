# Sliders

**Intent.** Use letters for numbers, as in `y = a*x^2`, and change them with a slider to see what they
do to the graph.

## How to use them

- A row such as `a = 2` is a slider. Its range is −10 to 10, or wider if the number is larger.
- A condition sets the range: `a = 2 for 0 <= a <= 5`.
- A function with letters that have no value yet offers to add the sliders, which start at 1.
- All kinds of graphs can use the letters, including points: `(a, b)`.

## Approaches

- **Sliders are rows in the list.** Typing works as for any other row, and the value stays visible as
  text. Dragging changes the number in that text.
- A panel of their own. Takes more space, and the letters would be away from the functions.
- Values that belong to one function. Two functions could not share a letter.

## Details

- Any letter works but x, y, r and θ, which are coordinates, and e and π, which have a value.
  Horizontal lines are written as `y = 3`, since `b = 3` is a slider.
- In `f(a) = a^2`, a is the variable of the function, not the slider.
- If two rows define the same letter, the first counts and the other one says so.
- Dragging goes in round steps, about 100 to 1000 of them, and stays in the range.
- The range stays as it is while dragging, although it depends on the value.
- The offer only appears if the letters are all that is missing, and not for something like `sn(x)`,
  which is more likely misspelled.
- Slider rows have a gray number without a color, as they aren't on the graph.

## Non-goals

Values that depend on other sliders (`b = 2a`), animation, and steps of a chosen size.
