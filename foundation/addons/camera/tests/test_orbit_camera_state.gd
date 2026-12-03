extends TestCase

const HEIGHT := 1000.0
const FOV := 40.0


func _state() -> OrbitCameraState:
	var state := OrbitCameraState.new()
	state.set_bounds(Rect2(0.0, 0.0, 20.0, 10.0))
	state.set_distance_limits(5.0, 40.0)
	state.set_pitch_limits(deg_to_rad(30.0), deg_to_rad(70.0))
	state.look_at_ground(Vector2(10.0, 5.0))
	state.set_angles(0.0, deg_to_rad(50.0))
	state.set_distance(20.0)
	return state


func test_focus_is_clamped_to_bounds() -> void:
	var state := _state()
	state.look_at_ground(Vector2(-100.0, 100.0))
	check_near(state.focus.x, 0.0)
	check_near(state.focus.z, 10.0)
	state.look_at_ground(Vector2(NAN, 3.0))
	check_near(state.focus.x, 0.0, 1e-9, "non-finite point is ignored")


func test_focus_stays_on_ground_height() -> void:
	var state := OrbitCameraState.new()
	state.set_bounds(Rect2(0.0, 0.0, 4.0, 4.0), 1.5)
	state.look_at_ground(Vector2(2.0, 2.0))
	check_near(state.focus.y, 1.5)


func test_distance_is_clamped() -> void:
	var state := _state()
	state.set_distance(1.0)
	check_near(state.distance, 5.0)
	state.set_distance(1000.0)
	check_near(state.distance, 40.0)
	state.set_distance(INF)
	check_near(state.distance, 40.0, 1e-9, "non-finite distance is ignored")


func test_zoom_multiplies_magnification() -> void:
	var state := _state()
	state.zoom_by(2.0)
	check_near(state.distance, 10.0)
	state.zoom_by(0.5)
	check_near(state.distance, 20.0)
	state.zoom_by(0.0)
	state.zoom_by(-3.0)
	state.zoom_by(NAN)
	check_near(state.distance, 20.0, 1e-9, "invalid factors are ignored")


func test_pitch_is_clamped_and_yaw_wraps() -> void:
	var state := _state()
	state.orbit_by(0.0, 10.0)
	check_near(state.pitch, deg_to_rad(70.0))
	state.orbit_by(0.0, -10.0)
	check_near(state.pitch, deg_to_rad(30.0))
	state.set_angles(0.0, deg_to_rad(50.0))
	state.orbit_by(TAU + 0.25, 0.0)
	check_near(state.yaw, 0.25, 1e-9)
	check(state.yaw >= -PI and state.yaw <= PI, "yaw stays in range")


func test_limits_given_backwards_are_swapped() -> void:
	var state := _state()
	state.set_distance_limits(40.0, 5.0)
	state.set_distance(1.0)
	check_near(state.distance, 5.0)


func test_invalid_limits_are_ignored() -> void:
	var state := _state()
	state.set_distance_limits(-1.0, 10.0)
	state.set_bounds(Rect2(0.0, 0.0, -5.0, 5.0))
	state.set_distance(1.0)
	check_near(state.distance, 5.0)
	state.look_at_ground(Vector2(19.0, 9.0))
	check_near(state.focus.x, 19.0)


func test_camera_looks_at_focus_from_distance() -> void:
	var state := _state()
	var placed := state.camera_transform()
	check_near(placed.origin.distance_to(state.focus), 20.0, 1e-5)
	var forward := -placed.basis.z
	var to_focus := (state.focus - placed.origin).normalized()
	check_near(forward.dot(to_focus), 1.0, 1e-5, "camera faces the focus")
	check(placed.origin.y > state.focus.y, "camera is above the ground")
	check_near(placed.origin.x, state.focus.x, 1e-5, "yaw 0 looks along -z")
	check(placed.origin.z > state.focus.z, "yaw 0 sits on +z")


func test_dragging_right_moves_focus_left() -> void:
	var state := _state()
	state.pan_by_screen(Vector2(100.0, 0.0), HEIGHT, FOV)
	check(state.focus.x < 10.0, "focus moved toward -x")
	check_near(state.focus.z, 5.0, 1e-6)


