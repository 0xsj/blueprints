extends RefCounted
## What this project's app icon shows, for `make icon`: the hero seen
## from behind, a tree and a hill ahead of them, and the colours behind.
## See addons/testing/make_icon.gd.

const TOP := Color("#8fc7ef")
const BOTTOM := Color("#5f9f62")
const FROM := Vector3(0.4, 1.9, 3.2)


static func subject() -> Node3D:
	var scene := Node3D.new()
	var hero := RealmView.figure(RealmView.HERO, 0.45, true)
	hero.rotation.y = PI
	scene.add_child(hero)
	var hill := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.0
	cone.height = 2.4
	cone.radial_segments = 7
	cone.material = LookMaterials.flat(Color("#3f7f45"))
	hill.mesh = cone
	hill.position = Vector3(-1.1, 1.2, -1.6)
	scene.add_child(hill)
	return scene
