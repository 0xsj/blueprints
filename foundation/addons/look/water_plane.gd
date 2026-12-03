class_name WaterPlane
extends MeshInstance3D
## A sheet of stylised water at the node's height. Give it the area to cover
## and a shore map and it draws waves, shallows and foam. The contract is
## contracts/behavior/look.md.

const SHADER_PATH := "res://addons/look/water.gdshader"
## The plane is divided so that waves have something to bend, but no finer
## than this many quads each way.
const _MAX_DIVISIONS := 96

var _material: ShaderMaterial


func _init() -> void:
	_material = ShaderMaterial.new()
	_material.shader = load(SHADER_PATH)
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Covers [param area] (x and z on the ground), reaching [param margin] metres
## beyond it on every side. [param shore_map] is an image over exactly
## [param area] whose red channel is 0 over deep water and 1 at the waterline.
func cover(area: Rect2, shore_map: Texture2D, margin: float = 80.0) -> void:
	var full := area.grow(maxf(margin, 0.0))
	var plane := PlaneMesh.new()
	plane.size = full.size
	var divisions := clampi(int(maxf(full.size.x, full.size.y) / 1.5), 4, _MAX_DIVISIONS)
	plane.subdivide_width = divisions
	plane.subdivide_depth = divisions
	mesh = plane
	var centre := full.get_center()
	position = Vector3(centre.x, position.y, centre.y)
	_material.set_shader_parameter("shore_map", shore_map)
	_material.set_shader_parameter("map_origin", area.position)
	_material.set_shader_parameter("map_size", area.size)


func set_colors(deep: Color, shallow: Color, foam: Color = Color("#f8fdff")) -> void:
	_material.set_shader_parameter("deep_color", deep)
	_material.set_shader_parameter("shallow_color", shallow)
	_material.set_shader_parameter("foam_color", foam)


## Holds the water still when [param still] is true, for reduced motion.
func set_still(still: bool) -> void:
	_material.set_shader_parameter("motion", 0.0 if still else 1.0)


## A shore map made by sampling a height function over [param area]: 0 where
## the ground is [param depth] or more below [param sea_level], rising to 1
## where it reaches the surface. [param size] is the image size in pixels.
static func shore_map_from(
	area: Rect2, size: Vector2i, height: Callable, sea_level: float = 0.0, depth: float = 0.5
) -> ImageTexture:
	var width := clampi(size.x, 2, 512)
	var rows := clampi(size.y, 2, 512)
	var image := Image.create(width, rows, false, Image.FORMAT_L8)
	for row in rows:
		for column in width:
			var x := area.position.x + area.size.x * (column + 0.5) / width
			var z := area.position.y + area.size.y * (row + 0.5) / rows
			var below: float = sea_level - height.call(x, z)
			var value := 1.0 - clampf(below / maxf(depth, 0.001), 0.0, 1.0)
			image.set_pixel(column, row, Color(value, value, value))
	return ImageTexture.create_from_image(image)
