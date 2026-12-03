class_name PushBoard
extends RefCounted
## One go at one level: where the player and the crates are, which holes
## have been filled, and how many moves it has taken. The same seed is not
## needed: nothing here is left to chance. The contract is
## contracts/behavior/crate-push.md.
##
## A state is a PackedInt32Array: the player's square, the filled holes as
## bits in the order the level lists its holes, and then the square of
## every crate still on the board, lowest first. The solver works on
## states alone, through [method advance], which is also what a move here
## is made by, so the two cannot disagree.

const _PLAYER := 0
const _FILLED := 1
const _CRATES := 2

var content: PushDefinitions
var level: Dictionary
var level_index := 0
var state := PackedInt32Array()
var moves := 0
var pushes := 0
var events := EventLog.new()

## What the board was before each move made, newest last, for undo: the
## state and the pushes counted by then.
var _before: Array = []


## A board of the level at [param index] of the content's levels.
static func create(definitions: PushDefinitions, index: int) -> PushBoard:
	var board := PushBoard.new()
	board.content = definitions
	board.level_index = clampi(index, 0, maxi(definitions.levels.size() - 1, 0))
	board.level = definitions.levels[board.level_index]
	board.state = start_state(board.level)
	return board


## The state a level begins in.
static func start_state(from: Dictionary) -> PackedInt32Array:
	var first := PackedInt32Array([from["player"], 0])
	var crates: PackedInt32Array = from["crates"]
	crates = crates.duplicate()
	crates.sort()
	first.append_array(crates)
	return first


## Whether every target of a level has a crate on it in this state.
static func solved(from: Dictionary, now: PackedInt32Array) -> bool:
	var tiles: PackedInt32Array = from["tiles"]
	var covered := 0
	for index in range(_CRATES, now.size()):
		covered += 1 if tiles[now[index]] == PushDefinitions.Tile.TARGET else 0
	return covered == int(from["targets"])


## The state after the player steps one square in [param direction], or an
## empty array when the way is blocked. [param told], when given, is filled
## in with what happened: slid (bool, the player went on across ice),
## pushed (bool), and for a push crate_from and crate_to (squares) and
## fell (bool, the crate went into a hole).
static func advance(
	from: Dictionary, now: PackedInt32Array, direction: Vector2i, told: Variant = null
) -> PackedInt32Array:
	var player := PushDefinitions.place(from, now[_PLAYER])
	var next := player + direction
	if not _is_floor(from, now, next):
		return PackedInt32Array()
	var after := now.duplicate()
	var next_square := PushDefinitions.square(from, next)
	var crate := _crate_at(after, next_square)
	var pushed := crate >= 0
	if pushed:
		var beyond := next + direction
		if not _takes_crate(from, after, beyond):
			return PackedInt32Array()
		# A crate goes on across ice until something stops it or it drops.
		while (
			_tile(from, after, beyond) == PushDefinitions.Tile.ICE
			and _takes_crate(from, after, beyond + direction)
		):
			beyond += direction
		var rests := PushDefinitions.square(from, beyond)
		var fell := _tile(from, after, beyond) == PushDefinitions.Tile.HOLE
		after.remove_at(crate)
		if fell:
			after[_FILLED] |= 1 << (from["holes"] as PackedInt32Array).find(rests)
		else:
			_add_crate(after, rests)
		if told is Dictionary:
			told["crate_from"] = next_square
			told["crate_to"] = rests
			told["fell"] = fell
	var stands := next
	while (
		_tile(from, after, stands) == PushDefinitions.Tile.ICE
		and _is_floor(from, after, stands + direction)
		and _crate_at(after, PushDefinitions.square(from, stands + direction)) < 0
	):
		stands += direction
	after[_PLAYER] = PushDefinitions.square(from, stands)
	if told is Dictionary:
		told["pushed"] = pushed
		told["slid"] = stands != next
	return after


## A state as one whole number, the same for the same state and for no
## other of the same level.
static func key(now: PackedInt32Array) -> int:
	var packed := now[_PLAYER] | (now[_FILLED] << 7)
	var shift := 15
	for index in range(_CRATES, now.size()):
		packed |= (now[index] + 1) << shift
		shift += 7
	return packed


func is_solved() -> bool:
	return solved(level, state)


func player() -> Vector2i:
	return PushDefinitions.place(level, state[_PLAYER])


## Where every crate still on the board is.
func crates() -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for index in range(_CRATES, state.size()):
		found.append(PushDefinitions.place(level, state[index]))
	return found


## Whether the hole at this square has had a crate pushed into it.
func is_filled(at: Vector2i) -> bool:
	var hole := (level["holes"] as PackedInt32Array).find(PushDefinitions.square(level, at))
	return hole >= 0 and state[_FILLED] & (1 << hole) != 0


