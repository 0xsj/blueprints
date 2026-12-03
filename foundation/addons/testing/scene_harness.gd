class_name SceneHarness
extends RefCounted
## Puts a real scene in the tree from a headless test and moves time on by
## hand, so a test can play a game through the same signals its HUD and
## camera send. Nothing is drawn and no time really passes. The contract is
## contracts/behavior/testing.md.

## One simulated frame, in seconds. Short enough that a simulation clock
## takes all of it.
const FRAME := 0.1
## The arguments a scene is opened with unless others are given: nothing is
## loaded from or written to the player's saves.
## How many times faster than play [method simulate] runs physics.
const SIMULATE_SPEED := 30
const NO_SAVE: PackedStringArray = ["--no-save"]


## Instantiates the scene at [param path], gives [param arguments] to its
## App node if it has one that takes launch arguments, and adds it to the
## tree, where it becomes ready at once. Returns null when there is no scene
## at the path.
static func open(path: String, arguments: PackedStringArray = NO_SAVE) -> Node:
	if not ResourceLoader.exists(path, "PackedScene"):
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	return add(packed.instantiate(), arguments)


## Adds a scene made in code to the tree, as [method open] does.
static func add(scene: Node, arguments: PackedStringArray = NO_SAVE) -> Node:
	var app := scene.get_node_or_null("App")
	if app != null and "launch_arguments" in app:
		app.set("launch_arguments", arguments)
	_tree().root.add_child(scene)
	return scene


## Removes a scene and leaves the tree as a later test expects it: running,
## and drawn at the size it was designed at.
static func close(scene: Node) -> void:
	if is_instance_valid(scene):
		scene.free()
	_tree().paused = false
	_tree().root.content_scale_factor = 1.0


## Moves time on by [param seconds] for these nodes, a frame at a time, by
## calling each one's _process in the order given. A node the tree has
## paused is skipped, as the engine would skip it.
static func play(nodes: Array, seconds: float) -> void:
	var frames := ceili(seconds / FRAME - 0.0001)
	for frame in frames:
		for node: Node in nodes:
			if is_instance_valid(node) and node.can_process() and node.has_method("_process"):
				node.call("_process", FRAME)


## Lets the engine's own physics run for [param seconds] of its time, and
## returns when it has: a test that throws a body waits on this with
## [code]await[/code]. The physics takes the same sixtieth of a second a
## step as in play, only [param speed] times as many of them a second, so a
## test does not sit through the time it simulates.
static func simulate(seconds: float, speed: int = SIMULATE_SPEED) -> void:
	var tree := _tree()
	var ticks := Engine.physics_ticks_per_second
	var scale := Engine.time_scale
	var most := Engine.max_physics_steps_per_frame
	Engine.physics_ticks_per_second = ticks * speed
	Engine.time_scale = scale * speed
	Engine.max_physics_steps_per_frame = maxi(most, speed)
	# The signal comes at the start of a step, so one more is waited for
	# than there are steps to take.
	for step in ceili(seconds * ticks - 0.0001) + 1:
		await tree.physics_frame
	Engine.physics_ticks_per_second = ticks
	Engine.time_scale = scale
	Engine.max_physics_steps_per_frame = most


## A member of a node that its script keeps to itself, for a test to look at.
static func peek(node: Object, member: StringName) -> Variant:
	return node.get(member)


static func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree
