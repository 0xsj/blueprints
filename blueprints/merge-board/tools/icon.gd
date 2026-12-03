extends RefCounted
## What this project's app icon shows, for `make icon`: three tokens, two
## alike about to be made one, and the colours behind them. See
## addons/testing/make_icon.gd.

const TOP := Color("#f6e7c8")
const BOTTOM := Color("#d9a566")
const FROM := Vector3(0.0, 1.6, 1.4)


static func subject() -> Node3D:
	var scene := Node3D.new()
	var places: Array = [
		[Vector3(-0.55, 0.0, 0.2), Color("#5fae57"), 2],
		[Vector3(0.45, 0.0, 0.35), Color("#5fae57"), 2],
		[Vector3(0.0, 0.0, -0.6), Color("#e0a458"), 4],
	]
	for place: Array in places:
		var token := MergeView.token(place[1], place[2])
		token.position = place[0]
		scene.add_child(token)
	return scene
