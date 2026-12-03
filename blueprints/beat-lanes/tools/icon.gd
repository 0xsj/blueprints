extends RefCounted
## What this project's app icon shows, for `make icon`: three notes, one
## to a lane, coming down to the line, and the colours behind them. See
## addons/testing/make_icon.gd.

const TOP := Color("#4a3f7a")
const BOTTOM := Color("#1f2233")
const FROM := Vector3(0.0, 1.6, 1.5)


static func subject() -> Node3D:
	var scene := Node3D.new()
	for lane in 3:
		var block := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(1.1, 0.4, 0.8)
		mesh.material = LookMaterials.flat(RhythmView.LANE_COLORS[lane])
		block.mesh = mesh
		block.position = Vector3((lane - 1) * 1.4, 0.0, (1 - lane) * 1.1 - 0.2)
		scene.add_child(block)
	return scene
