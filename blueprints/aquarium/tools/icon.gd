extends RefCounted
## What this project's app icon shows, for `make icon`: the models,
## arranged, and the colours behind them. See addons/testing/make_icon.gd.

const TOP := Color("#4fc3dc")
const BOTTOM := Color("#1b5f8c")
const FROM := Vector3(1.4, 0.25, 0.6)
const _MODEL := "res://art/models/%s.glb"


static func subject() -> Node3D:
	var scene := Node3D.new()
	_add(scene, "clownfish", Vector3(0.0, 0.12, 0.0), 0.0, 1.0, Color("#f26b3a"))
	_add(scene, "coral", Vector3(-0.2, -0.3, -0.12), 0.0, 0.6)
	_add(scene, "plant", Vector3(-0.2, -0.3, 0.2), 0.0, 0.5)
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
