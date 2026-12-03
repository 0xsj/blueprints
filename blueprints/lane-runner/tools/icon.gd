extends RefCounted
## What this project's app icon shows, for `make icon`: the runner about to
## meet a hurdle, with a coin beyond it, and the colours behind them. See
## addons/testing/make_icon.gd.

const TOP := Color("#9bd2f5")
const BOTTOM := Color("#4f9fdc")
const FROM := Vector3(1.0, 0.7, 1.5)


static func subject() -> Node3D:
	var scene := Node3D.new()
	var runner := RunnerFigures.runner()
	runner.rotation_degrees.y = 180.0
	scene.add_child(runner)
	var hurdle := RunnerFigures.build(RunnerDefinitions.Cell.HURDLE, 2.0)
	hurdle.position = Vector3(0.0, 0.0, 1.1)
	scene.add_child(hurdle)
	var coin := RunnerFigures.build(RunnerDefinitions.Cell.COIN, 2.0)
	coin.position = Vector3(-0.6, 0.55, 1.1)
	scene.add_child(coin)
	return scene
