class_name ThumbnailStudio
extends Node
## Takes pictures of 3D models for use as icons, so a button can show the
## thing it stands for. Each model is drawn once, in its own small viewport,
## and the picture is kept. The contract is contracts/behavior/look.md.

## Width and height of every picture, in pixels.
@export var picture_size: int = 192

var _views: Dictionary = {}


## The picture for [param key]. The first call for a key takes [param model]
## and draws it; later calls return the same picture and free the model they
## were given. The picture has a transparent background.
func picture(key: StringName, model: Node3D) -> Texture2D:
	if _views.has(key):
		model.free()
		return (_views[key] as SubViewport).get_texture()
	var view := SubViewport.new()
	view.size = Vector2i(picture_size, picture_size)
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(view)
	view.add_child(model)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -40.0, 0.0)
	sun.light_energy = 0.95
	view.add_child(sun)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#dfeeff")
	environment.ambient_light_energy = 0.5
	var world := WorldEnvironment.new()
	world.environment = environment
	view.add_child(world)

	var bounds := bounds_of(model)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = maxf(bounds.size.length(), 0.1) * 0.92
	view.add_child(camera)
	var centre := bounds.get_center()
	camera.look_at_from_position(centre + Vector3(1.0, 0.9, 1.4).normalized() * 10.0, centre)
	_views[key] = view
	return view.get_texture()


## The box that contains every mesh in a model, in the model's own space.
static func bounds_of(model: Node3D) -> AABB:
	var found := {"box": AABB(), "any": false}
	_grow(model, Transform3D.IDENTITY, found)
	return found["box"]


static func _grow(node: Node, parent: Transform3D, found: Dictionary) -> void:
	var here := parent
	if node is Node3D:
		here = parent * (node as Node3D).transform
	if node is MeshInstance3D and node.mesh != null:
		var box: AABB = here * node.mesh.get_aabb()
		found["box"] = (found["box"] as AABB).merge(box) if found["any"] else box
		found["any"] = true
	for child in node.get_children():
		_grow(child, here, found)
