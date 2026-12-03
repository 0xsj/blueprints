class_name LookModels
extends RefCounted
## Helpers for imported 3D models: loading them, giving them the matte look,
## recolouring them for previews, and preparing them to be drawn in crowds.
## The contract is contracts/behavior/look.md.

## Model surfaces in this colour are meant to be repainted: a piece with its
## player's colour, a creature with its species'. The scripts that build the
## models use the same value, pure magenta.
const TINT := Color(1.0, 0.0, 1.0)
const _TINT_TOLERANCE := 0.02


## A fresh copy of the model at [param path], with matte materials, or null
## when there is no model there.
static func instantiate(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var model := packed.instantiate() as Node3D
	if model != null:
		make_matte(model)
	return model


## A fresh copy of the first model that exists among [param paths], or null
## when none does. For something drawn with its own model when it has one
## and a plain one otherwise.
static func instantiate_first(paths: Array) -> Node3D:
	for path: String in paths:
		var model := instantiate(path)
		if model != null:
			return model
	return null


## Gives every surface a model has in the TINT colour this colour instead.
## The model's own materials are left alone, so it can be repainted again.
## Returns how many surfaces were painted.
static func repaint(node: Node, color: Color) -> int:
	var painted := 0
	if node is MeshInstance3D and node.mesh != null:
		for surface in node.mesh.get_surface_count():
			var original := node.mesh.surface_get_material(surface) as BaseMaterial3D
			if original != null and is_tint(original.albedo_color):
				node.set_surface_override_material(surface, LookMaterials.flat(color))
				painted += 1
	for child in node.get_children():
		painted += repaint(child, color)
	return painted


## True when a colour is the TINT colour, allowing for what an export and an
## import do to it.
static func is_tint(color: Color) -> bool:
	return (
		absf(color.r - TINT.r) < _TINT_TOLERANCE
		and absf(color.g - TINT.g) < _TINT_TOLERANCE
		and absf(color.b - TINT.b) < _TINT_TOLERANCE
	)


## True when a model has at least one surface to repaint.
static func has_tint(node: Node) -> bool:
	if node is MeshInstance3D and node.mesh != null:
		for surface in node.mesh.get_surface_count():
			var material := node.mesh.surface_get_material(surface) as BaseMaterial3D
			if material != null and is_tint(material.albedo_color):
				return true
	for child in node.get_children():
		if has_tint(child):
			return true
	return false


## The first mesh found in a model, or null.
static func first_mesh(node: Node) -> Mesh:
	if node is MeshInstance3D and node.mesh != null:
		return node.mesh
	for child in node.get_children():
		var found := first_mesh(child)
		if found != null:
			return found
	return null


## Replaces every surface's material with the shared flat one of the same
## colour, so imported models match everything else and share materials.
static func make_matte(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null:
		for surface in node.mesh.get_surface_count():
			var original := node.mesh.surface_get_material(surface) as BaseMaterial3D
			if original != null:
				node.set_surface_override_material(
					surface, LookMaterials.flat(original.albedo_color)
				)
	for child in node.get_children():
		make_matte(child)


## Draws every mesh in a model with one material, optionally without
## shadows. For placement previews and highlights.
static func override_materials(node: Node, material: Material, cast_shadows: bool = true) -> void:
	if node is GeometryInstance3D:
		node.material_override = material
		node.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if cast_shadows
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
	for child in node.get_children():
		override_materials(child, material, cast_shadows)


## A copy of a mesh whose surfaces keep their colours but sway in the wind.
## Use it for a MultiMesh of trees or plants.
static func swaying_copy(mesh: Mesh) -> ArrayMesh:
	var copy := ArrayMesh.new()
	for surface in mesh.get_surface_count():
		copy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(surface))
		var original := mesh.surface_get_material(surface) as BaseMaterial3D
		var color := original.albedo_color if original != null else Color.WHITE
		copy.surface_set_material(surface, LookMaterials.swaying(color))
	return copy
