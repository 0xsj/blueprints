class_name MergeView
extends Node3D
## Draws the board: a tray of squares with a token on each that holds
## something. A token is a disc in its chain's colour, taller and paler
## the higher its tier, with the tier written on it, so that two alike
## can be told at a glance. Return your own models from [method token] to
## replace them. It shows what it is given; it decides nothing.

const _TRAY := Color("#8a6f4d")
const _SQUARE := Color("#f1e6cf")
const _SQUARE_OTHER := Color("#e8dbbf")
const _MARK := Color(1.0, 1.0, 1.0, 0.55)
const _INK := Color("#1f2933")
## How far above the board a token rides while it is dragged.
const _LIFT := 0.5

## When true nothing bursts, for reduced motion.
var still := false

var _content: MergeDefinitions
var _tray: Node3D
var _token_parent: Node3D
var _effects: Node3D
var _mark: MeshInstance3D
## Square number to the token on it.
var _tokens: Dictionary = {}
var _lifted := -1


func _ready() -> void:
	_token_parent = Node3D.new()
	add_child(_token_parent)
	_effects = Node3D.new()
	add_child(_effects)
	_mark = _add_box(self, Vector3(0.96, 0.03, 0.96), Color.WHITE, Vector3.ZERO)
	(_mark.mesh as BoxMesh).material = LookMaterials.translucent(_MARK)
	_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mark.visible = false


## A token for a thing of this colour and tier.
static func token(color: Color, tier: int) -> Node3D:
	var node := Node3D.new()
	var height := 0.16 + 0.05 * tier
	var body := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.36
	disc.bottom_radius = 0.4
	disc.height = height
	disc.radial_segments = 24
	disc.rings = 1
	disc.material = LookMaterials.flat(color.lightened(clampf((tier - 1) * 0.07, 0.0, 0.6)))
	body.mesh = disc
	body.position.y = height / 2.0
	node.add_child(body)
	var number := Label3D.new()
	number.text = str(tier)
	number.font_size = 96
	number.pixel_size = 0.005
	number.modulate = _INK
	number.outline_size = 0
	number.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	number.no_depth_test = true
	number.position.y = height + 0.22
	node.add_child(number)
	return node


## Lays the tray for this content, with nothing on it.
func build(content: MergeDefinitions) -> void:
	_content = content
	if _tray != null:
		_tray.free()
	_tray = Node3D.new()
	add_child(_tray)
	move_child(_tray, 0)
	var size := Vector3(content.columns + 0.5, 0.3, content.rows + 0.5)
	_add_box(_tray, size, _TRAY, Vector3(0.0, -0.2, 0.0))
	for row in content.rows:
		for column in content.columns:
			var colour := _SQUARE_OTHER if (row + column) % 2 == 1 else _SQUARE
			var at := spot(Vector2i(column, row)) + Vector3(0.0, -0.03, 0.0)
			_add_box(_tray, Vector3(0.94, 0.06, 0.94), colour, at)


## Puts a token on every square that holds something, in place of
## whatever was drawn.
func refresh(game: MergeGame) -> void:
	for child in _token_parent.get_children():
		child.free()
	_tokens.clear()
	_lifted = -1
	for index in game.cells.size():
		var cell := game.cells[index]
		if cell.is_empty():
			continue
		var colour: Color = _content.chain(cell["chain"])["color"]
		var made := token(colour, cell["tier"])
		made.position = spot(Vector2i(index % _content.columns, index / _content.columns))
		_token_parent.add_child(made)
		_tokens[index] = made


## Lifts the token on a square to be dragged. Returns whether there was
## one.
func lift(at: Vector2i) -> bool:
	var index := at.y * _content.columns + at.x
	if not _tokens.has(index):
		return false
	_lifted = index
	(_tokens[index] as Node3D).position.y = _LIFT
	return true


## Carries the lifted token to a place in the world, kept above the board.
func carry(to: Vector3) -> void:
	if _lifted >= 0 and _tokens.has(_lifted):
		(_tokens[_lifted] as Node3D).position = Vector3(to.x, _LIFT, to.z)


func is_lifting() -> bool:
	return _lifted >= 0


## Marks a square as chosen, or no square for one off the board.
func mark(at: Vector2i) -> void:
	var on_board := (
		_content != null
		and at.x >= 0
		and at.y >= 0
		and at.x < _content.columns
		and at.y < _content.rows
	)
	_mark.visible = on_board
	if on_board:
		_mark.position = spot(at) + Vector3(0.0, 0.02, 0.0)


func mark_shown() -> bool:
	return _mark.visible


## A burst where two things merged, or one was handed over.
func burst(at: Vector2i, color: Color) -> void:
	if still or not is_inside_tree():
		return
	var particles := LookEffects.burst(color, 0.4, 2.0)
	particles.position = spot(at) + Vector3(0.0, 0.4, 0.0)
	_effects.add_child(particles)
	particles.emitting = true


## Where the middle of a square is in the world.
func spot(at: Vector2i) -> Vector3:
	var columns: int = _content.columns if _content != null else 1
	var rows: int = _content.rows if _content != null else 1
	return Vector3(at.x - (columns - 1) / 2.0, 0.0, at.y - (rows - 1) / 2.0)


## Where on the board's plane a point of the screen is, as this camera
## sees it.
static func point_at(camera: Camera3D, screen: Vector2) -> Vector3:
	var from := camera.project_ray_origin(screen)
	var along := camera.project_ray_normal(screen)
	if absf(along.y) < 0.0001:
		return Vector3.ZERO
	return from + along * (-from.y / along.y)


## The square under a point on the screen. It may be off the board.
func square_at(camera: Camera3D, screen: Vector2) -> Vector2i:
	var hit := point_at(camera, screen)
	return Vector2i(
		roundi(hit.x + (_content.columns - 1) / 2.0), roundi(hit.z + (_content.rows - 1) / 2.0)
	)


func token_count() -> int:
	return _tokens.size()


## The token on a square, for a test to look at, or null.
func token_at(at: Vector2i) -> Node3D:
	return _tokens.get(at.y * _content.columns + at.x)


static func _add_box(parent: Node3D, size: Vector3, color: Color, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = LookMaterials.flat(color)
	instance.mesh = mesh
	instance.position = at
	parent.add_child(instance)
	return instance
