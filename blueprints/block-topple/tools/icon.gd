extends RefCounted
## What this project's app icon shows, for `make icon`: a gold block on a
## small arch of wood with the ball on its way, and the colours behind
## them. See addons/testing/make_icon.gd.

const TOP := Color("#bfe3f7")
const BOTTOM := Color("#6fb6e6")
const FROM := Vector3(1.0, 0.6, 1.6)

const _WOOD := Color("#c58b4e")
const _GOLD := Color("#f2c230")
const _BALL := Color("#d1495b")


static func subject() -> Node3D:
	var scene := Node3D.new()
	_box(scene, Vector3(0.4, 1.0, 0.4), _WOOD, Vector3(-0.5, 0.5, 0.0))
	_box(scene, Vector3(0.4, 1.0, 0.4), _WOOD, Vector3(0.5, 0.5, 0.0))
	_box(scene, Vector3(1.6, 0.3, 0.6), _WOOD, Vector3(0.0, 1.15, 0.0))
	_box(scene, Vector3(0.8, 0.8, 0.6), _GOLD, Vector3(0.0, 1.7, 0.0))
	var ball := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.38
	mesh.height = 0.76
	mesh.material = LookMaterials.flat(_BALL)
	ball.mesh = mesh
	ball.position = Vector3(1.25, 1.75, 0.5)
	scene.add_child(ball)
	return scene


static func _box(parent: Node3D, size: Vector3, color: Color, at: Vector3) -> void:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = LookMaterials.flat(color)
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
