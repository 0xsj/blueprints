extends RefCounted
## What this project's app icon shows, for `make icon`: the models,
## arranged, and the colours behind them. See addons/testing/make_icon.gd.

const TOP := Color("#5b5f86")
const BOTTOM := Color("#1c1e33")
const FROM := Vector3(0.5, 0.4, 1.4)
const _MODEL := "res://art/models/%s.glb"


static func subject() -> Node3D:
	var scene := Node3D.new()
	_add(scene, "templar", Vector3.ZERO, 15.0, 1.0, Color("#4a90d9"))
	_add(scene, "torch", Vector3(-0.3, 0.0, -0.15), 0.0, 0.62)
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
