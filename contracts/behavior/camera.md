# Camera

Status: implemented in `foundation/addons/camera`. The state is checked by
headless tests under Godot 4.7.2. The rig's touch path was exercised on macOS
with synthesised touch events on 2026-11-24; real pinch and twist gestures on
a device have not been observed.

The addon depends on nothing else. It has two parts: `OrbitCameraState`, the
numbers, and `OrbitCameraRig`, the node that reads input and moves a
`Camera3D`.

## OrbitCameraState

The state is a focus point on a horizontal ground plane, a yaw, a pitch above
the horizon and a distance.

- The focus always lies on the ground height and inside the bounds rectangle
  (ground x and z). Positions outside are clamped to the nearest edge.
- Distance is clamped to its limits. Limits given in the wrong order are
  swapped; non-positive or non-finite limits are ignored.
- Pitch is clamped to its limits, which are held inside 5°…89°. Yaw wraps to
  −π…π.
- `zoom_by(factor)` divides the distance by the factor. Factors that are zero,
  negative or non-finite are ignored.
- `pan_by_screen(delta, screen_height, fov)` moves the focus as if the ground
  were dragged by `delta` pixels: dragging right moves the focus toward
  screen-left, dragging down moves it away from the camera. A horizontal drag
  moves the focus by exactly the distance the drag covers on a plane through
  the focus facing the camera. Vertical drags are scaled up for the ground's
  foreshortening, limited as if the pitch were at least about 17°.
- Every non-finite input is ignored and leaves the state unchanged.
- `camera_transform()` places the camera `distance` from the focus, looking at
  it, with the world's up direction. At yaw 0 the camera sits toward +z.
- `ground_point(origin, direction)` returns where a ray meets the ground
  plane, or null when the ray is parallel to the ground or points away.
- `distance_to_fit(radius, fov, view_size)` returns how far back the camera
  must be for a circle of that radius on the ground to fit the narrower side
  of the view, or 0 for input it cannot use.

## OrbitCameraRig

The rig owns one `Camera3D`, makes it current, and moves it toward the state
every frame. `smoothing` sets how quickly; 0 moves it at once. `snap()` moves
it at once on request.

Input is read in `_unhandled_input`, so presses that a UI control handled
never reach the camera.

| Input | Effect |
| --- | --- |
| One finger drag, or left mouse drag | Pan |
| Two finger pinch, mouse wheel, trackpad magnify | Zoom |
| Two finger twist, or right or middle mouse drag | Turn; mouse drag also tilts |
| Two finger drag | Pan by the movement of the midpoint |
| Trackpad two-finger scroll | Pan |

A press released within `tap_slop` pixels of where it began, with no second
finger down, emits `tapped(screen_position)` and does not pan. Movement inside
the slop is not applied as a pan. Mouse events that the engine synthesises
from touches are ignored, so a touch is never handled twice.

`screen_to_ground(position)` returns the ground point under a viewport
position, or null.

`frame(bounds, subject, ground_height, yaw, pitch)` points the camera at a
subject rectangle so that it fills the screen, and lets the player roam over
the bounds rectangle. How much room is left around the subject, how close and
how far the player may then zoom, and how far the camera may tilt are
properties of the rig.

## Not provided

- Tilt by touch gesture, inertia after a drag, and zoom toward the pinch point.
- Terrain height: the ground is one flat plane.
- Collision with scenery, multiple cameras, or transitions between views.
- Reduced-motion handling for the smoothing.
