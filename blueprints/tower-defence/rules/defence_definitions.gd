class_name DefenceDefinitions
extends RefCounted
## The game's content: the towers, the enemies, and the levels, each a map
## written as rows of letters with the waves that come down its path,
## checked on the way in. Lengths are squares of the map and times are
## seconds. The contract is contracts/behavior/tower-defence.md.

## What a square of a map is: ground a tower can stand on, the path, or
## something in the way of both.
enum Tile { GROUND, PATH, BLOCKED }

const MAX_LEVELS := 100
const MAX_WIDTH := 16
const MAX_HEIGHT := 9
const MAX_WAVES := 60
const MAX_GROUPS := 12
const MAX_TOWER_LEVELS := 5
const SYMBOLS := {
	".": Tile.GROUND,
	"x": Tile.BLOCKED,
	"#": Tile.PATH,
	"S": Tile.PATH,
	"E": Tile.PATH,
}
const _STEPS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

## What a tower sold gives back, as a share of all that was spent on it.
var refund: float = 0.7
## Gold for seeing a wave off.
var wave_bonus: int = 20
## Stars for a level held are three with at least this share of the lives
## left, two with at least the second, and otherwise one.
var three_star_lives: float = 0.8
var two_star_lives: float = 0.4

## Tower and enemy ids in file order.
var tower_ids: Array[StringName] = []
var enemy_ids: Array[StringName] = []
## Each level is a dictionary with: id (StringName), name (String), gold
## and lives (int), width and height (int), tiles (a PackedInt32Array of
## Tile, row by row from the top left), path (an Array[Vector2i], every
## square of the path from where enemies come in to what they are after)
## and waves (an Array of waves, each an Array of groups, each a
## dictionary with enemy (StringName), count (int), gap and delay (float,
## seconds between one and the next, and before the first) and tough
## (float, what their health is multiplied by)).
var levels: Array[Dictionary] = []

var _towers: Dictionary = {}
var _enemies: Dictionary = {}


static func load_file(path: String) -> Outcome:
	var loaded := DefinitionReader.load_json(path)
	if loaded.is_failure():
		return loaded
	return from_dictionary(loaded.value())


## Returns the definitions, or a failure whose details list every problem found.
static func from_dictionary(data: Variant) -> Outcome:
	if not (data is Dictionary):
		return Outcome.failure(DefinitionReader.INVALID, "Definitions must be an object.")
	var definitions := DefenceDefinitions.new()
	var reader := DefinitionReader.new()
	definitions._read(data, reader)
	return reader.outcome(definitions)


## The tower with this id, or an empty dictionary. A tower has: id
## (StringName), name and description (String), color (Color) and levels,
## an Array with a dictionary for the tower as built and for each upgrade
## after: cost (int), range (float), damage (float), cooldown (float),
## splash (float, how far from its target a shot also hurts, 0 for only
## the target), slow (float, what a target's speed is multiplied by, 1
## for no slowing) and slow_seconds (float).
func tower(id: StringName) -> Dictionary:
	return _towers.get(id, {})


## The enemy with this id, or an empty dictionary. An enemy has: id
## (StringName), name (String), health (float), speed (float, squares a
## second), bounty (int, gold for stopping it), lives (int, what it costs
## when it gets through), size (float) and color (Color).
func enemy(id: StringName) -> Dictionary:
	return _enemies.get(id, {})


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


## What the square at this column and row of a level is; anything off the
## map is blocked.
static func tile(level: Dictionary, at: Vector2i) -> Tile:
	var width: int = level["width"]
	if at.x < 0 or at.y < 0 or at.x >= width or at.y >= int(level["height"]):
		return Tile.BLOCKED
	return (level["tiles"] as PackedInt32Array)[at.y * width + at.x]


