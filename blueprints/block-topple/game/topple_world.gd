class_name ToppleWorld
extends Node3D
## The table, the blocks and the ball, moved by the engine's physics. It
## builds what a level describes, throws a ball at the velocity it is
## given, and reports what it sees: a block went over the edge, something
## was hit, everything came to rest. It decides nothing about the game.

## The block at this place in the level's pieces went below the fall line.
signal piece_fell(piece: int)
## Everything is still again after a throw, or has been given long enough.
signal came_to_rest
## The ball struck something, this hard: metres a second it was moving.
signal struck(speed: float)

const _TABLE := Color("#c9b38c")
const _TABLE_EDGE := Color("#8f7650")
const _LEG := Color("#6d5a3f")
const _GROUND := Color("#7fb069")
const _HILL := Color("#6aa05a")
## Hills far behind the table: how far across, how far away and how wide.
const _HILLS: Array[Vector3] = [
	Vector3(-38.0, -70.0, 26.0),
	Vector3(8.0, -95.0, 34.0),
	Vector3(46.0, -75.0, 22.0),
	Vector3(-80.0, -110.0, 30.0),
	Vector3(85.0, -120.0, 36.0),
]
const _BALL := Color("#d1495b")
const _AIM := Color("#ffffff")
const _TABLE_THICK := 0.4
## Below this, in metres a second and radians a second, a body is at rest.
const _REST_SPEED := 0.12
const _REST_SPIN := 0.25
## Seconds everything has to stay at rest before a throw is played out, and
## the longest a throw is given.
const _REST_SECONDS := 0.5
const _MOST_SECONDS := 9.0
## A body this far below the table is gone and is taken away.
const _GONE := -14.0
const _AIM_DOTS := 14
const _MATERIAL_FRICTION := 0.7

## When true nothing is added for show: no bursts.
var still := false

var _content: ToppleDefinitions
var _pieces: Array[RigidBody3D] = []
## Piece index to true, once it has been reported fallen.
var _fallen: Dictionary = {}
var _ball: RigidBody3D
var _table: StaticBody3D
var _block_parent: Node3D
var _effects: Node3D
var _dots: Array[MeshInstance3D] = []
var _watching := false
var _since_throw := 0.0
var _at_rest := 0.0


func _ready() -> void:
	_block_parent = Node3D.new()
	add_child(_block_parent)
	_effects = Node3D.new()
	add_child(_effects)
	var dot := SphereMesh.new()
	dot.radius = 0.07
	dot.height = 0.14
	dot.radial_segments = 8
	dot.rings = 4
	dot.material = LookMaterials.unshaded(_AIM)
	for index in _AIM_DOTS:
		var instance := MeshInstance3D.new()
		instance.mesh = dot
		instance.visible = false
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
		_dots.append(instance)


## Lays the table the content describes.
func show_table(content: ToppleDefinitions) -> void:
	_content = content
	if _table != null:
		_table.free()
	_table = StaticBody3D.new()
	_table.name = "Table"
	var material := PhysicsMaterial.new()
	material.friction = _MATERIAL_FRICTION
	_table.physics_material_override = material
	add_child(_table)
	var size := Vector3(content.table_width, _TABLE_THICK, content.table_depth)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position.y = -_TABLE_THICK / 2.0
	_table.add_child(shape)
	_add_box(_table, size, _TABLE, Vector3(0.0, -_TABLE_THICK / 2.0, 0.0))
	var rim := Vector3(size.x + 0.3, 0.16, size.z + 0.3)
	_add_box(_table, rim, _TABLE_EDGE, Vector3(0.0, -_TABLE_THICK - 0.08, 0.0))
	_add_box(_table, Vector3(1.2, 9.0, 1.2), _LEG, Vector3(0.0, -_TABLE_THICK - 4.6, 0.0))
	_add_box(_table, Vector3(400.0, 0.2, 400.0), _GROUND, Vector3(0.0, -9.2, -150.0))
	for hill in _HILLS:
		var instance := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = hill.z
		mesh.height = hill.z * 0.9
		mesh.radial_segments = 24
		mesh.rings = 8
		mesh.material = LookMaterials.flat(_HILL)
		instance.mesh = mesh
		instance.position = Vector3(hill.x, -9.2, hill.y)
		_table.add_child(instance)


## Stands a level's blocks on the table, in place of whatever was there.
func build(level: Dictionary) -> void:
	clear()
	var pieces: Array = level["pieces"]
	for index in pieces.size():
		var body := _make_piece(pieces[index])
		body.name = "Piece%d" % index
		_block_parent.add_child(body)
		_pieces.append(body)


## Takes the blocks and the ball away.
func clear() -> void:
	for body in _pieces:
		if is_instance_valid(body):
			body.free()
	_pieces.clear()
	_fallen.clear()
	_drop_ball()
	_watching = false
	hide_aim()