## What the square at this column and row is, with anything off the board
## nothing at all. A hole is a hole whether or not it has been filled.
func tile(at: Vector2i) -> PushDefinitions.Tile:
	if at.x < 0 or at.y < 0 or at.x >= int(level["width"]) or at.y >= int(level["height"]):
		return PushDefinitions.Tile.VOID
	return (level["tiles"] as PackedInt32Array)[PushDefinitions.square(level, at)]


## How many crates stand on targets.
func crates_home() -> int:
	var home := 0
	for at in crates():
		home += 1 if tile(at) == PushDefinitions.Tile.TARGET else 0
	return home


## Steps the player one square. Fails with [code]over[/code] once the level
## is solved, [code]bad_direction[/code] for anything but one square up,
## down, left or right, and [code]blocked[/code] when a wall, a hole or a
## crate that cannot move is in the way. On success the value says what
## happened, as [method advance] tells it.
func move(direction: Vector2i) -> Outcome:
	if is_solved():
		return Outcome.failure(&"over", "The level is solved.")
	if not PushDefinitions.STEPS.values().has(direction):
		return Outcome.failure(&"bad_direction", "That is not a step.")
	var told := {}
	var after := advance(level, state, direction, told)
	if after.is_empty():
		return Outcome.failure(&"blocked", "Something is in the way.")
	_before.append([state, pushes])
	var from := player()
	state = after
	moves += 1
	events.add({"kind": &"moved", "from": from, "to": player(), "slid": told["slid"]})
	if told["pushed"]:
		pushes += 1
		(
			events
			. add(
				{
					"kind": &"pushed",
					"from": PushDefinitions.place(level, told["crate_from"]),
					"to": PushDefinitions.place(level, told["crate_to"]),
					"fell": told["fell"],
				}
			)
		)
	if is_solved():
		events.add({"kind": &"solved", "moves": moves, "stars": stars()})
	return Outcome.success(told)


## Whether there is a move to take back.
func can_undo() -> bool:
	return not _before.is_empty() and not is_solved()


## Takes back the last move, and its count. Fails with
## [code]nothing_to_undo[/code] at the start, and with [code]over[/code]
## once the level is solved.
func undo() -> Outcome:
	if is_solved():
		return Outcome.failure(&"over", "The level is solved.")
	if _before.is_empty():
		return Outcome.failure(&"nothing_to_undo", "No move has been made.")
	var kept: Array = _before.pop_back()
	state = kept[0]
	pushes = kept[1]
	moves -= 1
	events.add({"kind": &"undone"})
	return Outcome.success()


## Stars for the board as it stands: none unless it is solved, three for
## solving it within the level's par of moves, two for up to half as many
## again, and otherwise one.
func stars() -> int:
	if not is_solved():
		return 0
	var par: int = level["par"]
	if moves <= par:
		return 3
	return 2 if moves <= par + (par + 1) / 2 else 1


static func _tile(from: Dictionary, now: PackedInt32Array, at: Vector2i) -> int:
	if at.x < 0 or at.y < 0 or at.x >= int(from["width"]) or at.y >= int(from["height"]):
		return PushDefinitions.Tile.VOID
	var at_square := PushDefinitions.square(from, at)
	var found: int = (from["tiles"] as PackedInt32Array)[at_square]
	if found == PushDefinitions.Tile.HOLE:
		var hole := (from["holes"] as PackedInt32Array).find(at_square)
		if now[_FILLED] & (1 << hole) != 0:
			return PushDefinitions.Tile.FLOOR
	return found


## Whether the player could stand here, crates aside.
static func _is_floor(from: Dictionary, now: PackedInt32Array, at: Vector2i) -> bool:
	var found := _tile(from, now, at)
	return (
		found == PushDefinitions.Tile.FLOOR
		or found == PushDefinitions.Tile.TARGET
		or found == PushDefinitions.Tile.ICE
	)


## Whether a crate could be pushed onto this square: floor of any kind
## with no crate on it, or a hole to drop into.
static func _takes_crate(from: Dictionary, now: PackedInt32Array, at: Vector2i) -> bool:
	var found := _tile(from, now, at)
	if found == PushDefinitions.Tile.VOID or found == PushDefinitions.Tile.WALL:
		return false
	return _crate_at(now, PushDefinitions.square(from, at)) < 0


## Where in a state the crate on this square is, or -1.
static func _crate_at(now: PackedInt32Array, at_square: int) -> int:
	for index in range(_CRATES, now.size()):
		if now[index] == at_square:
			return index
	return -1


## Puts a crate into a state, keeping the crates in order.
static func _add_crate(now: PackedInt32Array, at_square: int) -> void:
	var index := _CRATES
	while index < now.size() and now[index] < at_square:
		index += 1
	now.insert(index, at_square)
