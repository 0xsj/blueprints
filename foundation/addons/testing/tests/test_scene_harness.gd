extends TestCase


## A node that counts the time it is given, with an App child that takes
## launch arguments.
class Counter:
	extends Node
	var seconds := 0.0
	var was_ready := false

	func _ready() -> void:
		was_ready = true

	func _process(delta: float) -> void:
		seconds += delta


class FakeApp:
	extends Node
	var launch_arguments: Variant = null


func _scene() -> Counter:
	var scene := Counter.new()
	var app := FakeApp.new()
	app.name = "App"
	scene.add_child(app)
	return scene


func test_a_scene_added_is_ready_at_once() -> void:
	var scene := _scene()
	check(not scene.was_ready)
	SceneHarness.add(scene)
	check(scene.was_ready and scene.is_inside_tree())
	check_eq(scene.get_node("App").launch_arguments, SceneHarness.NO_SAVE, "saving is off")
	SceneHarness.close(scene)
	check(not is_instance_valid(scene))


func test_other_arguments_can_be_given() -> void:
	var scene := _scene()
	SceneHarness.add(scene, PackedStringArray(["--no-save", "--seed=5"]))
	check_eq(scene.get_node("App").launch_arguments, PackedStringArray(["--no-save", "--seed=5"]))
	SceneHarness.close(scene)


func test_time_moves_a_frame_at_a_time() -> void:
	var scene := _scene()
	SceneHarness.add(scene)
	SceneHarness.play([scene], 1.0)
	check_near(scene.seconds, 1.0, 1e-6)
	SceneHarness.play([scene], 0.25)
	check_near(scene.seconds, 1.3, 1e-6, "a part frame is a whole one")
	check_eq(SceneHarness.peek(scene, &"was_ready"), true)
	SceneHarness.close(scene)


func test_a_paused_node_is_given_no_time() -> void:
	var scene := _scene()
	SceneHarness.add(scene)
	scene.get_tree().paused = true
	SceneHarness.play([scene], 1.0)
	check_eq(scene.seconds, 0.0)
	SceneHarness.close(scene)
	check(not (Engine.get_main_loop() as SceneTree).paused, "closing leaves the tree running")


func test_a_missing_scene_is_no_scene() -> void:
	check(SceneHarness.open("res://no_such_scene.tscn") == null)


func test_physics_moves_on_while_a_test_waits() -> void:
	var body := RigidBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	body.add_child(shape)
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	SceneHarness.add(body)
	var ticks := Engine.physics_ticks_per_second
	await SceneHarness.simulate(1.0)
	# A second of falling from rest, in steps: a little more than 4.9 m.
	check_near(body.position.y, -4.98, 0.15, "it fell for a second")
	check_eq(Engine.physics_ticks_per_second, ticks, "and the engine is as it was")
	check_near(Engine.time_scale, 1.0, 1e-9)
	SceneHarness.close(body)
