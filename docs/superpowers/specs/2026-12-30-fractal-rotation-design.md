# Turning fractals

**Intent.** Turn the large fractal with two fingers on the trackpad, as in Photos, and feel when it is at a
quarter turn. Approved on 2026-12-30.

This adds to the [fractal mode design](2026-12-24-fractal-mode-design.md).

## Approaches

1. **The angle is a part of the view, and pictures are calculated at it (picked).** While turning, the
   pictures that are there turn along, until a sharp one takes their place. Sharp at any angle, without
   empty corners.
2. Only turning the finished picture. Less work, but blurry, and the corners stay empty.

## Behavior

- **Twist.** Two fingers turn the picture around the pointer, also while pinching. It stays at the angle it
  is left at.
- **Snapping.** At 0°, 90°, 180° and 270° it catches with one haptic tap, and takes 5° more to leave. It goes on
  from there without a jump. Let go within 5° of one, it settles there. As it starts upright, a pinch
  doesn't tilt it by accident.
- **Commands.** Rotate Left (⌘L) and Rotate Right (⌘R) in the View menu go to the next quarter turn, around the
  middle of the part in view. VoiceOver has both as actions on the picture, and reads the angle.
- They glide there, as steps of the mouse wheel do. With Reduce Motion, the picture fades instead.
- **Reset View** (⌘0) also makes it upright.
- Dragging, zooming and moving the point work the same at any angle.
- Each set of each formula has its own angle, along with its position.
- **Grid.** Lines turn along. Numbers and names stay upright, next to their axis or at the edge.
- **Small picture.** Always upright, as it is an overview.
- **Kept** in files and in saved places. Those without an angle are upright.
- **Export** starts at the angle of the window, and can be turned on its own in the sheet, with the same twist and
  commands. Aligning works along the sides of the picture.

## Limits

- The tap needs a Force Touch trackpad with a finger on it. The system decides, also about turning it off.
- The 3D graph turns as before, without snapping. The flat graph doesn't turn.

## Guidelines

From Apple's Human Interface Guidelines, as of 2026-12-30:

- [Gestures](https://developer.apple.com/design/human-interface-guidelines/gestures): the standard gesture to
  rotate, which follows the fingers at once, and isn't the only way.
- [Playing haptics](https://developer.apple.com/design/human-interface-guidelines/playing-haptics): the
  system's pattern for alignment, for what it is meant for, once per snap and along with what is seen.
- [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility): commands in
  place of the gesture, and a fade with Reduce Motion.
- [The menu bar](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar): in the View menu,
  dimmed in the other modes.

**Where it departs:** no button in the window. The gesture is standard, and the menu shows the commands.
The sheet for an export has buttons, as the menu is about the window behind it.
