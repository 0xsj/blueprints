class_name RunnerFigures
extends RefCounted
## The things on the track, made from plain shapes in code: the runner and
## what each cell of a row holds. Replace build() and runner() to use
## models of your own.

const RUNNER := Color("#2f6fed")
const SKIN := Color("#f2c9a0")
const BLOCK := Color("#8a5a3c")
const BAR := Color("#e2574c")
const POST := Color("#59636e")
const COIN := Color("#ffd24a")
const SHIELD := Color("#58c7f3")
const MAGNET := Color("#d6336c")


## The runner, standing on the origin and facing away from the camera. Its
## "Body" child is what a slide lays back, and under that "LegL", "LegR",
## "ArmL" and "ArmR" each turn about their top end, at the hip or the
## shoulder, for the view to swing.
static func runner() -> Node3D:
	var figure := Node3D.new()
	var body := Node3D.new()
	body.name = "Body"
	figure.add_child(body)
	body.add_child(_capsule(0.3, 0.8, RUNNER, Vector3(0.0, 0.95, 0.0)))
	body.add_child(_ball(0.26, SKIN, Vector3(0.0, 1.6, 0.0)))
	for side: float in [-1.0, 1.0]:
		var which := "L" if side < 0.0 else "R"
		var leg := _limb(Vector3(0.2, 0.6, 0.22), RUNNER.darkened(0.3))
		leg.name = "Leg" + which
		leg.position = Vector3(side * 0.15, 0.6, 0.0)
		body.add_child(leg)
		var arm := _limb(Vector3(0.14, 0.5, 0.16), SKIN)
		arm.name = "Arm" + which
		arm.position = Vector3(side * 0.38, 1.25, 0.0)
		body.add_child(arm)
	return figure


## A limb hanging from the node's own origin, so turning the node swings it.
static func _limb(size: Vector3, color: Color) -> Node3D:
	var joint := Node3D.new()
	joint.add_child(_box(size, color, Vector3(0.0, -size.y / 2.0, 0.0)))
	return joint


## What a cell of track looks like, or null for an empty one. [param width]
## is the lane's, in metres.
static func build(cell: int, width: float) -> Node3D:
	var made := Node3D.new()
	match cell:
		RunnerDefinitions.Cell.BLOCK:
			made.add_child(_box(Vector3(width * 0.86, 2.2, 1.0), BLOCK, Vector3(0.0, 1.1, 0.0)))
			made.add_child(
				_box(Vector3(width * 0.9, 0.16, 1.04), BLOCK.darkened(0.25), Vector3(0, 1.1, 0))
			)
		RunnerDefinitions.Cell.HURDLE:
			made.add_child(_box(Vector3(width * 0.9, 0.16, 0.16), BAR, Vector3(0.0, 0.56, 0.0)))
			for side: float in [-0.4, 0.4]:
				made.add_child(
					_box(Vector3(0.12, 0.56, 0.12), POST, Vector3(width * side, 0.28, 0.0))
				)
		RunnerDefinitions.Cell.BEAM:
			made.add_child(_box(Vector3(width * 0.96, 0.5, 0.3), BAR, Vector3(0.0, 1.55, 0.0)))
			for side: float in [-0.44, 0.44]:
				made.add_child(
					_box(Vector3(0.14, 1.8, 0.14), POST, Vector3(width * side, 0.9, 0.0))
				)
		RunnerDefinitions.Cell.COIN:
			var coin := _mesh(CylinderMesh.new(), COIN, Vector3(0.0, 0.8, 0.0))
			(coin.mesh as CylinderMesh).top_radius = 0.3
			(coin.mesh as CylinderMesh).bottom_radius = 0.3
			(coin.mesh as CylinderMesh).height = 0.08
			(coin.mesh as CylinderMesh).radial_segments = 14
			coin.rotation.x = PI / 2.0
			made.add_child(coin)
		RunnerDefinitions.Cell.SHIELD:
			made.add_child(_ball(0.42, SHIELD, Vector3(0.0, 0.9, 0.0)))
		RunnerDefinitions.Cell.MAGNET:
			made.add_child(_box(Vector3(0.7, 0.24, 0.24), MAGNET, Vector3(0.0, 1.1, 0.0)))
			for side: float in [-0.23, 0.23]:
				made.add_child(_box(Vector3(0.24, 0.6, 0.24), MAGNET, Vector3(side, 0.7, 0.0)))
				made.add_child(
					_box(Vector3(0.25, 0.16, 0.25), Color.WHITE, Vector3(side, 0.42, 0.0))
				)
		_:
			made.free()
			return null
	return made


static func _mesh(shape: PrimitiveMesh, color: Color, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	shape.material = LookMaterials.flat(color)
	instance.mesh = shape
	instance.position = at
	return instance


static func _box(size: Vector3, color: Color, at: Vector3) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	return _mesh(shape, color, at)


static func _ball(radius: float, color: Color, at: Vector3) -> MeshInstance3D:
	var shape := SphereMesh.new()
	shape.radius = radius
	shape.height = radius * 2.0
	shape.radial_segments = 12
	shape.rings = 6
	return _mesh(shape, color, at)


static func _capsule(radius: float, height: float, color: Color, at: Vector3) -> MeshInstance3D:
	var shape := CapsuleMesh.new()
	shape.radius = radius
	shape.height = height
	shape.radial_segments = 12
	shape.rings = 4
	return _mesh(shape, color, at)
