# Tables and best-fit lines

**Intent.** Enter measured data in two columns, see it as points, and draw the straight line that fits
it best.

## How to use them

- Table in the menu of the + button adds a table. A blank row always follows the last one.
- Tab goes to the next cell, and Return to the one below.
- Cells copied from a spreadsheet, or lines with commas, fill the table from the cell they are pasted
  into. A first line with only names is left out.
- Best-Fit Line draws the line, with its equation and R² below the table.
- Show All Points moves and zooms the graph to the data, which often is far from the origin.

## Approaches

- **A table is another kind of row in the list, and its line is a function.** Tracing, Value, Y Intercept
  and Intersection work for the line without code of their own.
- Text such as `(1, 2), (3, 4)` with a grid to edit it. Half-filled rows have no text to be written as.
- A window of its own for data. Too much for two columns.

## Details

- Cells take numbers, `1/2`, `pi`, letters with a slider, and `1.5e-7`, where e is not the constant.
- Rows with a blank cell are left out. Cells that aren't numbers are red, and the others still count.
- The line has the least squares of the vertical distances. It needs two different x values.
- Its equation has up to six digits per number, but it is drawn and searched with all of them.
- R² is left out if all points have the same y, as it isn't defined then.
- A held point wins from the line if the pointer is on its dot.
- Tables have up to 1000 rows, and scroll from 8 on.

## Non-goals

Other kinds of curves to fit, more than two columns, names for columns, formulas for a column, opening
files, and a different scale for each axis.
