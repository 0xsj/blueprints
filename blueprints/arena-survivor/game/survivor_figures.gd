class_name SurvivorFigures
extends RefCounted
## The shapes the arena is drawn with, made in code from plain meshes: the
## ground, the player, the enemies, bolts, blades and gems. Return your
## own models from here to replace them.

const GRASS := Color("#7fae62")
const RING := Color("#6d9a54")
const POST := Color("#6b4a34")
const BODY := Color("#3a86d9")
const SKIN := Color("#f2d0a9")
const CAP := Color("#f2c230")
const GEM := Color("#39c7a5")
const DARK := Color("#30343c")


## The ground of a round arena this far across from its middle, with
## posts round its edge and rings to give the eye something to move past.
static func arena(radius: float) -> Node3D:
	var node := Node3D.new()
	var ground := cylinder(node, radius + 30.0, 0.2, GRASS, Vector3(0.0, -0.1, 0.0), 48)
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var at := 4.0
	while at < radius:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = at - 0.06
		torus.outer_radius = at + 0.06
		torus.rings = 64
		torus.ring_segments = 4
		torus.material = LookMaterials.flat(RING)
		ring.mesh = torus
		ring.scale.y = 0.1
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(ring)
		at += 4.0
	var posts := int(radius * 2.4)
	for index in posts:
		var angle := TAU * index / posts
		var foot := Vector3(cos(angle), 0.0, sin(angle)) * (radius + 0.3)
		box(node, Vector3(0.3, 1.2, 0.3), POST, foot + Vector3(0.0, 0.6, 0.0))
	return node


## The player, facing towards negative z.
static func player() -> Node3D:
	var node := Node3D.new()
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.3
	capsule.height = 0.8
	capsule.material = LookMaterials.flat(BODY)
	body.mesh = capsule
	body.position.y = 0.4
	node.add_child(body)
	sphere(node, 0.24, SKIN, Vector3(0.0, 0.98, 0.0))
	box(node, Vector3(0.44, 0.1, 0.44), CAP, Vector3(0.0, 1.2, 0.0))
	box(node, Vector3(0.36, 0.05, 0.24), CAP, Vector3(0.0, 1.17, -0.3))
	return node


## An enemy this far across from its middle.
static func enemy(radius: float, color: Color) -> Node3D:
	var node := Node3D.new()
	sphere(node, radius, color, Vector3(0.0, radius, 0.0))
	sphere(node, radius * 0.22, DARK, Vector3(-radius * 0.35, radius * 1.3, -radius * 0.75))
	sphere(node, radius * 0.22, DARK, Vector3(radius * 0.35, radius * 1.3, -radius * 0.75))
	return node


static func bolt(color: Color) -> Node3D:
	var node := Node3D.new()
	var made := sphere(node, 0.16, color, Vector3(0.0, 0.7, 0.0))
	(made.mesh as SphereMesh).material = LookMaterials.unshaded(color)
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func blade(color: Color) -> Node3D:
	var node := Node3D.new()
	box(node, Vector3(0.7, 0.08, 0.18), color, Vector3(0.0, 0.6, 0.0))
	return node


static func gem() -> Node3D:
	var node := Node3D.new()
	var made := cylinder(node, 0.16, 0.26, GEM, Vector3(0.0, 0.22, 0.0), 4)
	(made.mesh as CylinderMesh).top_radius = 0.0
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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


static func sphere(parent: Node3D, radius: float, color: Color, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	mesh.material = LookMaterials.flat(color)
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance


static func cylinder(
	parent: Node3D, radius: float, height: float, color: Color, at: Vector3, sides: int
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	mesh.material = LookMaterials.flat(color)
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance
