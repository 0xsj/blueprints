extends Node3D
## Catalog screen for the look addon: a few shapes under each lighting preset
## and each quality tier.

var _lighting: LightingRig
var _status: Label
var _tier := Quality.detect()


func _ready() -> void:
	_lighting = LightingRig.new()
	add_child(_lighting)

	var rig := OrbitCameraRig.new()
	add_child(rig)
	rig.state.set_bounds(Rect2(-6.0, -6.0, 12.0, 12.0))
	rig.state.set_distance_limits(6.0, 40.0)
	rig.state.set_distance(20.0)
	rig.snap()

	_add_shape(_box(Vector3(14.0, 0.4, 14.0)), Color("#86c06c"), Vector3(0.0, -0.2, 0.0))
	_add_shape(_box(Vector3(2.0, 2.0, 2.0)), Color("#c8553d"), Vector3(-3.0, 1.0, 0.0))
	_add_shape(_box(Vector3(1.2, 4.0, 1.2)), Color("#f2e8d5"), Vector3(0.0, 2.0, -2.5))
	var ball := SphereMesh.new()
	ball.radius = 1.2
	ball.height = 2.4
	_add_shape(ball, Color("#3d7ea6"), Vector3(3.0, 1.2, 1.0))
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.0
	cone.height = 2.6
	_add_shape(cone, Color("#3f7d4e"), Vector3(0.5, 1.3, 3.0))

	var layer := CanvasLayer.new()
	add_child(layer)
	var column := VBoxContainer.new()
	column.theme = UiTheme.build(20)
	column.position = Vector2(16, 16)
	layer.add_child(column)
	_status = Label.new()
	_status.add_theme_color_override("font_color", Color("#1f2a33"))
	column.add_child(_status)
	var presets := HBoxContainer.new()
	column.add_child(presets)
	for preset_name: StringName in LightingRig.PRESETS:
		_button(presets, String(preset_name).capitalize(), _use_preset.bind(preset_name))
	var tiers := HBoxContainer.new()
	column.add_child(tiers)
	for tier: Quality.Tier in Quality.Tier.values():
		_button(tiers, Quality.tier_name(tier).capitalize(), _use_tier.bind(tier))
	_button(tiers, "Back", _leave)
	_use_tier(_tier)


func _use_preset(preset_name: StringName) -> void:
	_lighting.apply(preset_name)
	_show()


func _use_tier(tier: Quality.Tier) -> void:
	_tier = tier
	Quality.apply(tier, get_viewport(), _lighting)
	_show()


func _leave() -> void:
	# Leave the rest of the catalog as this device would start it.
	Quality.apply(Quality.detect(), get_viewport())
	get_tree().change_scene_to_file("res://main.tscn")


func _show() -> void:
	var chosen := Quality.settings_for(_tier)
	_status.text = (
		"%s on %s\nPreset %s, tier %s: scale %.1f, shadows %s, cap %d fps, %d materials"
		% [
			Quality.tier_name(Quality.detect()).capitalize(),
			RenderingServer.get_video_adapter_name(),
			_lighting.preset,
			Quality.tier_name(_tier),
			chosen["scale"],
			"on" if chosen["shadows"] else "off",
			chosen["max_fps"],
			LookMaterials.count(),
		]
	)


func _add_shape(mesh: Mesh, color: Color, at: Vector3) -> void:
	var shape := MeshInstance3D.new()
	shape.mesh = mesh
	shape.material_override = LookMaterials.flat(color)
	shape.position = at
	add_child(shape)


func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _button(parent: Control, text: String, action: Callable) -> void:
	var button := UiTheme.button(text, 110)
	button.custom_minimum_size.y = 52
	button.pressed.connect(action)
	parent.add_child(button)
