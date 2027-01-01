# Menus, keyboard shortcuts and settings

How to use it is in [keyboard-shortcuts.md](../../keyboard-shortcuts.md).

**Intent.** Everything the app can do is in the menu bar, where one would look for it. What is done often has a
keyboard shortcut, and all shortcuts can be changed. A Settings window has what one would want to choose once.

Requested on 2026-12-30, to be carried out without questions in between. All choices below are the builder's.

## Approaches

1. **One list of commands (picked).** Each command has a name, a menu and a shortcut in one place. The menus, the
   tooltips, the Settings window and the help window all read from it, so they can't disagree.
2. Changing the shortcuts of finished menu items through AppKit. Less to change, but SwiftUI sets them again
   whenever a menu updates.
3. Leaving it to System Settings > Keyboard > App Shortcuts. Nothing to build, but it goes by the names of menu
   items, which change here (Show Grid, Hide Grid), and it can't tell what is taken.

## What was missing

- Zooming, searching, the grid, the sidebar of a fractal, the small picture, saving places, and formulas and
  palettes could only be reached in the window.
- The View menu had everything from modes to turning cubes, and a submenu of eleven items.
- Two features had a shortcut that no menu showed (⌘F and the zoom keys).

## Which command gets a shortcut

A command has a menu item if it does something to the window, the row being edited or what is shown. It also has
a shortcut if it is used again and again while exploring or typing. Choices made once in a while have none, but
can be given one. What needs something under the pointer, such as deleting a saved place, stays in its context
menu.

| Menu | Command | Shortcut | Why |
|---|---|---|---|
| File | New Tab | ⌘T | As in Finder and Safari. The app has no fonts to show |
| File | Export… | ⇧⌘E | As before |
| Edit > Find | Show Search | ⌘F | The standard one, as before |
| Edit > Find | Value, Maximum, Minimum, Y Intercept (Z in 3D), Intersection | – | One click in the panel |
| View | 2D, 3D, Fractal | ⌘1, ⌘2, ⌘3 | As before |
| View | Zoom In, Zoom Out | ⌘=, ⌘− | As before. ⌘+ works too |
| View | Reset View | F | As before. ⌘0 works too |
| View | Show Grid | ⌘' | As in drawing apps |
| View | Show Math Keyboard | ⌘K | Often, while typing |
| View | Natural Input | – | Chosen once |
| View | Show Sidebar | ⌃⌘S | The system's for sidebars |
| Function | Add Equation | ⇧⌘N | The second thing to make new, after ⌘N |
| Function | Add Table, Add Text | – | Now and then |
| Function | Add Sliders, Show All Points | – | Also right in the row |
| Function | Show on Graph | ⇧⌘H | Often, to compare |
| Function | Color and Line… | ⇧⌘C | The system's for colors |
| Function | Move Up, Move Down | ⌃⌘↑, ⌃⌘↓ | As before |
| Function | Remove | ⇧⌘⌫ | ⌘⌫ deletes text in the row |
| 3D | Angled, From Above, From the Front, From the Side | – | One click on the cube |
| 3D | Turn Left, Right, Up, Down | ⌥⌘ and an arrow | As before |
| 3D | Orthographic, Surface Grid, Walls at Jumps, Trace Surfaces | – | Chosen once, or held with ⌥ |
| Fractal | Explore Julia Set | ⌘J | The main thing to go back and forth between |
| Fractal | Show Small Picture, and its position | – | Chosen once |
| Fractal | Rotate Left, Rotate Right | ⌘L, ⌘R | As before |
| Fractal | Save Place | ⌘D | As for bookmarks |
| Fractal | Save Julia Set | ⇧⌘D | Goes with it |
| Fractal | New Formula, Edit Formula, New Palette, Edit Palette | – | Now and then |
| Help | Keyboard Shortcuts | ⌘/ | Next to ⌘?, which opens the Help menu in all apps |

## Behavior

- **Menus** always have all items, dimmed when they don't apply. Those that show and hide something say which.
- **Add Equation, Table and Text** also work while the sidebar is hidden, and show it.
- **Save Place** and **Save Julia Set** show the sidebar with the new one, ready to be named. The gallery of a
  Julia set isn't renewed meanwhile, as that would close the popover.
- **⌘0 and ⌘+** go on working as second shortcuts while their command has its usual one, unless another command
  is given them.
- **Changing a shortcut** (Settings > Shortcuts): click it and press the new one. Esc leaves it, Delete removes
  it. It applies right away, also to the tooltips and the sheet for an export. SwiftUI only updates menus when
  they open, so they are asked to after each change.
- **Taken shortcuts.** If another command has it, a message says which, with a button to use it here instead. Those
  of the system's menu items, such as ⌘C, can't be taken.
- **Not possible:** keys that move the cursor or delete text on their own or with only ⌘, and Tab, Return, Space
  and arrows without ⌘ or ⌃. A letter alone works, like F, while nothing is being typed.
- **Help > Keyboard Shortcuts** lists the current shortcuts, and what the mouse and trackpad can do.

## Settings

| Pane | Settings |
|---|---|
| General | What new windows show, the sidebar in new windows, typing math the way it looks, zoom speed of scrolling |
| Graphs | Grid and line thickness of new graphs. Grid, surface grid, walls at jumps and orthographic view of new 3D graphs |
| Fractals | Colors, detail, grid and small picture of new fractals |
| Export | Format, size and appearance to start with |
| Shortcuts | One for each command, and a button for the original ones |

The ones for new windows don't change open windows or files. Opened files look as they were saved.

**Left out:** appearance and scroll direction, as the system has those. Radians or degrees, as a file would mean
something else on another computer.

## Limits

- No two commands share a shortcut, even if they are for different modes.
- A shortcut that macOS itself uses, such as ⌘Space, never reaches the app, so nothing happens when pressing it.
- ⌘? (⇧⌘/) opens the Help menu, and AppKit takes it away from any other item. It can't be given to a command.
- Tests run without the settings, formulas, places and palettes of whoever runs them, and don't change them.

## Guidelines

From Apple's Human Interface Guidelines, as of 2026-12-30:

- [The menu bar](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar): all commands are
  there, in the standard order, and dimmed rather than hidden. App-specific menus go from general to special.
- [Menus](https://developer.apple.com/design/human-interface-guidelines/menus): the 3D submenu had more than about
  five items, so it is a menu now. Items that show and hide something change their title.
- [Keyboards](https://developer.apple.com/design/human-interface-guidelines/keyboards): standard shortcuts for what
  they are meant for, Command first, modifiers in the order ⌃⌥⇧⌘, and none for rare commands.
- [Settings](https://developer.apple.com/design/human-interface-guidelines/settings): ⌘, in the app menu, panes in
  the toolbar, the title of the pane in the window, and the last pane comes back. Few settings, and none that the
  system has.
- [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility): everything that
  takes a gesture has a command as well, all buttons are at least 24 points high, messages have a symbol and are
  read out, and VoiceOver gets shortcuts in words. A test checks that all controls in Settings have a name.
- [Offering help](https://developer.apple.com/design/human-interface-guidelines/offering-help): tooltips say what
  a button does now, with its shortcut. The help window has a button that leads to the settings.

**Where it departs:**

- F has no modifier key. It was chosen before for being quick, and types a letter in a field.
- ⌘T, ⌘J, ⌘L, ⌘R and ⌘D aren't used the way some text apps do. Nothing here has fonts or a selection to jump to.
- Sidebar and moving rows use Control, like the system's own shortcuts for these.
- Buttons in the Shortcuts pane are 24 points high rather than the usual 28, to fit more commands. The minimum
  is 20.
