class_name OrbitCameraRig
extends Node3D
## A touch and mouse controlled camera that orbits a point on the ground.
##
## One finger drags the ground, two fingers pinch to zoom and twist to turn.
## With a mouse: left drag pans, right or middle drag turns, the wheel zooms.
## A press released without moving is reported through [signal tapped]. Input
## is read in _unhandled_input, so touches on UI controls never move the
## camera. The contract is contracts/behavior/camera.md.

## A press that ended where it began, in viewport coordinates.
signal tapped(screen_position: Vector2)

const _ORBIT_RADIANS_PER_PIXEL := 0.006
const _WHEEL_ZOOM := 1.12

## Vertical field of view in degrees.
@export_range(10.0, 90.0) var fov: float = 40.0
## How quickly the camera catches up with its target; 0 moves instantly.
@export_range(0.0, 40.0) var smoothing: float = 14.0
## How far a press may move, in viewport pixels, and still count as a tap.
@export_range(1.0, 64.0) var tap_slop: float = 18.0

@export_group("Framing")
## How much of the longer side of a framed subject is fitted to the screen:
## 0.5 fits it exactly, more leaves room around it.
@export_range(0.3, 1.5) var fill: float = 0.56
## The closest the player can zoom in, in metres.
@export_range(1.0, 50.0) var nearest: float = 6.0
## How far the player can zoom out, as a multiple of the framed distance.
@export_range(1.0, 5.0) var zoom_out: float = 1.6
## The lowest and highest the camera can tilt, in degrees above the horizon.
@export_range(5.0, 89.0) var lowest_pitch: float = 28.0
@export_range(5.0, 89.0) var highest_pitch: float = 78.0

var state := OrbitCameraState.new()
var camera: Camera3D

var _touches: Dictionary = {}
var _tap_possible := false
var _tap_start := Vector2.ZERO
var _mouse_panning := false
var _mouse_orbiting := false


func _ready() -> void:
	camera = Camera3D.new()
	camera.top_level = true
	camera.fov = fov
	camera.current = true
	add_child(camera)
	snap()


func _process(delta: float) -> void:
	var target := state.camera_transform()
	if smoothing <= 0.0:
		camera.global_transform = target
		return
	var weight := 1.0 - exp(-smoothing * delta)
	camera.global_transform = camera.global_transform.interpolate_with(target, weight)


## Moves the camera to its target immediately.
func snap() -> void:
	if camera != null:
		camera.fov = fov
		camera.global_transform = state.camera_transform()


## Points the camera at [param subject] so that it fills the screen, and lets
## the player roam over [param bounds]. Both are ground rectangles (x and z);
## [param ground_height] is the height they lie at. Angles are in degrees.
## The player can zoom in to [member nearest] and out to [member zoom_out]
## times the starting distance.
func frame(bounds: Rect2, subject: Rect2, ground_height: float, yaw: float, pitch: float) -> void:
	var radius := maxf(subject.size.x, subject.size.y) * fill
	var fit := OrbitCameraState.distance_to_fit(radius, fov, get_viewport().get_visible_rect().size)
	if fit <= 0.0:
		fit = nearest * 2.0
	state.set_bounds(bounds, ground_height)
	state.set_distance_limits(minf(nearest, fit), fit * maxf(zoom_out, 1.0))
	state.set_pitch_limits(deg_to_rad(lowest_pitch), deg_to_rad(highest_pitch))
	state.look_at_ground(subject.get_center())
	state.set_angles(deg_to_rad(yaw), deg_to_rad(pitch))
	state.set_distance(fit)
	snap()


## The ground position under a viewport point, or [code]null[/code] when that
## point does not look at the ground.
func screen_to_ground(screen_position: Vector2) -> Variant:
	if camera == null:
		return null
	return state.ground_point(
		camera.project_ray_origin(screen_position), camera.project_ray_normal(screen_position)
	)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_on_touch(event)
	elif event is InputEventScreenDrag:
		_on_drag(event)
	elif event is InputEventMagnifyGesture:
		state.zoom_by(event.factor)
	elif event is InputEventPanGesture:
		state.pan_by_screen(-event.delta * 8.0, _screen_height(), fov)
	elif event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		# Mouse events synthesised from touches are skipped; the touch already
		# did the work.
		if event is InputEventMouseButton:
			_on_mouse_button(event)
		elif event is InputEventMouseMotion:
			_on_mouse_motion(event)


func _on_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		_touches[event.index] = event.position
		_tap_possible = _touches.size() == 1
		_tap_start = event.position
		return
	var was_tap := (
		_tap_possible
		and _touches.size() == 1
		and _touches.has(event.index)
		and event.position.distance_to(_tap_start) <= tap_slop
	)
	_touches.erase(event.index)
	_tap_possible = false
	if was_tap:
		tapped.emit(event.position)


func _on_drag(event: InputEventScreenDrag) -> void:
	if not _touches.has(event.index):
		return
	var previous: Vector2 = _touches[event.index]
	_touches[event.index] = event.position
	if _touches.size() == 1:
		if _tap_possible and event.position.distance_to(_tap_start) <= tap_slop:
			return
		_tap_possible = false
		state.pan_by_screen(event.position - previous, _screen_height(), fov)
		return
	if _touches.size() != 2:
		return
	var other := _other_touch(event.index)
	var before := previous - other
	var after := event.position - other
	if before.length() < 1.0 or after.length() < 1.0:
		return
	state.zoom_by(after.length() / before.length())
	state.orbit_by(-before.angle_to(after), 0.0)
	# The midpoint moves half as far as the finger that moved.
	state.pan_by_screen((event.position - previous) * 0.5, _screen_height(), fov)


func _on_mouse_button(event: InputEventMouseButton) -> void:
	match event.button_index:
		MOUSE_BUTTON_LEFT:
			_mouse_panning = event.pressed
			if event.pressed:
				_tap_possible = true
				_tap_start = event.position
			else:
				var was_tap := _tap_possible and event.position.distance_to(_tap_start) <= tap_slop
				_tap_possible = false
				if was_tap:
					tapped.emit(event.position)
		MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
			_mouse_orbiting = event.pressed
		MOUSE_BUTTON_WHEEL_UP:
			if event.pressed:
				state.zoom_by(_WHEEL_ZOOM)
		MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				state.zoom_by(1.0 / _WHEEL_ZOOM)


func _on_mouse_motion(event: InputEventMouseMotion) -> void:
	if _mouse_orbiting:
		state.orbit_by(
			-event.relative.x * _ORBIT_RADIANS_PER_PIXEL,
			event.relative.y * _ORBIT_RADIANS_PER_PIXEL
		)
	elif _mouse_panning:
		if _tap_possible and event.position.distance_to(_tap_start) <= tap_slop:
			return
		_tap_possible = false
		state.pan_by_screen(event.relative, _screen_height(), fov)


func _other_touch(index: int) -> Vector2:
	for key: int in _touches:
		if key != index:
			return _touches[key]
	return Vector2.ZERO


func _screen_height() -> float:
	return get_viewport().get_visible_rect().size.y