func _read(data: Dictionary, reader: DefinitionReader) -> void:
	var economy := reader.object(data, "economy", "definitions", false)
	refund = reader.number(economy, "refund", "economy", 0.0, 1.0, refund, false)
	wave_bonus = reader.whole(economy, "wave_bonus", "economy", 0, 10000, wave_bonus, false)
	three_star_lives = reader.number(
		economy, "three_star_lives", "economy", 0.0, 1.0, three_star_lives, false
	)
	two_star_lives = reader.number(
		economy, "two_star_lives", "economy", 0.0, 1.0, two_star_lives, false
	)
	if two_star_lives > three_star_lives:
		reader.problem("economy", "two_star_lives must not be more than three_star_lives")

	var listed := reader.list(data, "towers", "definitions")
	for index in listed.size():
		var where := "towers[%d]" % index
		_read_tower(reader.entry(listed[index], where), where, reader)
	listed = reader.list(data, "enemies", "definitions")
	for index in listed.size():
		var where := "enemies[%d]" % index
		_read_enemy(reader.entry(listed[index], where), where, reader)
	listed = reader.list(data, "levels", "definitions")
	if listed.size() > MAX_LEVELS:
		reader.problem("definitions", "levels must hold at most %d" % MAX_LEVELS)
		return
	for index in listed.size():
		var where := "levels[%d]" % index
		_read_level(reader.entry(listed[index], where), where, reader)


