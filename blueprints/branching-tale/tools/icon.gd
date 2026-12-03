extends RefCounted
## What this project's app icon shows, for `make icon`: two people facing
## each other, and the colours behind them. See
## addons/testing/make_icon.gd.

const TOP := Color("#f4c98b")
const BOTTOM := Color("#b8643c")
const FROM := Vector3(0.3, 0.5, 1.8)


static func subject() -> Node3D:
	var scene := Node3D.new()
	var you := StoryView.person(&"you")
	you.position.x = -0.5
	you.rotation.y = 0.6
	scene.add_child(you)
	var maren := StoryView.person(&"maren")
	maren.position.x = 0.5
	maren.rotation.y = -0.6
	scene.add_child(maren)
	return scene
