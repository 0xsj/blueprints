class_name OrbitCameraState
extends RefCounted
## The numbers behind an orbiting camera: a focus point on the ground, a
## direction and a distance, all kept inside configured limits.
##
## It holds no nodes, so it can be tested headlessly. OrbitCameraRig applies
## it to a Camera3D. The contract is contracts/behavior/camera.md.

const MIN_SCREEN_HEIGHT := 1.0
## Below this pitch, screen panning stops growing with ground foreshortening.
const _MIN_PAN_PITCH_SINE := 0.3

## The point on the ground the camera looks at.
var focus: Vector3:
	get:
		return _focus

## Rotation around the vertical axis in radians, kept in -PI…PI.
var yaw: float:
	get:
		return _yaw

## Angle above the horizon in radians.
var pitch: float:
	get:
		return _pitch

## Distance from the focus to the camera.
var distance: float:
	get:
		return _distance

## Height of the ground plane the focus stays on.
var ground_height: float:
	get:
		return _ground_height

var _focus := Vector3.ZERO
var _yaw := 0.0
var _pitch := deg_to_rad(50.0)
var _distance := 20.0
var _ground_height := 0.0
var _bounds := Rect2(-50.0, -50.0, 100.0, 100.0)
var _min_distance := 5.0
var _max_distance := 60.0
var _min_pitch := deg_to_rad(25.0)
var _max_pitch := deg_to_rad(80.0)


## Sets where the focus may go. [param bounds] is in ground coordinates, x and
## z. A non-finite or negative-size rectangle is ignored.
func set_bounds(bounds: Rect2, height: float = 0.0) -> void:
	if not (bounds.is_finite() and bounds.size.x >= 0.0 and bounds.size.y >= 0.0):
		return
	_bounds = bounds
	if is_finite(height):
		_ground_height = height
	look_at_ground(Vector2(_focus.x, _focus.z))


## Sets the distance range. Values must be finite and positive; they are
## swapped when given in the wrong order.
func set_distance_limits(nearest: float, farthest: float) -> void:
	if not (is_finite(nearest) and is_finite(farthest)) or nearest <= 0.0 or farthest <= 0.0:
		return
	_min_distance = minf(nearest, farthest)
	_max_distance = maxf(nearest, farthest)
	set_distance(_distance)


## Sets the pitch range in radians, held inside 5°…89°.
func set_pitch_limits(lowest: float, highest: float) -> void:
	if not (is_finite(lowest) and is_finite(highest)):
		return
	var floor_angle := deg_to_rad(5.0)
	var ceiling_angle := deg_to_rad(89.0)
	_min_pitch = clampf(minf(lowest, highest), floor_angle, ceiling_angle)
	_max_pitch = clampf(maxf(lowest, highest), floor_angle, ceiling_angle)
	orbit_by(0.0, 0.0)


## Moves the focus to a ground position (x, z), clamped to the bounds.
func look_at_ground(point: Vector2) -> void:
	if not point.is_finite():
		return
	_focus = Vector3(
		clampf(point.x, _bounds.position.x, _bounds.end.x),
		_ground_height,
		clampf(point.y, _bounds.position.y, _bounds.end.y)
	)


func set_distance(value: float) -> void:
	if is_finite(value):
		_distance = clampf(value, _min_distance, _max_distance)


## Sets the direction directly, in radians.
func set_angles(new_yaw: float, new_pitch: float) -> void:
	if not (is_finite(new_yaw) and is_finite(new_pitch)):
		return
	_yaw = wrapf(new_yaw, -PI, PI)
	_pitch = clampf(new_pitch, _min_pitch, _max_pitch)


## Turns the camera by the given angles in radians.
func orbit_by(yaw_delta: float, pitch_delta: float) -> void:
	set_angles(_yaw + yaw_delta, _pitch + pitch_delta)


## Multiplies the magnification: above 1 moves closer, below 1 moves away.
func zoom_by(factor: float) -> void:
	if is_finite(factor) and factor > 0.0:
		set_distance(_distance / factor)


## Pans as if the ground were dragged by [param screen_delta] pixels, so the
## point under a finger stays close to it. [param screen_height] is the
## viewport height in the same units, [param fov_degrees] the vertical field
## of view.
func pan_by_screen(screen_delta: Vector2, screen_height: float, fov_degrees: float) -> void:
	if not (screen_delta.is_finite() and is_finite(screen_height) and is_finite(fov_degrees)):
		return
	if screen_height < MIN_SCREEN_HEIGHT or fov_degrees <= 0.0 or fov_degrees >= 179.0:
		return
	var units_per_pixel := 2.0 * _distance * tan(deg_to_rad(fov_degrees) * 0.5) / screen_height
	var right := Vector2(cos(_yaw), -sin(_yaw))
	var forward := Vector2(-sin(_yaw), -cos(_yaw))
	var depth_scale := 1.0 / maxf(sin(_pitch), _MIN_PAN_PITCH_SINE)
	var moved := (
		-right * screen_delta.x * units_per_pixel
		+ forward * screen_delta.y * units_per_pixel * depth_scale
	)
	look_at_ground(Vector2(_focus.x, _focus.z) + moved)


## Where the camera sits and how it is turned for the current values.
func camera_transform() -> Transform3D:
	var horizontal := cos(_pitch)
	var offset := Vector3(sin(_yaw) * horizontal, sin(_pitch), cos(_yaw) * horizontal)
	var origin := _focus + offset * _distance
	return Transform3D(Basis.IDENTITY, origin).looking_at(_focus, Vector3.UP)


## How far the camera must be for a circle of [param radius] on the ground to
## fit the narrower side of a view of [param view_size] with a vertical field
## of view of [param fov_degrees]. Returns 0 for input it cannot use.
static func distance_to_fit(radius: float, fov_degrees: float, view_size: Vector2) -> float:
	var usable := is_finite(radius) and is_finite(fov_degrees) and view_size.is_finite()
	if not usable or radius <= 0.0 or fov_degrees <= 0.0 or fov_degrees >= 179.0:
		return 0.0
	if view_size.x <= 0.0 or view_size.y <= 0.0:
		return 0.0
	var half_vertical := deg_to_rad(fov_degrees) * 0.5
	var half_horizontal := atan(tan(half_vertical) * view_size.x / view_size.y)
	return radius / tan(minf(half_vertical, half_horizontal))


## Where a ray meets the ground plane, or [code]null[/code] when it points
## away from the ground or runs parallel to it.
func ground_point(ray_origin: Vector3, ray_direction: Vector3) -> Variant:
	if not (ray_origin.is_finite() and ray_direction.is_finite()):
		return null
	if absf(ray_direction.y) < 1e-6:
		return null
	var along := (_ground_height - ray_origin.y) / ray_direction.y
	if along < 0.0:
		return null
	return ray_origin + ray_direction * along
