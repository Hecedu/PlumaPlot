# A 3D graph

**Intent.** Graph functions of two variables, and everything else the graph can do, in space. Whoever
knows the 2D graph should find the same rows, buttons and searches, and only learn how to turn the view.

The goal was "a 3D grapher mode that matches the features of the 2D grapher". The decisions below are my
calls, as it was asked to go ahead without questions.

## Approaches

1. **Meshes from the processor, drawn with Metal (picked).** Surfaces are calculated with the parser's own
   functions, in double precision, and refined where they bend, jump or end. Turning the view only
   draws again. The app already compiles shaders from source.
2. SceneKit. Deprecated, and its lines are one pixel wide.
3. Ray marching in a shader, compiled for each function. Sharp at any zoom, but in single precision,
   slow for the integrated chips, and tracing and searching would need the functions on the processor anyway.

**Rows.** `MathStatement` gets one case, `.space`, for everything in 3D. The sidebar, undo, sliders,
natural input and styles then work without a second version of them. The 3D graph has its own list of rows, as
`y = x^2` is a curve in one and a surface in the other.

## What can be graphed

| 2D | 3D |
| --- | --- |
| `y = x^2`, `x^2`, `f(t) = t^2` | `z = x^2 + y^2`, `x^2 + y^2`, `f(x, y) = xy`, also for x and y: `y = x^2 + z` |
| `x^2 for x < 3`, several pieces | The same, and `and` for two conditions: `xy for 0 < x < 1 and y > 0` |
| `r = 2cos(θ)` | Cylindrical coordinates: `r = 2 + cos(3θ)`, `r = z`, `z = r^2`, `z = r cos(θ)`, and [spherical ones](2027-01-01-spherical-coordinates-design.md): `ρ = 2 + cos(3φ)` |
| `(cos(t), sin(t))` | A curve `(cos(t), sin(t), t/5)`, or a surface with two variables: `(u cos(v), u sin(v), v)` |
| `(2, 3)`, several points | `(1, 2, 3)`, several points |
| `x^2 = 9`: lines | `x^2 = 9`: planes |
| `x^2 + y^2 = 9` | `x^2 + y^2 + z^2 = 9`, and any others in x, y, z, r and θ |
| `y > x^2`: an area | `z > x^2 + y^2`: a solid |
| `a = 2`: a slider | The same |
| A table with a best-fit line | A third column, and a best-fit plane |
| Text | The same |

- A letter that isn't a coordinate needs a slider, which the row offers to add. In three coordinates, `t`, or
  `u` and `v`, are the variables of the curve or surface.
- A curve goes around once if it repeats, and otherwise from −100 to 100, as in 2D. A surface goes around
  once in each variable that repeats, and otherwise from −10 to 10. Conditions change that.

## The view

- It shows a cube of space, −5 to 5 at first, with the same scale on all axes, so that spheres look round.
  Whatever leaves the cube is cut off.
- Grid: lines at round numbers on the three sides of the cube that face away, the axes through the
  origin, and numbers and names at the edges. The same button hides all of it.
- Surfaces are lit from the viewer's side, and solids are translucent. They are plain at first. **Surface Grid**,
  in View > 3D View and in the menu of the button next to the grid button, shows lines at round numbers on them.
- Thickness and line style apply to these lines, as they do to curves, and are dimmed while the lines are hidden.
  The lines of `<` and `>` are dashed or dotted, as the boundary isn't part of the solid. Without lines, only the
  sidebar tells `<` from `≤`.
- **Orthographic**, in the same menus, removes the perspective: parallel lines stay parallel, and lengths don't
  depend on how far away they are. The cube keeps its size, and ⌘0 keeps the choice. A surface seen exactly from its
  edge, such as `z = 1` from the front, is drawn as a line, as it would have no width otherwise.
- **Walls at Jumps**, in the same menus, joins the two sides where a function of two variables jumps, such as
  between the steps of `floor(x)`. It is off at first, as walls aren't part of the function, and ⌘0 keeps the
  choice. There is none at a pole, across places without a value, or where only one side is in view. Tracing
  shows the function's actual value, and searches don't find anything on walls.
- While a new mesh is calculated, the last one moves along, as the contours of the 2D graph do.

## Moving around

- Drag to turn the view, scroll or pinch to zoom, Shift-drag to move. The two-finger rotate gesture turns it
  around the z axis.
