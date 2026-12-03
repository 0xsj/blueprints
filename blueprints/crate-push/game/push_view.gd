class_name PushView
extends Node3D
## Draws a board: its squares, the crates and the player, with the middle
## of the board at the origin and each square one unit across. It shows
## what it is given and moves things where it is told they went; it
## decides nothing.

## Seconds a thing takes to cross one square.
const _STEP_SECONDS := 0.08
const _MOST_SECONDS := 0.3

## When true things are put where they belong at once, for reduced motion.
var still := false

var _level: Dictionary = {}
var _tiles: Node3D
var _things: Node3D
var _player: Node3D
## Square to the crate standing on it.
var _crates: Dictionary = {}
## Square to the crate that filled the hole there.
var _sunk: Dictionary = {}


func _ready() -> void:
	_tiles = Node3D.new()
	add_child(_tiles)
	_things = Node3D.new()
	add_child(_things)


## Lays a board's squares and stands everything on them.
func build(board: PushBoard) -> void:
	_level = board.level
	for child in _tiles.get_children():
		child.free()
	var tiles: PackedInt32Array = _level["tiles"]
	for at in tiles.size():
		var where := PushDefinitions.place(_level, at)
		var made := PushFigures.tile(tiles[at], (where.x + where.y) % 2 == 1)
		if made != null:
			made.position = spot(where)
			_tiles.add_child(made)
	refresh(board)


## Puts the player and every crate where the board has them, at once: for
## a level just begun, and after a move is taken back.
func refresh(board: PushBoard) -> void:
	for child in _things.get_children():
		child.free()
	_crates.clear()
	_sunk.clear()
	_player = PushFigures.player()
	_player.position = spot(board.player())
	_things.add_child(_player)
	for where in board.crates():
		var made := PushFigures.crate()
		made.position = spot(where)
		PushFigures.set_home(made, board.tile(where) == PushDefinitions.Tile.TARGET)
		_things.add_child(made)
		_crates[PushDefinitions.square(_level, where)] = made
	for at: int in _level["holes"]:
		var where := PushDefinitions.place(_level, at)
		if board.is_filled(where):
			var made := PushFigures.crate()
			made.position = spot(where) + Vector3(0.0, PushFigures.SUNK, 0.0)
			_things.add_child(made)
			_sunk[at] = made


## Moves the player as a [code]moved[/code] event from the board says.
func show_moved(entry: Dictionary) -> void:
	var from: Vector2i = entry["from"]
	var to: Vector2i = entry["to"]
	var step := to - from
	_player.rotation.y = atan2(-float(step.x), -float(step.y))
	_slide(_player, spot(to), from.distance_to(to))


## Moves a crate as a [code]pushed[/code] event from the board says, and
## drops it into the hole when it fell.
func show_pushed(entry: Dictionary, board: PushBoard) -> void:
	var from: Vector2i = entry["from"]
	var to: Vector2i = entry["to"]
	var from_square := PushDefinitions.square(_level, from)
	var to_square := PushDefinitions.square(_level, to)
	var moved: Node3D = _crates.get(from_square)
	if moved == null:
		refresh(board)
		return
	_crates.erase(from_square)
	var tween := _slide(moved, spot(to), from.distance_to(to))
	if entry["fell"]:
		_sunk[to_square] = moved
		var bottom := spot(to) + Vector3(0.0, PushFigures.SUNK, 0.0)
		if tween == null:
			moved.position = bottom
		else:
			tween.tween_property(moved, "position", bottom, 0.12)
	else:
		_crates[to_square] = moved
		PushFigures.set_home(moved, board.tile(to) == PushDefinitions.Tile.TARGET)


## Where the middle of a square's floor is in the world.
func spot(where: Vector2i) -> Vector3:
	var width: int = _level.get("width", 1)
	var height: int = _level.get("height", 1)
	return Vector3(where.x - (width - 1) / 2.0, 0.0, where.y - (height - 1) / 2.0)


## How many squares across and down the board drawn is.
func board_size() -> Vector2i:
	return Vector2i(_level.get("width", 0), _level.get("height", 0))


func tile_count() -> int:
	return _tiles.get_child_count()


## Where each crate standing on the floor will be once it has stopped,
## as squares, for a test to compare with the board.
func crate_squares() -> Array:
	var squares := _crates.keys()
	squares.sort()
	return squares


func sunk_count() -> int:
	return _sunk.size()


## The square the player is drawn on or heading for.
func player_node() -> Node3D:
	return _player


## Slides a node to a place, taking longer the further it is. Returns the
## tween doing it, or null when it was put there at once.
func _slide(node: Node3D, to: Vector3, squares: float) -> Tween:
	if node.has_meta(&"tween"):
		var old: Tween = node.get_meta(&"tween")
		if old != null and old.is_valid():
			old.kill()
	if still or not is_inside_tree():
		node.position = to
		return null
	var tween := create_tween()
	var seconds := minf(_STEP_SECONDS * maxf(squares, 1.0), _MOST_SECONDS)
	tween.tween_property(node, "position", to, seconds)
	node.set_meta(&"tween", tween)
	return tween
