# Fractal in motion

**Intent.** Make the fractal look like one continuous picture while it is dragged and zoomed. Today it
has black edges, turns blocky, and jumps from one zoom to the next.

## Findings

Measured on 2026-12-25 by running the app's painter through pans and zooms of two seconds: 1200×800
points, two pixels per point, 60 frames a second. Not yet checked in the running app.

- The last picture is moved until the next one is ready, with nothing behind it. The gap is black, like
  the inside of a set.
- When a picture is slow, a rough one takes the place of the sharp one, even after a tiny move.
- A line of the mouse wheel changes the scale by about 10% at once, and the zoom buttons by 50%.

A throwaway version with the layers below gave:

| Movement | Black, typical frame | Black, worst frame | Difference from a perfect frame, 0 to 255 |
|---|---|---|---|
| Seahorse Valley, zoom out | 8.6% → 0 | 13.6% → 0 | 5.8 → 2.5 |
| Deep Spiral, pan | 1.9% → 0 | 2.3% → 0 | 15.4 → 8.9 |
| On the processor, pan | 11.3% → 0 | 18.0% → 0 | 26.7 → 12.6 |
| On the processor, zoom out | 34.1% → 0 | 49.7% → 0 | 51.9 → 18.6 |

## Approaches

1. **Layers (picked).** Up to three pictures on top of each other, so that something is always there and
   sharp parts stay sharp. Costs some memory, and about a fifth more points per picture at rest.
2. Drawing straight to the screen with Metal. Less delay, but slow pictures would still lag, and it is
   a larger rewrite.
3. Tiles, like a map. Good for panning, but weak for zooming without steps.

## Behavior

**Layers**, from back to front. All are moved and scaled along with the view:

- A *backdrop*: 4 times as wide and high as the view, with one point for 16×16 pixels. Renewed once the
  view is at rest, and in motion when it is about to run out.
- A *rough* picture: 1.5 times as wide and high, with one point for 4×4 pixels. Renewed all the time in
  motion.
- The last *sharp* picture. It stays on top until the next sharp one, or until it is stretched 4 times,
  when the rough one is as good.

A sharp picture that takes less than about 200 ms is finished even if the view has moved on. Slower ones
are abandoned as today.

Layers are only combined if they are of the same set, point c and colors. When one of those changes, the
picture is replaced like today, for example while dragging the point.

Only the large picture gets a backdrop and extra width. The small ones don't move.

**Glide**

- A line of the mouse wheel and the zoom buttons (also ⌘= and ⌘−) reach their new zoom in about a
  fifth of a second, fast at first. What is under the pointer stays there, or the middle for the buttons.
- More steps in the meantime add up, so fast scrolling goes as far as it does now.
- Dragging, pinching, or holding a double-click takes over from what is on screen, without a jump.
- Trackpad scrolling, pinching and dragging still follow the fingers directly, without a glide.

**Jumps**

- Picking a place and Reset View (⌘0) fade to the new picture in about a fifth of a second, once there is
  something to show. Until then the old one stays. Flying there would cross up to nine powers of ten.

**Reduce Motion** turns the glide off. The fades stay, as Apple suggests them in place of movement.

## Constraints

- The graph mode doesn't change, though it shares the zoom buttons and the input view.
- Drawing never blocks the window, and nothing is calculated at rest.
- The picture at rest is the same as today, pixel by pixel.

## Guidelines

From Apple's Human Interface Guidelines, as of 2026-12-25:

- [Gestures](https://developer.apple.com/design/human-interface-guidelines/gestures): respond as
  directly as possible. Hence no glide for the trackpad.
- [Loading](https://developer.apple.com/design/human-interface-guidelines/loading): show something as soon
  as possible. Hence the backdrop.
- [Motion](https://developer.apple.com/design/human-interface-guidelines/motion): brief, precise, and
  possible to cancel. Hence the short glide that any input takes over.
- [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility): with Reduce
  Motion, less automatic zooming, and fades in place of movement.

**Where it departs:** Motion advises against animating what is done often, and zooming is. The glide is
there because a jump makes it hard to see what went where, and is kept short for that reason.

## Testing

- The painter: the view is covered while it moves, a rough picture doesn't replace a sharp one, layers of
  different sets or colors don't mix, and it comes to rest with the sharp picture of the last request.
- The glide: it ends exactly at its goal, keeps the anchor in place, adds up, can be taken over, and is off
  with Reduce Motion. The graph still zooms at once.
- The measurements above again with the finished painter, and a look at it in the running app.

## Non-goals

Shimmer in fine detail, which needs about four times the calculation. Coasting after a drag. A faster
calculation.

## Left to the builder

The exact sizes, durations and curve, how the glide is driven, and how the layers are stored.
