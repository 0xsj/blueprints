class_name PushFigures
extends RefCounted
## The shapes the board is drawn with, made in code from plain meshes: the
## squares, a crate and the player. Return your own models from here to
## replace them. A square is one unit across with its top at height 0.

const FLOOR := Color("#e9dec7")
const FLOOR_OTHER := Color("#ddd0b5")
const WALL := Color("#6f7d92")
const WALL_TOP := Color("#8c99ac")
const TARGET := Color("#e4572e")
const ICE := Color("#bfe6f5")
const ICE_OTHER := Color("#aedcf0")
const PIT := Color("#2b2118")
const CRATE := Color("#b97a3c")
const CRATE_TOP := Color("#d9a566")
const CRATE_HOME := Color("#7fb069")
const BODY := Color("#3a86d9")
const SKIN := Color("#f2d0a9")
const CAP := Color("#d1495b")
const WALL_HEIGHT := 0.8
const CRATE_SIDE := 0.78
## How far below the floor a crate sits once it has filled a hole: its top
## is then level with the floor.
const SUNK := -CRATE_SIDE


## One square of the board, or null where there is nothing. [param odd]
## is true for every other square, which is drawn a shade darker.
static func tile(kind: PushDefinitions.Tile, odd: bool) -> Node3D:
	var node := Node3D.new()
	match kind:
		PushDefinitions.Tile.VOID:
			node.free()
			return null
		PushDefinitions.Tile.WALL:
			box(
				node,
				Vector3(1.0, WALL_HEIGHT + 0.6, 1.0),
				WALL,
				Vector3(0.0, WALL_HEIGHT / 2.0 - 0.3, 0.0)
			)
			box(node, Vector3(0.86, 0.04, 0.86), WALL_TOP, Vector3(0.0, WALL_HEIGHT + 0.02, 0.0))
		PushDefinitions.Tile.HOLE:
			box(node, Vector3(1.0, 0.1, 1.0), PIT, Vector3(0.0, SUNK - 0.07, 0.0))
		PushDefinitions.Tile.ICE:
			box(node, Vector3(1.0, 0.6, 1.0), ICE_OTHER if odd else ICE, Vector3(0.0, -0.3, 0.0))
		_:
			box(
				node, Vector3(1.0, 0.6, 1.0), FLOOR_OTHER if odd else FLOOR, Vector3(0.0, -0.3, 0.0)
			)
	if kind == PushDefinitions.Tile.TARGET:
		var mark := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 0.3
		disc.bottom_radius = 0.3
		disc.height = 0.03
		disc.radial_segments = 20
		disc.rings = 1
		disc.material = LookMaterials.flat(TARGET)
		mark.mesh = disc
		mark.position.y = 0.015
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mark)
	return node


## A crate standing on the floor, with a lid that can be coloured to show
## it is on a target.
static func crate() -> Node3D:
	var node := Node3D.new()
	box(node, Vector3.ONE * CRATE_SIDE, CRATE, Vector3(0.0, CRATE_SIDE / 2.0, 0.0))
	var lid := box(node, Vector3(0.58, 0.04, 0.58), CRATE_TOP, Vector3(0.0, CRATE_SIDE + 0.02, 0.0))
	lid.name = "Lid"
	return node


## Colours a crate's lid for being on a target or not.
static func set_home(crate_node: Node3D, home: bool) -> void:
	var lid := crate_node.get_node("Lid") as MeshInstance3D
	(lid.mesh as BoxMesh).material = LookMaterials.flat(CRATE_HOME if home else CRATE_TOP)


## The player, facing towards negative z; turn the node to face them
## another way.
static func player() -> Node3D:
	var node := Node3D.new()
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.24
	capsule.height = 0.66
	capsule.material = LookMaterials.flat(BODY)
	body.mesh = capsule
	body.position.y = 0.33
	node.add_child(body)
	var head := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.2
	ball.height = 0.4
	ball.material = LookMaterials.flat(SKIN)
	head.mesh = ball
	head.position.y = 0.8
	node.add_child(head)
	box(node, Vector3(0.36, 0.1, 0.36), CAP, Vector3(0.0, 0.97, 0.0))
	# The peak of the cap says which way they face.
	box(node, Vector3(0.3, 0.05, 0.2), CAP, Vector3(0.0, 0.94, -0.24))
	return node


static func box(parent: Node3D, size: Vector3, color: Color, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = LookMaterials.flat(color)
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance
