class_name ToppleDefinitions
extends RefCounted
## The game's content: the table, the ball, what each kind of block is made
## of, and the levels, checked on the way in. Lengths are metres, with the
## top of the table at height 0 and its middle at the origin; the thrower
## stands off its near side, towards positive z. The contract is
## contracts/behavior/block-topple.md.

## What a block is to the player: gold has to be knocked off the table,
## blue has to stay on it, and the rest are only in the way.
enum Role { PLAIN, GOLD, KEEP }

const MAX_LEVELS := 200
const MAX_PIECES := 80
const MAX_BALLS := 9
const ROLES: Array[String] = ["plain", "gold", "keep"]
## How near two faces have to be to count as touching, in metres.
const _TOUCH := 0.011

## The table's width, across the screen, and its depth, away from the
## thrower.
var table_width: float = 9.0
var table_depth: float = 3.4
## A block whose middle is lower than this has fallen off.
var fall_line: float = -1.0

var ball_radius: float = 0.38
var ball_mass: float = 5.0
## Where a ball is thrown from.
var throw_from := Vector3(0.0, 1.6, 9.0)
## Metres a second at no power and at full power.
var least_speed: float = 9.0
var most_speed: float = 20.0
## How far above level a ball is thrown, and how far to either side it
## can be turned, in degrees.
var lift_degrees: float = 14.0
var most_turn_degrees: float = 26.0

## Kind ids in file order.
var kind_ids: Array[StringName] = []
## Each level is a dictionary with: id (StringName), name (String), balls
## and par (int), pieces (an Array of dictionaries with kind (StringName),
## role (int, a Role), at (Vector3, the middle), size (Vector3) and turn
## (float, degrees about the upright)), and solution (an Array of Vector2,
## the turn and the power of each throw that clears it, which may be empty).
var levels: Array[Dictionary] = []

var _kinds: Dictionary = {}


static func load_file(path: String) -> Outcome:
	var loaded := DefinitionReader.load_json(path)
	if loaded.is_failure():
		return loaded
	return from_dictionary(loaded.value())


## Returns the definitions, or a failure whose details list every problem found.
static func from_dictionary(data: Variant) -> Outcome:
	if not (data is Dictionary):
		return Outcome.failure(DefinitionReader.INVALID, "Definitions must be an object.")
	var definitions := ToppleDefinitions.new()
	var reader := DefinitionReader.new()
	definitions._read(data, reader)
	return reader.outcome(definitions)


## The kind of block with this id, or an empty dictionary. A kind has: id
## (StringName), role (int, a Role), density (float, kilograms a cubic
## metre), friction and bounce (float, 0 to 1) and color (Color).
func kind(id: StringName) -> Dictionary:
	return _kinds.get(id, {})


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


## How many of a level's blocks have this role.
func count(level: Dictionary, role: Role) -> int:
	var total := 0
	for piece: Dictionary in level["pieces"]:
		total += 1 if piece["role"] == role else 0
	return total


func _read(data: Dictionary, reader: DefinitionReader) -> void:
	var table := reader.object(data, "table", "definitions", false)
	table_width = reader.number(table, "width", "table", 2.0, 40.0, table_width, false)
	table_depth = reader.number(table, "depth", "table", 2.0, 40.0, table_depth, false)
	fall_line = reader.number(table, "fall_line", "table", -50.0, -0.2, fall_line, false)

	var ball := reader.object(data, "ball", "definitions", false)
	ball_radius = reader.number(ball, "radius", "ball", 0.05, 2.0, ball_radius, false)
	ball_mass = reader.number(ball, "mass", "ball", 0.1, 1000.0, ball_mass, false)
	least_speed = reader.number(ball, "least_speed", "ball", 1.0, 100.0, least_speed, false)
	most_speed = reader.number(ball, "most_speed", "ball", 1.0, 100.0, most_speed, false)
	if most_speed < least_speed:
		reader.problem("ball", "most_speed must not be less than least_speed")
	lift_degrees = reader.number(ball, "lift_degrees", "ball", 0.0, 80.0, lift_degrees, false)
	most_turn_degrees = reader.number(
		ball, "most_turn_degrees", "ball", 1.0, 80.0, most_turn_degrees, false
	)
	if ball.has("from"):
		throw_from = _read_vector(ball["from"], "ball.from", reader, throw_from)

	var listed := reader.list(data, "kinds", "definitions")
	for index in listed.size():
		var where := "kinds[%d]" % index
		_read_kind(reader.entry(listed[index], where), where, reader)

	var stages := reader.list(data, "levels", "definitions")
	if stages.size() > MAX_LEVELS:
		reader.problem("definitions", "levels must hold at most %d" % MAX_LEVELS)
		return
	for index in stages.size():
		var where := "levels[%d]" % index
		_read_level(reader.entry(stages[index], where), where, reader)


func _read_kind(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if _kinds.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	_kinds[id] = {
		"id": id,
		"role": ROLES.find(reader.choice(source, "role", where, ROLES, ROLES[0], false)),
		"density": reader.number(source, "density", where, 0.5, 20000.0, 10.0),
		"friction": reader.number(source, "friction", where, 0.0, 1.0, 0.6, false),
		"bounce": reader.number(source, "bounce", where, 0.0, 1.0, 0.1, false),
		"color": reader.color(source, "color", where, Color.WHITE),
	}
	kind_ids.append(id)


func _read_level(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if level_index(id) >= 0:
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var pieces: Array[Dictionary] = []
	var listed := reader.list(source, "pieces", where)
	if listed.size() > MAX_PIECES:
		reader.problem(where, "pieces must hold at most %d" % MAX_PIECES)
		return
	for index in listed.size():
		var spot := "%s.pieces[%d]" % [where, index]
		var piece := _read_piece(reader.entry(listed[index], spot), spot, reader)
		if not piece.is_empty():
			pieces.append(piece)
	var balls := reader.whole(source, "balls", where, 1, MAX_BALLS, 3)
	var level := {
		"id": id,
		"name": reader.text(source, "name", where),
		"balls": balls,
		"par": reader.whole(source, "par", where, 1, balls, 1),
		"pieces": pieces,
		"solution": _read_solution(source, where, reader),
	}
	if count(level, Role.GOLD) == 0:
		reader.problem(where, "a level needs at least one gold block")
	if (level["solution"] as Array).size() > balls:
		reader.problem(where, "the solution throws more balls than the level gives")
	_check_standing(pieces, where, reader)
	levels.append(level)


func _read_piece(source: Dictionary, where: String, reader: DefinitionReader) -> Dictionary:
	if source.is_empty():
		return {}
	var kind_id := StringName(reader.text(source, "kind", where))
	if not _kinds.has(kind_id):
		reader.problem(where, "unknown kind '%s'" % kind_id)
		return {}
	var size := _read_vector(source.get("size"), where + ".size", reader, Vector3.ONE)
	var foot := _read_vector(source.get("at"), where + ".at", reader, Vector3.ZERO)
	if size.x < 0.1 or size.y < 0.1 or size.z < 0.1 or maxf(size.x, maxf(size.y, size.z)) > 10.0:
		reader.problem(where, "each side of size must be from 0.1 to 10")
		return {}
	var turn := reader.number(source, "turn", where, -180.0, 180.0, 0.0, false)
	# A block is written by the middle of its underside, which is where a
	# level's author thinks of it standing.
	var middle := foot + Vector3(0.0, size.y / 2.0, 0.0)
	var reach := Vector2(size.x, size.z).length() / 2.0 if turn != 0.0 else 0.0
	var half := Vector2(maxf(size.x / 2.0, reach), maxf(size.z / 2.0, reach))
	if foot.y < 0.0:
		reader.problem(where, "a block cannot start below the table top")
	if absf(middle.x) + half.x > table_width / 2.0 or absf(middle.z) + half.y > table_depth / 2.0:
		reader.problem(where, "a block must start wholly on the table")
	return {
		"kind": kind_id,
		"role": _kinds[kind_id]["role"],
		"at": middle,
		"size": size,
		"turn": turn,
	}


func _read_solution(source: Dictionary, where: String, reader: DefinitionReader) -> Array:
	var throws: Array = []
	var listed := reader.list(source, "solution", where, false, true)
	for index in listed.size():
		var spot := "%s.solution[%d]" % [where, index]
		var pair: Variant = listed[index]
		if not (pair is Array) or (pair as Array).size() != 2:
			reader.problem(spot, "a throw is written as [turn, power]")
			continue
		var held := {"turn": pair[0], "power": pair[1]}
		throws.append(
			Vector2(
				reader.number(held, "turn", spot, -1.0, 1.0, 0.0),
				reader.number(held, "power", spot, 0.0, 1.0, 0.0)
			)
		)
	return throws


## Every block has to start at rest: on the table or on another block, and
## inside none. Blocks that are turned are not checked against the others.
func _check_standing(pieces: Array[Dictionary], where: String, reader: DefinitionReader) -> void:
	for index in pieces.size():
		var piece := pieces[index]
		if piece["turn"] != 0.0:
			continue
		var box := _box(piece)
		var held := box.position.y < _TOUCH
		for other_index in pieces.size():
			var other := pieces[other_index]
			if other_index == index or other["turn"] != 0.0:
				continue
			var under := _box(other)
			if box.grow(-_TOUCH).intersects(under.grow(-_TOUCH)):
				if other_index > index:
					reader.problem(
						where, "pieces %d and %d start inside each other" % [index, other_index]
					)
				continue
			var rests := absf(under.end.y - box.position.y) < _TOUCH
			var over := (
				box.position.x < under.end.x - _TOUCH
				and box.end.x > under.position.x + _TOUCH
				and box.position.z < under.end.z - _TOUCH
				and box.end.z > under.position.z + _TOUCH
			)
			held = held or (rests and over)
		if not held:
			reader.problem(where, "piece %d starts in the air" % index)


static func _box(piece: Dictionary) -> AABB:
	var size: Vector3 = piece["size"]
	return AABB(piece["at"] - size / 2.0, size)


## Three numbers as a vector, or [param fallback] with a problem noted.
func _read_vector(
	value: Variant, where: String, reader: DefinitionReader, fallback: Vector3
) -> Vector3:
	if not (value is Array) or (value as Array).size() != 3:
		reader.problem(where, "must be three numbers")
		return fallback
	var held := {"x": value[0], "y": value[1], "z": value[2]}
	return Vector3(
		reader.number(held, "x", where, -100.0, 100.0, 0.0),
		reader.number(held, "y", where, -100.0, 100.0, 0.0),
		reader.number(held, "z", where, -100.0, 100.0, 0.0)
	)
