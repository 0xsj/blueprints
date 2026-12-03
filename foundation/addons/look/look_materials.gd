class_name LookMaterials
extends RefCounted
## The flat, matte materials the low-poly look is built from. Materials are
## shared: asking twice for the same colour returns the same material, so do
## not change one after asking for it. The contract is
## contracts/behavior/look.md.

const _SWAY_PATH := "res://addons/look/sway.gdshader"

static var _cache: Dictionary = {}
static var _swaying: Dictionary = {}
static var _still := false


## A matte, lit material in one colour.
static func flat(color: Color) -> StandardMaterial3D:
	return _cached("flat", color)


## A material that ignores lighting, for water, sky cards and markers.
static func unshaded(color: Color) -> StandardMaterial3D:
	return _cached("unshaded", color)


## An unlit see-through material, using the colour's alpha. For previews,
## highlights and overlays.
static func translucent(color: Color) -> StandardMaterial3D:
	return _cached("translucent", color)


## A matte, lit material that takes its colour from each vertex or instance,
## for meshes drawn many times in different colours.
static func vertex_colored() -> StandardMaterial3D:
	return _cached("vertex", Color.WHITE)


## A flat colour whose upper parts sway, for trees and plants.
static func swaying(color: Color) -> ShaderMaterial:
	var key := color.to_html(false)
	if not _swaying.has(key):
		var material := ShaderMaterial.new()
		material.shader = load(_SWAY_PATH)
		material.set_shader_parameter("albedo", color)
		material.set_shader_parameter("motion", 0.0 if _still else 1.0)
		_swaying[key] = material
	return _swaying[key]


## Stops or restarts every swaying material, for reduced motion.
static func set_still(still: bool) -> void:
	_still = still
	for material: ShaderMaterial in _swaying.values():
		material.set_shader_parameter("motion", 0.0 if still else 1.0)


## Forgets every shared material. Anything still using one keeps it. Called
## when a scene's lighting leaves the tree, so that nothing is held when the
## renderer shuts down.
static func clear() -> void:
	_cache.clear()
	_swaying.clear()


## How many distinct materials have been made.
static func count() -> int:
	return _cache.size() + _swaying.size()


static func _cached(kind: String, color: Color) -> StandardMaterial3D:
	var key := "%s:%s" % [kind, color.to_html(true)]
	if _cache.has(key):
		return _cache[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	material.metallic_specular = 0.0
	match kind:
		"unshaded":
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"translucent":
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		"vertex":
			material.vertex_color_use_as_albedo = true
	_cache[key] = material
	return material
