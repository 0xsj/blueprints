extends RefCounted
## What this project's app icon shows, for `make icon`: an arrow tower
## beside a stretch of path with an enemy on it, and the colours behind
## them. See addons/testing/make_icon.gd.

const TOP := Color("#cfe8b9")
const BOTTOM := Color("#7fb069")
const FROM := Vector3(1.0, 1.0, 1.5)


static func subject() -> Node3D:
	var scene := Node3D.new()
	for column in 2:
		var kind := DefenceDefinitions.Tile.PATH if column == 1 else DefenceDefinitions.Tile.GROUND
		var tile := DefenceFigures.tile(kind, false)
		tile.position.x = column - 0.5
		scene.add_child(tile)
	var tower := DefenceFigures.tower(&"arrow", DefenceFigures.WOOD, 1)
	tower.position.x = -0.5
	scene.add_child(tower)
	var enemy := DefenceFigures.enemy(0.5, Color("#d1495b"))
	enemy.position.x = 0.5
	scene.add_child(enemy)
	return scene
