class_name DefenceFigures
extends RefCounted
## The shapes the map is drawn with, made in code from plain meshes: the
## squares, the towers and the enemies. Return your own models from here
## to replace them. A square is one unit across with its top at height 0.

const GRASS := Color("#8fbf6a")
const GRASS_OTHER := Color("#85b561")
const PATH := Color("#e3cf9f")
const ROCK := Color("#8d99ae")
const STONE := Color("#a7adb8")
const DARK := Color("#3b3f4a")
const WOOD := Color("#b97a3c")
const ROOF := Color("#c8553d")
const GOLD := Color("#f2c230")
const ICE := Color("#9fd8f0")
const FLAG := Color("#3a86d9")
const BAR_BACK := Color("#30343c")
const BAR := Color("#69c05a")
const SLOWED := Color("#3a86d9")
const BAR_WIDTH := 0.7


## One square of the map. [param odd] is true for every other square,
## which is drawn a shade darker.
static func tile(kind: DefenceDefinitions.Tile, odd: bool) -> Node3D:
	var node := Node3D.new()
	var color := GRASS_OTHER if odd else GRASS
	if kind == DefenceDefinitions.Tile.PATH:
		color = PATH
	var top := -0.06 if kind == DefenceDefinitions.Tile.PATH else 0.0
	box(node, Vector3(1.0, 0.5, 1.0), color, Vector3(0.0, top - 0.25, 0.0))
	if kind == DefenceDefinitions.Tile.BLOCKED:
		box(node, Vector3(0.6, 0.4, 0.55), ROCK, Vector3(-0.05, 0.2, 0.0))
		box(node, Vector3(0.35, 0.26, 0.4), STONE, Vector3(0.25, 0.13, 0.2))
	return node


## Where enemies come in: a dark doorway over the path.
static func gate() -> Node3D:
	var node := Node3D.new()
	box(node, Vector3(0.22, 1.0, 0.9), DARK, Vector3(-0.39, 0.5, 0.0))
	box(node, Vector3(0.22, 1.0, 0.9), DARK, Vector3(0.39, 0.5, 0.0))
	box(node, Vector3(1.0, 0.24, 0.9), DARK, Vector3(0.0, 1.1, 0.0))
	return node


## What the enemies are after: a small keep with a flag.
static func keep() -> Node3D:
	var node := Node3D.new()
	box(node, Vector3(0.8, 0.9, 0.8), STONE, Vector3(0.0, 0.45, 0.0))
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var at := Vector3(corner.x * 0.31, 1.0, corner.y * 0.31)
		box(node, Vector3(0.18, 0.2, 0.18), STONE, at)
	box(node, Vector3(0.05, 0.8, 0.05), DARK, Vector3(0.0, 1.3, 0.0))
	box(node, Vector3(0.36, 0.22, 0.03), FLAG, Vector3(0.2, 1.56, 0.0))
	return node


## A tower of this kind at this level, 0 as built. The three kinds the
## game ships with have shapes of their own; any other is a block in its
## colour. A gold band is added for each level above the first.
static func tower(kind: StringName, color: Color, level: int) -> Node3D:
	var node := Node3D.new()
	box(node, Vector3(0.74, 0.3, 0.74), STONE, Vector3(0.0, 0.15, 0.0))
	match kind:
		&"arrow":
			box(node, Vector3(0.46, 0.8, 0.46), color, Vector3(0.0, 0.7, 0.0))
			cone(node, 0.42, 0.45, ROOF, Vector3(0.0, 1.32, 0.0), 4)
		&"cannon":
			cylinder(node, 0.3, 0.4, color, Vector3(0.0, 0.5, 0.0))
			var barrel := cylinder(node, 0.11, 0.6, DARK, Vector3(0.0, 0.78, -0.12))
			barrel.rotation.x = deg_to_rad(-55.0)
		&"frost":
			box(node, Vector3(0.4, 0.3, 0.4), color, Vector3(0.0, 0.45, 0.0))
			cone(node, 0.26, 0.8, ICE, Vector3(0.0, 1.0, 0.0), 6)
		_:
			box(node, Vector3(0.5, 0.8, 0.5), color, Vector3(0.0, 0.7, 0.0))
	for band in level:
		box(node, Vector3(0.8, 0.07, 0.8), GOLD, Vector3(0.0, 0.07 + band * 0.11, 0.0))
	return node


## An enemy, with a bar over it for its health and a ring round its feet
## that shows while it is slowed.
static func enemy(size: float, color: Color) -> Node3D:
	var node := Node3D.new()
	var body := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = size * 0.5
	ball.height = size * 1.1
	ball.material = LookMaterials.flat(color)
	body.mesh = ball
	body.position.y = size * 0.55
	node.add_child(body)
	var back := box(
		node, Vector3(BAR_WIDTH, 0.03, 0.12), BAR_BACK, Vector3(0.0, size * 1.1 + 0.2, 0.0)
	)
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bar := box(node, Vector3(BAR_WIDTH, 0.04, 0.09), BAR, Vector3(0.0, size * 1.1 + 0.21, 0.0))
	bar.name = "Bar"
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ring := cylinder(node, size * 0.7, 0.03, SLOWED, Vector3(0.0, 0.02, 0.0))
	ring.name = "Slowed"
	ring.visible = false
	return node


## Shows how much of its health an enemy has left, 0 to 1, and whether it
## is slowed.
static func show_enemy(node: Node3D, share: float, slowed: bool) -> void:
	var bar := node.get_node("Bar") as MeshInstance3D
	var left := clampf(share, 0.0, 1.0)
	bar.scale.x = maxf(left, 0.02)
	bar.position.x = -BAR_WIDTH * (1.0 - left) / 2.0
	(node.get_node("Slowed") as MeshInstance3D).visible = slowed


static func box(parent: Node3D, size: Vector3, color: Color, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = LookMaterials.flat(color)
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance


static func cylinder(
	parent: Node3D, radius: float, height: float, color: Color, at: Vector3
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	mesh.rings = 1
	mesh.material = LookMaterials.flat(color)
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance


static func cone(
	parent: Node3D, radius: float, height: float, color: Color, at: Vector3, sides: int
) -> MeshInstance3D:
	var instance := cylinder(parent, radius, height, color, at)
	(instance.mesh as CylinderMesh).top_radius = 0.0
	(instance.mesh as CylinderMesh).radial_segments = sides
	return instance
