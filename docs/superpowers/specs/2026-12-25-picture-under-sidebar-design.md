# The graph and fractals under the sidebar

**Intent.** The sidebar slides over the picture, which moves along so that what is in the middle stays in
the middle of the part in view.

Until 2026-12-30, the 2D graph and fractals stayed in place instead, and only the 3D graph moved along.

## Approaches

- **The picture ignores the safe area at the top and on the right.** It is as large as the window, and
  the sidebar covers a part of it. This is the one chosen.
- `backgroundExtensionEffect()`. The view is still resized, and a mirrored, blurred copy fills the rest.
  The copy would look like curves and details that don't exist.
- Animating the change of size. Curves and details would be stretched on the way.

## Details

- **Opening, closing and resizing the sidebar:** the middle of the part in view stays there, in all three
  modes. The picture is centered at each step of the sidebar's own animation, so both move as one, also when
  dragging the edge of the sidebar. A glide of its own would trail behind.
- **Viewports are for the part in view** and don't change when it does. Only `GraphArea` does, so nothing has
  to be converted, and a file keeps the same view with the sidebar open or closed.
- **The zoom stays.** Only the whole set of a fractal, until it is moved, and the cube of the 3D graph fit the
  part in view, so they can get larger or smaller.
- **Curves and fractals** are updated as while panning: the last picture moves along until there is a new one.
- **The middle** is that of the part in view: for Reset View, the zoom buttons, results of a search,
  points of a table, places, and sets that are shown for the first time.
- **Labels** (names of the axes, numbers at the edge, points, the popup while tracing) stay clear of the
  sidebar.
- **Search and “No solution in view”** only count what is in view. After centering on a result, the results
  stay the same when the sidebar moves, as the one in the middle could be missing otherwise.
- Buttons, the search panel and the small fractal stay next to the sidebar. So does the area that takes
  the mouse.
- **Resizing the window** works as before: what is in the middle of the part in view stays there. The whole set, until it is moved, fits the part in view.

- **Legibility:** a layer in the color of the window, 65% opaque, is behind the sidebar's text. Without
  it, notes only had a contrast of 2.3:1 over an almost white fractal.

## Cost

The covered part is drawn too: 38% more at the window's default size with the sidebar open.

## Human Interface Guidelines

- [Layout](https://developer.apple.com/design/human-interface-guidelines/layout): full-window content
  extends underneath sidebars, and what matters stays in the safe area.
- [Sidebars](https://developer.apple.com/design/human-interface-guidelines/sidebars): visually rich
  content extends beneath them.
- [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility): text
  keeps enough contrast on any fractal.
- [Motion](https://developer.apple.com/design/human-interface-guidelines/motion): the picture has no motion of its
  own. It follows the system's, which is brief and can be reversed on the way.
- **Where it departs:** they suggest the background extension effect if a sidebar covers important parts
  of an image. Here the picture can be moved, and centering keeps clear of the covered part.
