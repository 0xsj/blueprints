class_name RunnerView
extends Node3D
## Draws a run: the runner stays at the origin and the track comes to meet
## them, so the camera never has to move far. Rows are kept by their index,
## so a row is built once and then only slid along. It shows what it is
## given; it decides nothing.

const _GROUND := Color("#7d8794")
const _STRIPE := Color("#e9edf2")
const _VERGE := Color("#6fae5c")
const _POST := Color("#4d5661")
const _LAMP := Color("#ffe9a8")
## Metres of track drawn ahead of the runner and behind them.
const _AHEAD := 90.0
const _BEHIND := 14.0
const _STRIPE_EVERY := 6.0
const _POST_EVERY := 18.0
## The roadside repeats after this many metres; each entry is a tree: how
## far from the edge of the track, how far along, and how tall.
const _SCENERY_EVERY := 48.0
const _TREES: Array[Vector3] = [
	Vector3(4.0, 3.0, 2.4),
	Vector3(9.5, 11.0, 3.4),
	Vector3(5.5, 21.0, 2.0),
	Vector3(14.0, 27.0, 3.8),
	Vector3(3.6, 35.0, 2.8),
	Vector3(8.0, 43.0, 2.2),
]
const _LEAF := Color("#3f8f4f")
const _TRUNK := Color("#6b4a34")
## A row this far behind the runner is no longer drawn: the camera sits
## behind them, and would look straight into it.
const _HIDE_BEHIND := 2.5
const _SPIN := 3.0
const _LEAN := 0.35
## How far the legs and arms swing, in radians, and how many strides there
## are to a metre run.
const _SWING := 0.9
const _STRIDES := 0.55

## When true nothing spins, bobs or leans, for reduced motion.
var still := false

## Row index to {"node": Node3D, "cells": Array of Node3D or null}.
var _rows: Dictionary = {}
var _lanes := 3
var _lane_width := 2.0
var _figure: Node3D
var _body: Node3D
var _shield: MeshInstance3D
var _stripes: Node3D
var _posts: Node3D
var _scenery: Node3D
var _row_parent: Node3D
var _effects: Node3D
var _time := 0.0
var _last_across := 0.0


func _ready() -> void:
	_stripes = Node3D.new()
	add_child(_stripes)
	_posts = Node3D.new()
	add_child(_posts)
	_scenery = Node3D.new()
	add_child(_scenery)
	_row_parent = Node3D.new()
	add_child(_row_parent)
	_effects = Node3D.new()
	add_child(_effects)
	_figure = RunnerFigures.runner()
	_body = _figure.get_node("Body")
	add_child(_figure)
	_shield = MeshInstance3D.new()
	var dome := SphereMesh.new()
	dome.radius = 1.05
	dome.height = 2.1
	dome.material = LookMaterials.translucent(Color(RunnerFigures.SHIELD, 0.3))
	_shield.mesh = dome
	_shield.position.y = 0.9
	_shield.visible = false
	_figure.add_child(_shield)


## Lays the ground for a run's track: how many lanes and how wide.
func show_track(content: RunnerDefinitions) -> void:
	_lanes = content.lanes
	_lane_width = content.lane_width
	for parent: Node3D in [_stripes, _posts, _scenery, _row_parent]:
		for child in parent.get_children():
			child.free()
	_rows.clear()
	var width := _lanes * _lane_width
	var length := _AHEAD + _BEHIND
	var middle := (_BEHIND - _AHEAD) / 2.0
	_add_slab(self, Vector3(width, 0.2, length), _GROUND, Vector3(0.0, -0.1, middle), "Ground")
	for side: float in [-1.0, 1.0]:
		var verge := Vector3(side * (width / 2.0 + 20.0), -0.14, middle)
		_add_slab(self, Vector3(40.0, 0.2, length), _VERGE, verge, "Verge%d" % int(side))
	for at in ceili(length / _STRIPE_EVERY) + 1:
		for line in range(1, _lanes):
			var x := (line - _lanes / 2.0) * _lane_width
			var stripe := Vector3(x, 0.01, -at * _STRIPE_EVERY)
			_add_slab(_stripes, Vector3(0.12, 0.02, _STRIPE_EVERY * 0.5), _STRIPE, stripe, "")
	for at in ceili(length / _POST_EVERY) + 1:
		for side: float in [-1.0, 1.0]:
			var x := side * (width / 2.0 + 1.2)
			var foot := Vector3(x, 1.6, -at * _POST_EVERY)
			_add_slab(_posts, Vector3(0.2, 3.2, 0.2), _POST, foot, "")
			_add_slab(_posts, Vector3(0.5, 0.3, 0.5), _LAMP, foot + Vector3(0.0, 1.7, 0.0), "")

	for repeat in ceili(length / _SCENERY_EVERY) + 1:
		for at in _TREES.size():
			var tree := _TREES[at]
			var side := 1.0 if at % 2 == 0 else -1.0
			var x := side * (width / 2.0 + tree.x)
			_add_tree(Vector3(x, 0.0, -(repeat * _SCENERY_EVERY + tree.y)), tree.z)


## Where the middle of a lane is across the track, in metres. Lanes between
## two whole ones are places between them.
func lane_x(lane: float) -> float:
	return (lane - (_lanes - 1) / 2.0) * _lane_width


