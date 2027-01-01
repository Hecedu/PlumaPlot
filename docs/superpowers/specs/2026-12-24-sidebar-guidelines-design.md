# Graph sidebar and the Human Interface Guidelines

**Intent.** Compare the sidebar of the graph mode with Apple's
[Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines), and fix
where it falls short. Checked on 2026-12-24 against the pages as they were then, in the running app.

## Findings

Contrast was measured in dark mode, in an inactive window.

| # | Severity | Finding | Guideline |
|---|---|---|---|
| 1 | High | Removing a row can't be undone. Edit > Undo then takes back typing in *another* row instead. What was typed can't be undone either after leaving a row. | [Undo and redo](https://developer.apple.com/design/human-interface-guidelines/undo-and-redo): let people undo multiple times, and show the result. [Feedback](https://developer.apple.com/design/human-interface-guidelines/feedback): avoid unexpected, irreversible data loss. |
| 2 | High | The button that removes a row takes clicks on 12×12 points only, and doesn't react to the pointer. | [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility): 28×28 by default on the Mac, at least 20×20. |
| 3 | High | Color and line can only be found by right-clicking a 22-point number. A right-click elsewhere on the row does nothing, and the menu bar has no command of the sidebar. | [Context menus](https://developer.apple.com/design/human-interface-guidelines/context-menus): support them consistently, with every item in the main interface too. [The menu bar](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar): list app-specific commands. |
| 4 | High | A new row is blank. Nothing says that it can be typed in, or what. Without rows, the sidebar is empty. | [Text fields](https://developer.apple.com/design/human-interface-guidelines/text-fields): show a hint. [Entering data](https://developer.apple.com/design/human-interface-guidelines/entering-data): be clear about the data you need. |
| 5 | High | Small text is too faint: errors 4.0 to 1, the ends of a slider 3.2, the number of a slider 3.9. | Accessibility: 4.5 to 1 up to 17 points. |
| 6 | Medium | Rows can't be reordered, though the order matters: notes introduce what is below them, and the first of two sliders for a letter counts. | [Lists and tables](https://developer.apple.com/design/human-interface-guidelines/lists-and-tables): let people reorder a list. [Drag and drop](https://developer.apple.com/design/human-interface-guidelines/drag-and-drop): offer alternatives to dragging. |
| 7 | Medium | Only a thin cursor shows which row is being edited, and the math keyboard types into. | [Focus and selection](https://developer.apple.com/design/human-interface-guidelines/focus-and-selection): highlight the row in a list. |
| 8 | Medium | Only red text marks a cell that isn't a number. | Accessibility: convey information with more than color. |
| 9 | Low | The keyboard button looks the same whether the keyboard is open or closed. | [Toggles](https://developer.apple.com/design/human-interface-guidelines/toggles): make the difference in state obvious. |
| 10 | Low | VoiceOver calls a table a function when removing it, and doesn't group what belongs to a row. | [VoiceOver](https://developer.apple.com/design/human-interface-guidelines/voiceover): describe elements and how they are grouped. |

## Behavior

- **Undo** covers adding, removing, moving, hiding and showing rows, adding sliders, dragging a slider,
  color and line, and what was typed in a row or cell once it is left. Each reverses only what it did,
  so later changes to other rows are kept. The menu names the action. The row scrolls into view, and
  the sidebar opens if it was closed or the fractal mode was on. Typing in the active field is undone
  first.
- **Remove** takes clicks on 28×28 points and shows a circle under the pointer. It looks the same
  otherwise. A scroll bar that shows only while scrolling has room beside it, as it goes over the rows.
- **Context menu** on every row: Hide or Show on Graph, Color and Line…, Move Up, Move Down, Remove.
  What doesn't apply is left out. A right-click on the square opens the color and line right away.
- **Function menu** in the menu bar: the same for the row being edited, and to add an equation, a table
  or text. What doesn't apply is dimmed. The View menu shows and hides the math keyboard.
- **Dragging** a row moves it, like a layer in an image editor (since 2026-12-30). Its square, a finished
  equation and all empty parts of it can be grabbed. What can be edited keeps its own drags: text,
  cells and sliders. There is no grip: the pointer is an open hand over the square, and its
  tooltip says so. The row follows the pointer
  and lets a little of the others through, a line shows where it goes, and nothing else moves before the drop. The list
  scrolls when the pointer is at its edge. Letting go next to its own place changes nothing.
- **The square** at the start of a row has the color of the curve and is as high as the row. A quick click
  hides the function, which leaves an outline. Holding it for 0.3 seconds picks the row up instead, and moving
  does right away. A right-click opens color and line. Sliders and text have a gray one, only for dragging.
- The system's `reorderable()` came before that. It is only on macOS 27, and a drag could only start at the
  thin empty edges of a row, not at its number.
- The menus move a row as well, along with ⌃⌘↑ and ⌃⌘↓ (as in Notes), and so do actions for VoiceOver.
- **Text** has a letter in a frame as its icon, as for text boxes in other apps. Lines of text would look like a
  grip, and a note like a file.
- **Hints**: an empty row says “Enter an equation”. Without rows, the sidebar says how to add one.
- The row being edited has a light background.
- Small text has a contrast of at least 4.5 to 1.
- A cell that isn't a number has a red outline, and its text stays readable.
- The keyboard button gets a symbol that closes the keyboard while it is open.

## Approaches

- **Undo by reversing each change (picked)**, in the undo manager of the window. An active field has an
  undo manager of its own, so what was typed moves to the one of the window when the field is left, or
  before another change. Putting back a copy of the whole list is simpler, but would also drop what was typed since.
- **Keep the custom list (picked)** rather than SwiftUI's `List`, which has reordering on macOS 26 but
  brings its own selection, spacing and focus.

## Where it departs from the guidelines

- **The buttons are at the bottom.** A sidebar should have nothing critical there, as the bottom of a
  window can be off screen. They stay next to the graph's own controls, and now all have a menu command
  or, for a new row, Return.
- **An x removes a row**, where the standard symbol for deleting is a trash can. One on every row
  would weigh more than the functions. Removing can be undone.
- **Typing in a panel.** Inspectors should prefer simple controls, but functions have to be typed. The
  sliders and the math keyboard are there to type less.
- **On the right**, where sidebars are on the left, as an inspector of the graph.

## Non-goals

Selecting several rows, copying rows, and the sidebar of the fractal mode.
