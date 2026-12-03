extends RefCounted
## What this project's app icon shows, for `make icon`: the player behind
## a crate, with a red mark waiting for it, and the colours behind them.
## See addons/testing/make_icon.gd.

const TOP := Color("#f6e7c8")
const BOTTOM := Color("#e2b873")
const FROM := Vector3(1.0, 1.1, 1.4)


static func subject() -> Node3D:
	var scene := Node3D.new()
	for column in 3:
		var kind := PushDefinitions.Tile.TARGET if column == 2 else PushDefinitions.Tile.FLOOR
		var tile := PushFigures.tile(kind, column % 2 == 1)
		tile.position.x = column - 1.0
		scene.add_child(tile)
	var player := PushFigures.player()
	player.position.x = -1.0
	player.rotation.y = -PI / 2.0
	scene.add_child(player)
	scene.add_child(PushFigures.crate())
	return scene
