extends RefCounted
## What this project's app icon shows, for `make icon`: the player with
## two enemies closing in and a gem at their feet, and the colours behind
## them. See addons/testing/make_icon.gd.

const TOP := Color("#b7dba0")
const BOTTOM := Color("#5f9a4c")
const FROM := Vector3(0.6, 1.0, 1.6)


static func subject() -> Node3D:
	var scene := Node3D.new()
	var player := SurvivorFigures.player()
	player.rotation.y = PI
	scene.add_child(player)
	var near := SurvivorFigures.enemy(0.4, Color("#d1495b"))
	near.position = Vector3(-1.0, 0.0, 0.3)
	near.rotation.y = -PI / 2.0
	scene.add_child(near)
	var far := SurvivorFigures.enemy(0.32, Color("#7fb069"))
	far.position = Vector3(0.95, 0.0, -0.2)
	far.rotation.y = PI / 2.0
	scene.add_child(far)
	var gem := SurvivorFigures.gem()
	gem.position = Vector3(0.45, 0.0, 0.6)
	scene.add_child(gem)
	return scene
