extends RefCounted
## What this project's app icon shows, for `make icon`: the hero with
## their blade out, a rare thing at their feet, and the colours behind
## them. See addons/testing/make_icon.gd.

const TOP := Color("#6a5a8c")
const BOTTOM := Color("#23202e")
const FROM := Vector3(1.6, 1.5, 2.2)


static func subject() -> Node3D:
	var scene := Node3D.new()
	var hero := CrawlView.figure(CrawlView.HERO, 0.45, true)
	hero.rotation.y = 0.5
	scene.add_child(hero)
	var relic := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.5
	mesh.material = LookMaterials.flat(Color("#f2c230"))
	relic.mesh = mesh
	relic.position = Vector3(-0.9, 0.3, 0.7)
	relic.rotation.y = 0.6
	scene.add_child(relic)
	return scene