func test_dragging_down_moves_focus_away() -> void:
	var state := _state()
	state.pan_by_screen(Vector2(0.0, 100.0), HEIGHT, FOV)
	check(state.focus.z < 5.0, "focus moved toward -z, away from the camera")
	check_near(state.focus.x, 10.0, 1e-6)


func test_pan_follows_the_finger() -> void:
	# A horizontal drag of the full view height moves the focus by the visible
	# height at the focus distance.
	var state := _state()
	state.set_bounds(Rect2(-1000.0, -1000.0, 2000.0, 2000.0))
	state.look_at_ground(Vector2.ZERO)
	state.pan_by_screen(Vector2(-HEIGHT, 0.0), HEIGHT, FOV)
	check_near(state.focus.x, 2.0 * 20.0 * tan(deg_to_rad(FOV) * 0.5), 1e-5)


func test_pan_respects_yaw() -> void:
	var state := _state()
	state.set_angles(PI * 0.5, deg_to_rad(50.0))
	state.pan_by_screen(Vector2(100.0, 0.0), HEIGHT, FOV)
	check(state.focus.z > 5.0, "at yaw 90° screen-right is -z, so the focus moves +z")
	check_near(state.focus.x, 10.0, 1e-6)


func test_pan_ignores_invalid_input() -> void:
	var state := _state()
	state.pan_by_screen(Vector2(NAN, 0.0), HEIGHT, FOV)
	state.pan_by_screen(Vector2(50.0, 0.0), 0.0, FOV)
	state.pan_by_screen(Vector2(50.0, 0.0), HEIGHT, 0.0)
	check_near(state.focus.x, 10.0)
	check_near(state.focus.z, 5.0)


func test_ground_point() -> void:
	var state := _state()
	var hit: Variant = state.ground_point(Vector3(1.0, 10.0, 2.0), Vector3(0.0, -1.0, 0.0))
	check(hit is Vector3, "a downward ray hits the ground")
	if hit is Vector3:
		check_near(hit.x, 1.0)
		check_near(hit.y, 0.0)
		check_near(hit.z, 2.0)
	check_eq(state.ground_point(Vector3(0.0, 10.0, 0.0), Vector3(0.0, 1.0, 0.0)), null)
	check_eq(state.ground_point(Vector3(0.0, 10.0, 0.0), Vector3(1.0, 0.0, 0.0)), null)


func test_ground_point_under_screen_centre_is_focus() -> void:
	var state := _state()
	var placed := state.camera_transform()
	var hit: Variant = state.ground_point(placed.origin, -placed.basis.z)
	check(hit is Vector3, "the view direction hits the ground")
	if hit is Vector3:
		check_near(hit.distance_to(state.focus), 0.0, 1e-4)


func test_distance_to_fit_uses_the_narrower_side() -> void:
	# A square view fits a circle of radius r at r / tan(fov / 2).
	var square := OrbitCameraState.distance_to_fit(5.0, 40.0, Vector2(800, 800))
	check_near(square, 5.0 / tan(deg_to_rad(20.0)), 1e-5)
	# A tall view is narrower sideways, so the camera must be further back.
	var tall := OrbitCameraState.distance_to_fit(5.0, 40.0, Vector2(720, 1280))
	check(tall > square, "portrait needs more distance")
	# A wide view is limited by its height, exactly as the square one is.
	var wide := OrbitCameraState.distance_to_fit(5.0, 40.0, Vector2(1280, 720))
	check_near(wide, square, 1e-5)
	check_near(OrbitCameraState.distance_to_fit(10.0, 40.0, Vector2(800, 800)), square * 2.0, 1e-5)


func test_distance_to_fit_refuses_unusable_input() -> void:
	check_near(OrbitCameraState.distance_to_fit(0.0, 40.0, Vector2(800, 800)), 0.0)
	check_near(OrbitCameraState.distance_to_fit(-1.0, 40.0, Vector2(800, 800)), 0.0)
	check_near(OrbitCameraState.distance_to_fit(5.0, 0.0, Vector2(800, 800)), 0.0)
	check_near(OrbitCameraState.distance_to_fit(5.0, 179.5, Vector2(800, 800)), 0.0)
	check_near(OrbitCameraState.distance_to_fit(5.0, 40.0, Vector2(0, 800)), 0.0)
	check_near(OrbitCameraState.distance_to_fit(NAN, 40.0, Vector2(800, 800)), 0.0)
