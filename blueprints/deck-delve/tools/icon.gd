extends RefCounted
## What this project's app icon shows, for `make icon`: the player facing
## an enemy across the floor, and the colours behind them. See
## addons/testing/make_icon.gd.

const TOP := Color("#8a7fb0")
const BOTTOM := Color("#3f3857")
const FROM := Vector3(0.2, 0.6, 1.8)


static func subject() -> Node3D:
	var scene := Node3D.new()
	var player := DeckView.player_figure()
	player.position.x = -0.9
	player.rotation.y = -PI / 2.0
	scene.add_child(player)
	var enemy := DeckView.enemy_figure(1.1, Color("#d1495b"))
	enemy.position.x = 0.9
	enemy.rotation.y = PI / 2.0
	scene.add_child(enemy)
	return scene