## Throws a ball from where the content says, and starts watching for
## everything to come to rest.
func throw(velocity: Vector3) -> void:
	_drop_ball()
	_ball = RigidBody3D.new()
	_ball.name = "Ball"
	_ball.mass = _content.ball_mass
	_ball.continuous_cd = true
	_ball.angular_damp = 0.8
	_ball.contact_monitor = true
	_ball.max_contacts_reported = 4
	var material := PhysicsMaterial.new()
	material.friction = 0.6
	material.bounce = 0.15
	_ball.physics_material_override = material
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = _content.ball_radius
	shape.shape = sphere
	_ball.add_child(shape)
	var instance := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = _content.ball_radius
	mesh.height = _content.ball_radius * 2.0
	mesh.material = LookMaterials.flat(_BALL)
	instance.mesh = mesh
	_ball.add_child(instance)
	_ball.position = _content.throw_from
	_ball.linear_velocity = velocity
	_ball.body_entered.connect(_on_ball_hit)
	add_child(_ball)
	_watching = true
	_since_throw = 0.0
	_at_rest = 0.0
	hide_aim()


## Shows where a ball thrown at this velocity would go, as a line of dots.
func show_aim(velocity: Vector3) -> void:
	var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
	var points := ToppleAim.path(_content.throw_from, velocity, gravity, 0.05, _AIM_DOTS)
	for index in _dots.size():
		_dots[index].position = points[index]
		_dots[index].visible = true


func hide_aim() -> void:
	for dot in _dots:
		dot.visible = false


## True while dots show where a ball would go.
func aim_shown() -> bool:
	return not _dots.is_empty() and _dots[0].visible


## True from a throw until everything has come to rest.
func is_moving() -> bool:
	return _watching


func piece_count() -> int:
	return _pieces.size()


## The body of the block at this place in the level's pieces, or null once
## it has gone.
func piece(index: int) -> RigidBody3D:
	if index < 0 or index >= _pieces.size() or not is_instance_valid(_pieces[index]):
		return null
	return _pieces[index]


func ball() -> RigidBody3D:
	return _ball if is_instance_valid(_ball) else null


## How far the block that has moved most is from where the level put it,
## for a test that a level stands by itself.
func most_moved(level: Dictionary) -> float:
	var most := 0.0
	var pieces: Array = level["pieces"]
	for index in mini(pieces.size(), _pieces.size()):
		var body := piece(index)
		var at: Vector3 = pieces[index]["at"]
		most = maxf(most, 100.0 if body == null else body.position.distance_to(at))
	return most


## Wakes every block, so that one that could not stand shows it.
func wake() -> void:
	for body in _pieces:
		if is_instance_valid(body):
			body.sleeping = false


func _physics_process(delta: float) -> void:
	if _content == null:
		return
	var moving := false
	for index in _pieces.size():
		var body := _pieces[index]
		if not is_instance_valid(body):
			continue
		if body.position.y < _GONE:
			body.queue_free()
			continue
		if not _fallen.has(index) and body.position.y < _content.fall_line:
			_fallen[index] = true
			_burst(body)
			piece_fell.emit(index)
		# A block on its way down no longer holds the round up.
		if not _fallen.has(index) and not _is_resting(body):
			moving = true
	if not _watching:
		return
	_since_throw += delta
	if is_instance_valid(_ball):
		if _ball.position.y < _GONE:
			_drop_ball()
		elif _ball.position.y > _content.fall_line and not _is_resting(_ball):
			moving = true
	_at_rest = 0.0 if moving else _at_rest + delta
	if _at_rest >= _REST_SECONDS or _since_throw >= _MOST_SECONDS:
		_watching = false
		_drop_ball()
		came_to_rest.emit()


static func _is_resting(body: RigidBody3D) -> bool:
	return (
		body.sleeping
		or (
			body.linear_velocity.length() < _REST_SPEED
			and body.angular_velocity.length() < _REST_SPIN
		)
	)


func _on_ball_hit(_other: Node) -> void:
	if is_instance_valid(_ball):
		struck.emit(_ball.linear_velocity.length())


func _drop_ball() -> void:
	if is_instance_valid(_ball):
		_ball.free()
	_ball = null


func _burst(body: RigidBody3D) -> void:
	if still:
		return
	var color: Color = body.get_meta(&"color", Color.WHITE)
	var particles := LookEffects.burst(color, 0.8, 2.0)
	particles.position = body.position
	_effects.add_child(particles)
	particles.emitting = true


func _make_piece(piece_data: Dictionary) -> RigidBody3D:
	var kind := _content.kind(piece_data["kind"])
	var size: Vector3 = piece_data["size"]
	var body := RigidBody3D.new()
	body.mass = maxf(kind["density"] * size.x * size.y * size.z, 0.05)
	var material := PhysicsMaterial.new()
	material.friction = kind["friction"]
	material.bounce = kind["bounce"]
	body.physics_material_override = material
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	_add_box(body, size, kind["color"], Vector3.ZERO)
	body.position = piece_data["at"]
	body.rotation.y = deg_to_rad(piece_data["turn"])
	body.set_meta(&"color", kind["color"])
	# Asleep until something touches it, so a level looks the same however
	# long it is looked at before the first throw.
	body.sleeping = true
	return body


static func _add_box(parent: Node3D, size: Vector3, color: Color, at: Vector3) -> void:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = LookMaterials.flat(color)
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
