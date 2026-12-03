class_name RunnerDefinitions
extends RefCounted
## The game's content: the track, how the runner moves, what things are
## worth, and the chunks of track a run is laid from, checked on the way
## in. The contract is contracts/behavior/lane-runner.md.

## What one place in a row of track holds.
enum Cell { EMPTY, BLOCK, HURDLE, BEAM, COIN, SHIELD, MAGNET }

const MIN_LANES := 2
const MAX_LANES := 5
const MAX_ROWS := 40
const MAX_CHUNKS := 200
const MAX_DISTANCE := 1000000
const MAX_UPGRADES := 20
const MAX_LEVELS := 10
const MAX_COST := 1000000
## What an upgrade can add to: the seconds a shield or a magnet lasts, the
## points a coin is worth, and the seconds of shield a run begins with.
const EFFECTS: Array[String] = ["shield_seconds", "magnet_seconds", "coin_points", "head_start"]
## The letter each cell is written with in a chunk's rows.
const SYMBOLS := {
	".": Cell.EMPTY,
	"#": Cell.BLOCK,
	"-": Cell.HURDLE,
	"=": Cell.BEAM,
	"o": Cell.COIN,
	"S": Cell.SHIELD,
	"M": Cell.MAGNET,
}

var lanes: int = 3
## Metres from the middle of one lane to the middle of the next.
var lane_width: float = 2.0
## Metres from one row of track to the next.
var row_spacing: float = 8.0
## Metres of empty track a run begins with.
var start_clear: float = 30.0
## Empty rows laid between one chunk and the next.
var chunk_gap: int = 1

## Metres a second at the start, the most it reaches, and how much faster
## it gets for every metre run.
var start_speed: float = 9.0
var max_speed: float = 20.0
var speed_gain: float = 0.01
## Seconds to cross from one lane to the next, to be in the air, and to
## stay down in a slide.
var lane_seconds: float = 0.14
var jump_seconds: float = 0.6
var slide_seconds: float = 0.6
## How high a jump goes at its top, and how high a hurdle is, in metres.
var jump_height: float = 1.8
var hurdle_height: float = 0.7

var coin_points: int = 5
var metre_points: int = 1
var shield_seconds: float = 8.0
var magnet_seconds: float = 8.0

## Each chunk is a dictionary with: id (StringName), min_distance (int),
## weight (int) and rows (an Array of rows, each an Array[int] of Cell, one
## for each lane, left to right, nearest row first).
var chunks: Array[Dictionary] = []
## Upgrade ids in file order.
var upgrade_ids: Array[StringName] = []

var _upgrades: Dictionary = {}


static func load_file(path: String) -> Outcome:
	var loaded := DefinitionReader.load_json(path)
	if loaded.is_failure():
		return loaded
	return from_dictionary(loaded.value())


## Returns the definitions, or a failure whose details list every problem found.
static func from_dictionary(data: Variant) -> Outcome:
	if not (data is Dictionary):
		return Outcome.failure(DefinitionReader.INVALID, "Definitions must be an object.")
	var definitions := RunnerDefinitions.new()
	var reader := DefinitionReader.new()
	definitions._read(data, reader)
	return reader.outcome(definitions)


## The chunk with this id, or an empty dictionary.
func chunk(id: StringName) -> Dictionary:
	for candidate in chunks:
		if candidate["id"] == id:
			return candidate
	return {}


## The upgrade with this id, or an empty dictionary. An upgrade has: id
## (StringName), name and description (String), effect (StringName, one of
## EFFECTS), amount (float, what each level adds) and costs (Array[int],
## the price of each level in turn).
func upgrade(id: StringName) -> Dictionary:
	return _upgrades.get(id, {})


## The speed, in metres a second, once [param distance] metres have been run.
func speed_at(distance: float) -> float:
	return minf(max_speed, start_speed + speed_gain * maxf(distance, 0.0))


