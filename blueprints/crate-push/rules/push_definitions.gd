class_name PushDefinitions
extends RefCounted
## The game's content: the levels, each a small board written as rows of
## letters, checked on the way in. The contract is
## contracts/behavior/crate-push.md.

## What a square of the board is. A hole is floor once a crate has been
## pushed into it.
enum Tile { VOID, WALL, FLOOR, TARGET, ICE, HOLE }

const MAX_LEVELS := 200
const MAX_WIDTH := 12
const MAX_HEIGHT := 8
## A board's state is packed into one whole number for the solver, which
## is what these two are held to.
const MAX_CRATES := 6
const MAX_HOLES := 8
const MAX_PAR := 999
## The letter each square is written with: nothing at all, a wall, floor,
## a target, ice and a hole; then the player, a crate, and each of those
## two standing on a target.
const SYMBOLS := {
	"_": Tile.VOID,
	"#": Tile.WALL,
	".": Tile.FLOOR,
	"x": Tile.TARGET,
	"~": Tile.ICE,
	"o": Tile.HOLE,
	"p": Tile.FLOOR,
	"c": Tile.FLOOR,
	"P": Tile.TARGET,
	"C": Tile.TARGET,
}
## The letters a solution is written with, and the step each one is.
const STEPS := {
	"U": Vector2i.UP,
	"D": Vector2i.DOWN,
	"L": Vector2i.LEFT,
	"R": Vector2i.RIGHT,
}

## Each level is a dictionary with: id (StringName), name (String), par
## (int, the moves three stars allow), width and height (int), tiles (a
## PackedInt32Array of Tile, row by row from the top left), player (int,
## the square the player starts on, counted the same way), crates (a
## PackedInt32Array of squares, in order), holes (a PackedInt32Array of
## the squares that are holes, in order), targets (int, how many) and
## solution (String, a way to solve it written in the letters of STEPS,
## which may be empty).
var levels: Array[Dictionary] = []


static func load_file(path: String) -> Outcome:
	var loaded := DefinitionReader.load_json(path)
	if loaded.is_failure():
		return loaded
	return from_dictionary(loaded.value())


## Returns the definitions, or a failure whose details list every problem found.
static func from_dictionary(data: Variant) -> Outcome:
	if not (data is Dictionary):
		return Outcome.failure(DefinitionReader.INVALID, "Definitions must be an object.")
	var definitions := PushDefinitions.new()
	var reader := DefinitionReader.new()
	definitions._read(data, reader)
	return reader.outcome(definitions)


## Where the level with this id is in [member levels], or -1.
func level_index(id: StringName) -> int:
	for index in levels.size():
		if levels[index]["id"] == id:
			return index
	return -1


## Every level's id, in the order they are played.
func level_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for level in levels:
		ids.append(level["id"])
	return ids


## The square at this column and row of a level, counted from the top left.
static func square(level: Dictionary, at: Vector2i) -> int:
	return at.y * int(level["width"]) + at.x


## The column and row of a square.
static func place(level: Dictionary, at: int) -> Vector2i:
	var width: int = level["width"]
	return Vector2i(at % width, at / width)


func _read(data: Dictionary, reader: DefinitionReader) -> void:
	var listed := reader.list(data, "levels", "definitions")
	if listed.size() > MAX_LEVELS:
		reader.problem("definitions", "levels must hold at most %d" % MAX_LEVELS)
		return
	for index in listed.size():
		var where := "levels[%d]" % index
		_read_level(reader.entry(listed[index], where), where, reader)


func _read_level(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if level_index(id) >= 0:
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var level := {
		"id": id,
		"name": reader.text(source, "name", where),
		"par": reader.whole(source, "par", where, 1, MAX_PAR, 1),
		"solution": _read_solution(source, where, reader),
	}
	if _read_rows(reader.list(source, "rows", where), level, where, reader):
		levels.append(level)


func _read_solution(source: Dictionary, where: String, reader: DefinitionReader) -> String:
	var given: Variant = source.get("solution", "")
	if not (given is String):
		reader.problem(where, "solution must be a string")
		return ""
	var written: String = given
	for letter in written:
		if not STEPS.has(letter):
			reader.problem(where, "solution may only hold the letters U, D, L and R")
			return ""
	return written


## Reads a level's board into [param level]. Returns false, with the
## problem noted, for rows that are not a board.
func _read_rows(rows: Array, level: Dictionary, where: String, reader: DefinitionReader) -> bool:
	if rows.is_empty():
		return false
	var height := rows.size()
	var width := (rows[0] as String).length() if rows[0] is String else 0
	if height > MAX_HEIGHT or width < 1 or width > MAX_WIDTH:
		reader.problem(
			where, "a board is at most %d squares wide and %d tall" % [MAX_WIDTH, MAX_HEIGHT]
		)
		return false
	var tiles := PackedInt32Array()
	var crates := PackedInt32Array()
	var holes := PackedInt32Array()
	var players := PackedInt32Array()
	var targets := 0
	for row in height:
		if not (rows[row] is String) or (rows[row] as String).length() != width:
			reader.problem("%s.rows[%d]" % [where, row], "every row must be %d letters" % width)
			return false
		for column in width:
			var letter: String = rows[row][column]
			if not SYMBOLS.has(letter):
				reader.problem("%s.rows[%d]" % [where, row], "unknown letter '%s'" % letter)
				return false
			var at := tiles.size()
			var tile: int = SYMBOLS[letter]
			tiles.append(tile)
			targets += 1 if tile == Tile.TARGET else 0
			if tile == Tile.HOLE:
				holes.append(at)
			if letter == "p" or letter == "P":
				players.append(at)
			elif letter == "c" or letter == "C":
				crates.append(at)
	if players.size() != 1:
		reader.problem(where, "a board needs exactly one player, written p or P")
	if targets < 1:
		reader.problem(where, "a board needs at least one target, written x")
	if crates.size() < targets:
		reader.problem(where, "a board needs a crate for every target")
	if crates.size() > MAX_CRATES:
		reader.problem(where, "a board holds at most %d crates" % MAX_CRATES)
	if holes.size() > MAX_HOLES:
		reader.problem(where, "a board holds at most %d holes" % MAX_HOLES)
	level["width"] = width
	level["height"] = height
	level["tiles"] = tiles
	level["player"] = players[0] if not players.is_empty() else 0
	level["crates"] = crates
	level["holes"] = holes
	level["targets"] = targets
	return true
