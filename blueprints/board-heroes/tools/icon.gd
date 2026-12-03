extends RefCounted
## What this project's app icon shows, for `make icon`: the models,
## arranged, and the colours behind them. See addons/testing/make_icon.gd.

const TOP := Color("#a8d672")
const BOTTOM := Color("#4f9a4a")
const FROM := Vector3(0.7, 0.6, 1.4)
const _MODEL := "res://art/models/%s.glb"


static func subject() -> Node3D:
	var scene := Node3D.new()
	_add(scene, "piece_guardian", Vector3.ZERO, 0.0, 1.0, Color("#e2574c"))
	_add(scene, "die", Vector3(0.24, 0.1, 0.16), 25.0, 0.62)
	return scene


static func _add(
	scene: Node3D, model_name: String, at: Vector3, turn := 0.0, size := 1.0, tint: Variant = null
) -> void:
	var model := LookModels.instantiate(_MODEL % model_name)
	if model == null:
		return
	model.position = at
	model.rotation_degrees.y = turn
	model.scale = Vector3.ONE * size
	if tint is Color:
		LookModels.repaint(model, tint)
	scene.add_child(model)