func _read(data: Dictionary, reader: DefinitionReader) -> void:
	var track := reader.object(data, "track", "definitions", false)
	lanes = reader.whole(track, "lanes", "track", MIN_LANES, MAX_LANES, lanes, false)
	lane_width = reader.number(track, "lane_width", "track", 0.5, 10.0, lane_width, false)
	row_spacing = reader.number(track, "row_spacing", "track", 1.0, 100.0, row_spacing, false)
	start_clear = reader.number(track, "start_clear", "track", 0.0, 1000.0, start_clear, false)
	chunk_gap = reader.whole(track, "chunk_gap", "track", 0, 10, chunk_gap, false)

	var runner := reader.object(data, "runner", "definitions", false)
	start_speed = reader.number(runner, "start_speed", "runner", 1.0, 100.0, start_speed, false)
	max_speed = reader.number(runner, "max_speed", "runner", 1.0, 100.0, max_speed, false)
	if max_speed < start_speed:
		reader.problem("runner", "max_speed must not be less than start_speed")
	speed_gain = reader.number(runner, "speed_gain", "runner", 0.0, 10.0, speed_gain, false)
	lane_seconds = reader.number(runner, "lane_seconds", "runner", 0.02, 2.0, lane_seconds, false)
	jump_seconds = reader.number(runner, "jump_seconds", "runner", 0.1, 5.0, jump_seconds, false)
	slide_seconds = reader.number(runner, "slide_seconds", "runner", 0.1, 5.0, slide_seconds, false)
	jump_height = reader.number(runner, "jump_height", "runner", 0.1, 20.0, jump_height, false)
	hurdle_height = reader.number(
		runner, "hurdle_height", "runner", 0.05, 20.0, hurdle_height, false
	)
	if hurdle_height >= jump_height:
		reader.problem("runner", "hurdle_height must be less than jump_height")

	var scoring := reader.object(data, "scoring", "definitions", false)
	coin_points = reader.whole(scoring, "coin", "scoring", 0, 1000, coin_points, false)
	metre_points = reader.whole(scoring, "metre", "scoring", 0, 1000, metre_points, false)

	var pickups := reader.object(data, "pickups", "definitions", false)
	shield_seconds = reader.number(
		pickups, "shield_seconds", "pickups", 0.5, 120.0, shield_seconds, false
	)
	magnet_seconds = reader.number(
		pickups, "magnet_seconds", "pickups", 0.5, 120.0, magnet_seconds, false
	)

	var sold := reader.list(data, "upgrades", "definitions", false, true)
	if sold.size() > MAX_UPGRADES:
		reader.problem("definitions", "upgrades must hold at most %d" % MAX_UPGRADES)
		sold = []
	for index in sold.size():
		var where := "upgrades[%d]" % index
		_read_upgrade(reader.entry(sold[index], where), where, reader)

	var listed := reader.list(data, "chunks", "definitions")
	if listed.size() > MAX_CHUNKS:
		reader.problem("definitions", "chunks must hold at most %d" % MAX_CHUNKS)
		return
	for index in listed.size():
		var where := "chunks[%d]" % index
		_read_chunk(reader.entry(listed[index], where), where, reader)
	var from_the_start := false
	for candidate in chunks:
		from_the_start = from_the_start or candidate["min_distance"] == 0
	if not chunks.is_empty() and not from_the_start:
		reader.problem("definitions", "at least one chunk must have min_distance 0")


func _read_chunk(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if not chunk(id).is_empty():
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var rows: Array = []
	var listed := reader.list(source, "rows", where)
	if listed.size() > MAX_ROWS:
		reader.problem(where, "rows must hold at most %d" % MAX_ROWS)
		return
	for index in listed.size():
		var cells := _read_row(listed[index], "%s.rows[%d]" % [where, index], reader)
		if not cells.is_empty():
			rows.append(cells)
	var entry := {
		"id": id,
		"min_distance": reader.whole(source, "min_distance", where, 0, MAX_DISTANCE, 0, false),
		"weight": reader.whole(source, "weight", where, 1, 100, 1, false),
		"rows": rows,
	}
	chunks.append(entry)


func _read_upgrade(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if _upgrades.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var costs: Array[int] = []
	var listed := reader.list(source, "costs", where)
	if listed.size() > MAX_LEVELS:
		reader.problem(where, "costs must hold at most %d" % MAX_LEVELS)
		return
	for index in listed.size():
		var priced := {"cost": listed[index]}
		costs.append(reader.whole(priced, "cost", "%s.costs[%d]" % [where, index], 1, MAX_COST, 1))
	_upgrades[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"description": reader.text(source, "description", where),
		"effect": StringName(reader.choice(source, "effect", where, EFFECTS, EFFECTS[0])),
		"amount": reader.number(source, "amount", where, 0.01, 1000.0, 1.0, false),
		"costs": costs,
	}
	upgrade_ids.append(id)


## One row as cells, or nothing when it is not a row: it must be a string
## with one known letter for each lane, and leave at least one lane that is
## not a block.
func _read_row(value: Variant, where: String, reader: DefinitionReader) -> Array[int]:
	var cells: Array[int] = []
	if not (value is String) or (value as String).length() != lanes:
		reader.problem(where, "a row must be a string of %d letters" % lanes)
		return cells
	var open := false
	for letter: String in (value as String).split(""):
		if not SYMBOLS.has(letter):
			reader.problem(where, "unknown letter '%s'" % letter)
			return [] as Array[int]
		cells.append(SYMBOLS[letter])
		open = open or SYMBOLS[letter] != Cell.BLOCK
	if not open:
		reader.problem(where, "a row must leave a lane that is not blocked")
		return [] as Array[int]
	return cells