func _read_tower(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if _towers.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var stages: Array[Dictionary] = []
	var listed := reader.list(source, "levels", where)
	if listed.size() > MAX_TOWER_LEVELS:
		reader.problem(where, "levels must hold at most %d" % MAX_TOWER_LEVELS)
		return
	for index in listed.size():
		var spot := "%s.levels[%d]" % [where, index]
		var stage := reader.entry(listed[index], spot)
		if stage.is_empty():
			continue
		(
			stages
			. append(
				{
					"cost": reader.whole(stage, "cost", spot, 1, 100000, 1),
					"range": reader.number(stage, "range", spot, 0.5, 20.0, 2.0),
					"damage": reader.number(stage, "damage", spot, 0.0, 100000.0, 1.0),
					"cooldown": reader.number(stage, "cooldown", spot, 0.05, 60.0, 1.0),
					"splash": reader.number(stage, "splash", spot, 0.0, 20.0, 0.0, false),
					"slow": reader.number(stage, "slow", spot, 0.05, 1.0, 1.0, false),
					"slow_seconds":
					reader.number(stage, "slow_seconds", spot, 0.0, 60.0, 0.0, false),
				}
			)
		)
	_towers[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"description": reader.text(source, "description", where),
		"color": reader.color(source, "color", where, Color.WHITE),
		"levels": stages,
	}
	tower_ids.append(id)


func _read_enemy(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if _enemies.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	_enemies[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"health": reader.number(source, "health", where, 1.0, 1000000.0, 10.0),
		"speed": reader.number(source, "speed", where, 0.05, 20.0, 1.0),
		"bounty": reader.whole(source, "bounty", where, 0, 100000, 1),
		"lives": reader.whole(source, "lives", where, 1, 1000, 1, false),
		"size": reader.number(source, "size", where, 0.1, 2.0, 0.4, false),
		"color": reader.color(source, "color", where, Color.WHITE),
	}
	enemy_ids.append(id)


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
		"gold": reader.whole(source, "gold", where, 0, 1000000, 100, false),
		"lives": reader.whole(source, "lives", where, 1, 1000, 20, false),
		"waves": _read_waves(reader.list(source, "waves", where), where, reader),
	}
	if _read_rows(reader.list(source, "rows", where), level, where, reader):
		levels.append(level)


func _read_waves(listed: Array, where: String, reader: DefinitionReader) -> Array:
	var waves: Array = []
	if listed.size() > MAX_WAVES:
		reader.problem(where, "waves must hold at most %d" % MAX_WAVES)
		return waves
	for index in listed.size():
		var spot := "%s.waves[%d]" % [where, index]
		var groups: Array[Dictionary] = []
		var given: Variant = listed[index]
		if not (given is Array) or (given as Array).is_empty() or given.size() > MAX_GROUPS:
			reader.problem(spot, "a wave is a list of 1 to %d groups" % MAX_GROUPS)
			continue
		for group_index in (given as Array).size():
			var place := "%s[%d]" % [spot, group_index]
			var group := reader.entry(given[group_index], place)
			if group.is_empty():
				continue
			var enemy_id := StringName(reader.text(group, "enemy", place))
			if not _enemies.has(enemy_id):
				reader.problem(place, "unknown enemy '%s'" % enemy_id)
				continue
			(
				groups
				. append(
					{
						"enemy": enemy_id,
						"count": reader.whole(group, "count", place, 1, 200, 1),
						"gap": reader.number(group, "gap", place, 0.05, 60.0, 1.0, false),
						"delay": reader.number(group, "delay", place, 0.0, 600.0, 0.0, false),
						"tough": reader.number(group, "tough", place, 0.1, 100.0, 1.0, false),
					}
				)
			)
		waves.append(groups)
	return waves


## Reads a level's map into [param level]. Returns false, with the problem
## noted, for rows that are not a map with one path through it.
func _read_rows(rows: Array, level: Dictionary, where: String, reader: DefinitionReader) -> bool:
	if rows.is_empty():
		return false
	var height := rows.size()
	var width := (rows[0] as String).length() if rows[0] is String else 0
	if height > MAX_HEIGHT or width < 2 or width > MAX_WIDTH:
		reader.problem(
			where, "a map is at most %d squares wide and %d tall" % [MAX_WIDTH, MAX_HEIGHT]
		)
		return false
	var tiles := PackedInt32Array()
	var starts: Array[Vector2i] = []
	var ends: Array[Vector2i] = []
	var path_squares := 0
	for row in height:
		if not (rows[row] is String) or (rows[row] as String).length() != width:
			reader.problem("%s.rows[%d]" % [where, row], "every row must be %d letters" % width)
			return false
		for column in width:
			var letter: String = rows[row][column]
			if not SYMBOLS.has(letter):
				reader.problem("%s.rows[%d]" % [where, row], "unknown letter '%s'" % letter)
				return false
			tiles.append(SYMBOLS[letter])
			path_squares += 1 if SYMBOLS[letter] == Tile.PATH else 0
			if letter == "S":
				starts.append(Vector2i(column, row))
			elif letter == "E":
				ends.append(Vector2i(column, row))
	level["width"] = width
	level["height"] = height
	level["tiles"] = tiles
	level["path"] = [] as Array[Vector2i]
	if starts.size() != 1 or ends.size() != 1:
		reader.problem(where, "a map needs exactly one S and one E")
		return true
	level["path"] = _walk(level, starts[0], ends[0], where, reader)
	if not (level["path"] as Array).is_empty() and (level["path"] as Array).size() != path_squares:
		reader.problem(where, "some path squares are not on the way from S to E")
	return true


## The squares from [param from] to [param to] along the path, which has
## to be one line with no fork in it.
func _walk(
	level: Dictionary, from: Vector2i, to: Vector2i, where: String, reader: DefinitionReader
) -> Array[Vector2i]:
	var path: Array[Vector2i] = [from]
	var before := Vector2i(-9, -9)
	var at := from
	while at != to:
		var ways: Array[Vector2i] = []
		for step in _STEPS:
			var next := at + step
			if next != before and tile(level, next) == Tile.PATH:
				ways.append(next)
		if ways.size() != 1 or path.has(ways[0]):
			var fault := "stops" if ways.is_empty() else "forks or loops"
			reader.problem(where, "the path %s at column %d, row %d" % [fault, at.x, at.y])
			return [] as Array[Vector2i]
		before = at
		at = ways[0]
		path.append(at)
	return path
