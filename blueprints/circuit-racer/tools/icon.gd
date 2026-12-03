extends RefCounted
## What this project's app icon shows, for `make icon`: the player's car
## with a rival's just behind it, and the colours behind them. See
## addons/testing/make_icon.gd.

const TOP := Color("#bfe3f7")
const BOTTOM := Color("#5a8fc9")
const FROM := Vector3(1.4, 1.0, 1.6)


static func subject() -> Node3D:
	var scene := Node3D.new()
	var player := RaceView.car_figure(RaceView.PLAYER)
	player.rotation.y = PI * 0.75
	scene.add_child(player)
	var rival := RaceView.car_figure(Color("#39c7a5"))
	rival.position = Vector3(-2.6, 0.0, -2.2)
	rival.rotation.y = PI * 0.75
	scene.add_child(rival)
	return scene
