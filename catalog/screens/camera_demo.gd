extends Node3D
## Catalog screen for the camera addon: a checkered ground with a few posts to
## orbit around. Tapping the ground moves the marker and shows the position.

const _SIZE := 16

var _rig: OrbitCameraRig
var _marker: MeshInstance3D
var _label: Label


func _ready() -> void:
	_add_ground()
	_add_light()

	_rig = OrbitCameraRig.new()
	add_child(_rig)
	_rig.state.set_bounds(Rect2(0.0, 0.0, _SIZE, _SIZE))
	_rig.state.set_distance_limits(6.0, 60.0)
	_rig.state.look_at_ground(Vector2(_SIZE, _SIZE) * 0.5)
	_rig.state.set_distance(34.0)
	_rig.snap()
	_rig.tapped.connect(_on_tapped)

	var marker_mesh := CylinderMesh.new()
	marker_mesh.top_radius = 0.0
	marker_mesh.bottom_radius = 0.3
	marker_mesh.height = 0.9
	_marker = MeshInstance3D.new()
	_marker.mesh = marker_mesh
	_marker.material_override = _material(Color("#e2574c"))
	_marker.position = Vector3(_SIZE * 0.5, 0.45, _SIZE * 0.5)
	add_child(_marker)

	var layer := CanvasLayer.new()
	add_child(layer)
	var column := VBoxContainer.new()
	column.position = Vector2(24, 24)
	layer.add_child(column)
	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size = Vector2(160, 72)
	back.pressed.connect(get_tree().change_scene_to_file.bind("res://main.tscn"))
	column.add_child(back)
	_label = Label.new()
	_label.add_theme_color_override("font_color", Color("#1f2a33"))
	_label.text = "Drag to pan, pinch or scroll to zoom,\ntwist or right-drag to turn, tap the ground."
	column.add_child(_label)


func _on_tapped(screen_position: Vector2) -> void:
	var ground: Variant = _rig.screen_to_ground(screen_position)
	if ground is Vector3:
		_marker.position = Vector3(ground.x, 0.45, ground.z)
		_label.text = "Tapped ground at (%.1f, %.1f)" % [ground.x, ground.z]


func _add_ground() -> void:
	var tiles := MultiMesh.new()
	tiles.transform_format = MultiMesh.TRANSFORM_3D
	tiles.use_colors = true
	var tile := BoxMesh.new()
	tile.size = Vector3(1.0, 0.2, 1.0)
	tiles.mesh = tile
	tiles.instance_count = _SIZE * _SIZE
	for y in _SIZE:
		for x in _SIZE:
			var index := y * _SIZE + x
			var origin := Vector3(x + 0.5, -0.1, y + 0.5)
			tiles.set_instance_transform(index, Transform3D(Basis.IDENTITY, origin))
			var light := (x + y) % 2 == 0
			tiles.set_instance_color(index, Color("#cfd8dc") if light else Color("#b0bec5"))
	var ground := MultiMeshInstance3D.new()
	ground.multimesh = tiles
	var material := _material(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	ground.material_override = material
	add_child(ground)

	for corner: Vector2 in [Vector2(2, 2), Vector2(13, 3), Vector2(4, 12), Vector2(12, 12)]:
		var post_mesh := BoxMesh.new()
		post_mesh.size = Vector3(0.8, 2.0, 0.8)
		var post := MeshInstance3D.new()
		post.mesh = post_mesh
		post.material_override = _material(Color("#5c7cfa"))
		post.position = Vector3(corner.x + 0.5, 1.0, corner.y + 0.5)
		add_child(post)


func _add_light() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, -35.0, 0.0)
	sun.light_energy = 0.8
	sun.shadow_enabled = true
	add_child(sun)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#e8eef2")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.35
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	return material