## Shows the run as it is now.
func refresh(run: RunnerRun) -> void:
	var seen := {}
	for row in run.rows():
		var index: int = row["index"]
		seen[index] = true
		if not _rows.has(index):
			_rows[index] = _build_row(row)
		var held: Dictionary = _rows[index]
		var behind: float = run.distance - row["at"]
		(held["node"] as Node3D).position.z = behind
		(held["node"] as Node3D).visible = behind < _HIDE_BEHIND
		var cells: Array = row["cells"]
		for lane in cells.size():
			var piece: Node3D = held["cells"][lane]
			if piece != null and cells[lane] == RunnerDefinitions.Cell.EMPTY:
				piece.queue_free()
				held["cells"][lane] = null
	for index: int in _rows.keys():
		if not seen.has(index):
			(_rows[index]["node"] as Node3D).queue_free()
			_rows.erase(index)
	_stripes.position.z = fposmod(run.distance, _STRIPE_EVERY) + _BEHIND
	_posts.position.z = fposmod(run.distance, _POST_EVERY) + _BEHIND
	_scenery.position.z = fposmod(run.distance, _SCENERY_EVERY) + _BEHIND
	_pose(run)


## Stops everything in mid-movement where it now belongs, for a capture or
## a test that looks at one frame.
func settle() -> void:
	_figure.rotation.z = 0.0


## How many rows are drawn, and how many things stand on them.
func row_count() -> int:
	return _rows.size()


func piece_count() -> int:
	var total := 0
	for index: int in _rows:
		for piece: Node3D in _rows[index]["cells"]:
			total += 1 if piece != null else 0
	return total


## Where the runner is in the world, for effects and the camera.
func runner_position() -> Vector3:
	return _figure.position


## A burst where something was picked up or broken, in the runner's lane
## or another one.
func burst(lane: int, color: Color) -> void:
	if still:
		return
	var particles := LookEffects.burst(color, 0.6, 1.5)
	particles.position = Vector3(lane_x(lane), 0.9, -0.4)
	_effects.add_child(particles)
	particles.emitting = true


func _process(delta: float) -> void:
	if still:
		return
	_time += delta
	for index: int in _rows:
		var cells: Array = _rows[index]["cells"]
		for piece: Node3D in cells:
			if piece != null and piece.has_meta(&"spins"):
				piece.rotation.y = _time * _SPIN


## Sets the limbs: [param legs] and [param arms] are how far the left leg
## and the left arm are swung forward, the right ones the other way, and
## [param tuck] bends both legs up under a jump.
func _swing(legs: float, arms: float, tuck: float) -> void:
	(_body.get_node("LegL") as Node3D).rotation.x = legs - tuck
	(_body.get_node("LegR") as Node3D).rotation.x = -legs - tuck
	(_body.get_node("ArmL") as Node3D).rotation.x = arms
	(_body.get_node("ArmR") as Node3D).rotation.x = -arms


func _pose(run: RunnerRun) -> void:
	_figure.position = Vector3(lane_x(run.across), run.height(), 0.0)
	# A slide lies back along the ground, feet first.
	_body.rotation.x = 1.25 if run.is_sliding() else 0.0
	_body.position = Vector3(0.0, 0.3, 0.2) if run.is_sliding() else Vector3.ZERO
	var stride := 0.0 if still or run.tick == 0 else sin(run.distance * _STRIDES * TAU)
	if run.is_sliding():
		_swing(0.0, -2.6, 0.0)
	elif run.is_airborne():
		_swing(0.3, -2.4, 0.9)
	else:
		_swing(stride * _SWING, -stride * _SWING, 0.0)
	_shield.visible = run.shield_seconds() > 0.0
	var drift := run.across - _last_across
	_last_across = run.across
	_figure.rotation.z = 0.0 if still else clampf(-drift * 4.0, -_LEAN, _LEAN)
	if not still and not run.is_airborne() and not run.is_sliding() and not run.is_over:
		_figure.position.y += absf(sin(run.distance * 1.6)) * 0.08


func _build_row(row: Dictionary) -> Dictionary:
	var node := Node3D.new()
	_row_parent.add_child(node)
	var pieces: Array = []
	var cells: Array = row["cells"]
	for lane in cells.size():
		var piece := RunnerFigures.build(cells[lane], _lane_width)
		if piece != null:
			piece.position.x = lane_x(lane)
			if cells[lane] >= RunnerDefinitions.Cell.COIN:
				piece.set_meta(&"spins", true)
			node.add_child(piece)
		pieces.append(piece)
	return {"node": node, "cells": pieces}


func _add_tree(at: Vector3, height: float) -> void:
	_add_slab(
		_scenery, Vector3(0.3, height * 0.4, 0.3), _TRUNK, at + Vector3(0, height * 0.2, 0), ""
	)
	var leaves := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = height * 0.36
	cone.height = height * 0.8
	cone.radial_segments = 7
	cone.rings = 1
	cone.material = LookMaterials.flat(_LEAF)
	leaves.mesh = cone
	leaves.position = at + Vector3(0.0, height * 0.7, 0.0)
	_scenery.add_child(leaves)


static func _add_slab(
	parent: Node3D, size: Vector3, color: Color, at: Vector3, slab_name: String
) -> void:
	var instance := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	shape.material = LookMaterials.flat(color)
	instance.mesh = shape
	instance.position = at
	if not slab_name.is_empty():
		var old := parent.get_node_or_null(slab_name)
		if old != null:
			old.free()
		instance.name = slab_name
	parent.add_child(instance)