- The zoom buttons, ⌘+, ⌘− and ⌘0 work as in 2D. ⌘0 also goes back to the first direction.
- **A view cube in the bottom right corner** turns like the graph, as in Maya, and shows the axes. Clicking one of
  its sides, edges or corners looks from there, and dragging it turns the graph. The part under the pointer is
  highlighted. It goes above the window's buttons where it would touch them. VoiceOver reads which part is in
  front, and has an action for each side.
- View > 3D View has Angled, From Above, From the Front and From the Side, and commands to turn left, right, up and
  down (⌥⌘ and the arrow keys), as gestures shouldn't be the only way.
- The view glides to a chosen direction in a quarter of a second, the shorter way around, and at once with Reduce
  Motion. Turning it by hand or choosing another direction takes over.
- Drag a curve or point to trace it, as in 2D. **Surfaces are traced while the Trace button is on, or with
  Option.** They fill most of the view, so there would be no place left to turn it otherwise.
- Tracing rounds x and y and calculates z. The popup also has t, u and v, or r and θ.

## Search

The same panel, with the same choices.

- Value takes x and y, or t, or u and v. An equation gives every z in view.
- Max and Min search the visible part, or a range of both inputs, whose outline is shown.
- Z Intercept takes the place of Y Intercept.
- Intersection: two surfaces meet along a curve, which is drawn on the graph. A curve and a surface, or two
  curves, meet at points, which are listed. A parametric surface needs a function, an equation or a cylindrical
  surface as the other one, and can't be searched with a curve. Surfaces that only touch don't count as crossing.
- As in 2D, curves and parametric or cylindrical surfaces have no Max, Min or intercepts.
- Points have three coordinates. Centering, hovering, copying and pages work as before.

## Parts

- `Math/SpaceStatement.swift` reads rows, `SpaceCompiler.swift` turns syntax into functions of a point.
- `Space/SpaceViewport.swift`: the cube, the direction, and the projection, shared by the labels and the shader.
- `Space/SurfaceMesher.swift`: functions, cylindrical and parametric surfaces, on triangles that are split
  where needed. An edge alone decides whether it is split, so neighbors always fit together.
  Walls come last in the mesh, so that searches can leave them out.
- `Space/SolidMesher.swift`: equations and inequalities, on a grid of tetrahedra.
- `Space/SpaceMeshUpdater.swift`: in the background, on all cores.
- `Space/SpaceRenderer.swift`, `SpaceShaderSource.swift`: Metal, to a layer or to a picture.
- `Space/SpaceTracer.swift`: the pointer.
- `Space/SpaceAnalyzer.swift`, `SurfacePeakFinder.swift` and `SpaceSearch.swift`: searches, which are remembered
  while the view only turns.
- `Space/SpaceGraphView.swift`: puts it together with the labels. `Graph/GraphOverlay.swift` has the markers and
  the popup of both graphs.
- `Space/SpaceExplorer.swift`: the state of the mode. `Space/SpaceView.swift`: the graph with its search panel.

## Guidelines

From Apple's Human Interface Guidelines, as of 2026-12-29:

- [Gestures](https://developer.apple.com/design/human-interface-guidelines/gestures): standard gestures do
  what is expected, and there is another way to do everything important.
- [The menu bar](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar): the directions
  and turning are in the View menu, which also has the modes.
- [Menus](https://developer.apple.com/design/human-interface-guidelines/menus): a checkmark shows that the surface
  grid, the walls or the orthographic view are on, and a separator keeps them apart from the directions.
- [Segmented controls](https://developer.apple.com/design/human-interface-guidelines/segmented-controls):
  three modes with short nouns, all text or all symbols, with tooltips.
- [Charts](https://developer.apple.com/design/human-interface-guidelines/charts): the data stands out from
  the grid, numbers follow familiar sequences, and VoiceOver gets the axes with their bounds instead of
  each number.
- [Color](https://developer.apple.com/design/human-interface-guidelines/color) and
  [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility): line styles
  tell surfaces apart without color, and grid lines are stronger with Increase Contrast.
- [Motion](https://developer.apple.com/design/human-interface-guidelines/motion): the glide shows which way the view
  turns. It is brief, can be interrupted, and is left out with Reduce Motion.

**Where it departs:** the view cube is a custom control, as there is no standard one. Its edges and corners are
smaller than the 20 points that are the least for a control on the Mac, but sides are larger, and dragging and
the menu do the same. the modes are switched in the window's content rather than in a toolbar, as before. Dragging
turns the view rather than scrolling it, as in other 3D apps.

## Non-goals

Vector fields, an opacity setting, exporting, saving rows, and lists of points where
three surfaces meet.
