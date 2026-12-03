class_name PlacementGame
extends RefCounted
## One run of the placement game: an island, a hand of buildings, a score and
## the packs earned along the way. It has no nodes and reads no input; the
## scene calls it. The contract is contracts/behavior/placement-builder.md.

enum Phase { PLACING, CHOOSING, OVER }

const OFFER_COUNT := 2
const PHASE_NAMES: Array[String] = ["placing", "choosing", "over"]
const _MAX_SCORE := 1000000000
const _MAX_COUNT := 9999

var definitions: PlacementDefinitions:
	get:
		return _definitions

var map: IslandMap:
	get:
		return _map

var score: int:
	get:
		return _score

## Levels reached so far; each one grants a pack.
var level: int:
	get:
		return _level

var phase: Phase:
	get:
		return _phase

## The seed this run was created from.
var run_seed: int:
	get:
		return _run_seed

var _definitions: PlacementDefinitions
var _map: IslandMap
var _rng: SeededRng
var _run_seed: int = 0
var _score: int = 0
var _level: int = 0
var _phase: Phase = Phase.PLACING
var _pending_choices: int = 0
var _hand: Dictionary = {}
var _offers: Array[StringName] = []
var _placed: Array[Dictionary] = []
var _occupied: Dictionary = {}


## Starts a run on a generated island.
static func create(content: PlacementDefinitions, seed_value: int) -> PlacementGame:
	var rng := SeededRng.new(seed_value)
	var island := IslandMap.generate(content.map_width, content.map_height, rng)
	return _start(content, island, rng, seed_value)


## Starts a run on a given island, for fixtures and hand-made levels.
static func create_on(
	content: PlacementDefinitions, island: IslandMap, seed_value: int
) -> PlacementGame:
	return _start(content, island, SeededRng.new(seed_value), seed_value)


## Buildings in hand, as building id to count. Only ids with a count above
## zero appear, in definition order.
func hand() -> Dictionary:
	var copy := {}
	for id in _definitions.building_ids:
		if _hand.get(id, 0) > 0:
			copy[id] = _hand[id]
	return copy


func hand_count(building_id: StringName) -> int:
	return _hand.get(building_id, 0)


func hand_total() -> int:
	var total := 0
	for id: StringName in _hand:
		total += _hand[id]
	return total


## Placed buildings in order, each as {"id": StringName, "cell": Vector2i}.
func placed() -> Array[Dictionary]:
	return _placed.duplicate(true)


## The packs on offer while choosing, as pack dictionaries.
func offers() -> Array[Dictionary]:
	var listed: Array[Dictionary] = []
	for id in _offers:
		listed.append(_definitions.pack(id).duplicate(true))
	return listed


func previous_threshold() -> int:
	return _definitions.threshold_for(_level)


func next_threshold() -> int:
	return _definitions.threshold_for(_level + 1)


## What placing a building on a cell would score, without changing anything.
## The value is {"total": int, "parts": Array}, where each part has a label,
## points and the cells that earned them.
func preview(building_id: StringName, cell: Vector2i) -> Outcome:
	var refusal := _refusal(building_id, cell)
	if refusal != null:
		return refusal
	return Outcome.success(_score_at(_definitions.building(building_id), cell))


## Places a building from the hand. The value is the same as [method preview]
## plus "levels_gained".
func place(building_id: StringName, cell: Vector2i) -> Outcome:
	var refusal := _refusal(building_id, cell)
	if refusal != null:
		return refusal
	var result := _score_at(_definitions.building(building_id), cell)
	_hand[building_id] -= 1
	_occupied[cell] = _placed.size()
	_placed.append({"id": building_id, "cell": cell})
	_score += result["total"]

	var gained := 0
	while _score >= next_threshold():
		_level += 1
		gained += 1
	result["levels_gained"] = gained
	_pending_choices += gained
	_settle()
	return Outcome.success(result)


## Takes one of the offered packs into the hand.
func choose_pack(index: int) -> Outcome:
	if _phase != Phase.CHOOSING:
		return Outcome.failure(&"wrong_phase", "There is no pack to choose right now.")
	if index < 0 or index >= _offers.size():
		return Outcome.failure(&"invalid_choice", "That pack is not on offer.")
	var chosen := _definitions.pack(_offers[index])
	_add_to_hand(chosen["contents"])
	_pending_choices -= 1
	_offers.clear()
	_phase = Phase.PLACING
	_settle()
	return Outcome.success(chosen.duplicate(true))


## The highest-scoring placement available, as {"id", "cell", "total"}, or an
## empty dictionary when nothing can be placed. Ties go to the earlier
## building in definition order, then the earlier cell by row.
func best_placement() -> Dictionary:
	var best := {}
	if _phase != Phase.PLACING:
		return best
	for id in _definitions.building_ids:
		if _hand.get(id, 0) <= 0:
			continue
		var definition := _definitions.building(id)
		for y in _map.height:
			for x in _map.width:
				var cell := Vector2i(x, y)
				if not _can_stand(definition, cell):
					continue
				var total: int = _score_at(definition, cell)["total"]
				if best.is_empty() or total > best["total"]:
					best = {"id": id, "cell": cell, "total": total}
	return best


## Everything needed to continue this run later, as JSON values. Whole
## numbers that could exceed what JSON keeps exactly are written as text.
func to_dictionary() -> Dictionary:
	var hand_out := {}
	for id: StringName in _hand:
		if _hand[id] > 0:
			hand_out[String(id)] = _hand[id]
	var placed_out: Array[Dictionary] = []
	for entry in _placed:
		var cell: Vector2i = entry["cell"]
		placed_out.append({"id": String(entry["id"]), "x": cell.x, "y": cell.y})
	var offers_out: Array[String] = []
	for id in _offers:
		offers_out.append(String(id))
	return {
		"seed": str(_run_seed),
		"rows": Array(_map.to_rows()),
		"rng": _rng.snapshot(),
		"score": _score,
		"level": _level,
		"phase": PHASE_NAMES[_phase],
		"pending_choices": _pending_choices,
		"hand": hand_out,
		"offers": offers_out,
		"placed": placed_out,
	}


## Rebuilds a run from [method to_dictionary] output, after a trip through
## JSON or not. Anything that does not fit the given content is refused with
## [code]save_incompatible[/code]; nothing is repaired or guessed.
static func restore(content: PlacementDefinitions, data: Dictionary) -> Outcome:
	var reader := SaveReader.new(content)
	var game := reader.read(data)
	if game == null:
		return Outcome.failure(&"save_incompatible", reader.problem)
	return Outcome.success(game)


static func _start(
	content: PlacementDefinitions, island: IslandMap, rng: SeededRng, seed_value: int
) -> PlacementGame:
	var game := PlacementGame.new()
	game._definitions = content
	game._map = island
	game._rng = rng
	game._run_seed = seed_value
	game._add_to_hand(content.pack(content.starting_pack)["contents"])
	game._settle()
	return game


func _add_to_hand(contents: Dictionary) -> void:
	for id: StringName in contents:
		_hand[id] = _hand.get(id, 0) + contents[id]


## Moves to the phase the current state calls for.
func _settle() -> void:
	if _phase == Phase.OVER:
		return
	if _pending_choices > 0:
		if _phase != Phase.CHOOSING:
			_roll_offers()
		if _offers.is_empty():
			# No pack is eligible, so the level grants nothing.
			_pending_choices = 0
		else:
			_phase = Phase.CHOOSING
			return
	_phase = Phase.PLACING
	if hand_total() == 0 or not _has_legal_placement():
		_phase = Phase.OVER


func _roll_offers() -> void:
	var eligible: Array[StringName] = []
	for candidate in _definitions.packs:
		if candidate["offered"] and candidate["min_level"] <= _level:
			eligible.append(candidate["id"])
	_rng.shuffle(eligible)
	_offers = eligible.slice(0, OFFER_COUNT)


func _has_legal_placement() -> bool:
	for id: StringName in _hand:
		if _hand[id] <= 0:
			continue
		var definition := _definitions.building(id)
		for y in _map.height:
			for x in _map.width:
				if _can_stand(definition, Vector2i(x, y)):
					return true
	return false


func _can_stand(definition: BuildingDefinition, cell: Vector2i) -> bool:
	return not _occupied.has(cell) and definition.allows_terrain(_map.terrain_at(cell))


## The failure that stops this placement, or null when it is allowed.
func _refusal(building_id: StringName, cell: Vector2i) -> Outcome:
	if _phase != Phase.PLACING:
		return Outcome.failure(&"wrong_phase", "Nothing can be placed right now.")
	if not _definitions.has_building(building_id):
		return Outcome.failure(&"unknown_building", "There is no such building.")
	if _hand.get(building_id, 0) <= 0:
		return Outcome.failure(&"not_in_hand", "You have none of those left.")
	if not _map.contains(cell):
		return Outcome.failure(&"out_of_bounds", "That is off the map.")
	if _occupied.has(cell):
		return Outcome.failure(&"occupied", "Something is already built there.")
	var definition := _definitions.building(building_id)
	var terrain := _map.terrain_at(cell)
	if not definition.allows_terrain(terrain):
		return Outcome.failure(
			&"wrong_terrain",
			"%s cannot stand on %s." % [definition.display_name, IslandMap.TERRAIN_NAMES[terrain]],
			{"terrain": IslandMap.TERRAIN_NAMES[terrain]}
		)
	return null


func _score_at(definition: BuildingDefinition, cell: Vector2i) -> Dictionary:
	var parts: Array[Dictionary] = [
		{"label": definition.display_name, "points": definition.base, "cells": []}
	]
	var total := definition.base
	var reach := definition.radius * definition.radius
	for bonus in definition.bonuses:
		var matches: Array[Vector2i] = []
		var label: String
		if bonus["kind"] == &"terrain":
			label = String(bonus["target"]).capitalize()
			for dy in range(-definition.radius, definition.radius + 1):
				for dx in range(-definition.radius, definition.radius + 1):
					if (dx == 0 and dy == 0) or dx * dx + dy * dy > reach:
						continue
					var other := cell + Vector2i(dx, dy)
					if _map.contains(other) and _map.terrain_at(other) == bonus["terrain"]:
						matches.append(other)
		else:
			label = _definitions.building(bonus["target"]).display_name
			for entry in _placed:
				var offset: Vector2i = entry["cell"] - cell
				if entry["id"] == bonus["target"] and offset.length_squared() <= reach:
					matches.append(entry["cell"])
		var counted := matches.size()
		if bonus["limit"] > 0:
			counted = mini(counted, bonus["limit"])
		if counted == 0:
			continue
		var points: int = counted * bonus["points"]
		total += points
		parts.append({"label": label, "points": points, "count": counted, "cells": matches})
	return {"total": total, "parts": parts}


## Checks saved data field by field and builds the game it describes.
class SaveReader:
	var problem := ""
	var _content: PlacementDefinitions

	func _init(content: PlacementDefinitions) -> void:
		_content = content

	## The restored game, or null with [member problem] set.
	func read(data: Dictionary) -> PlacementGame:
		var game := PlacementGame.new()
		game._definitions = _content
		if not (_read_island(game, data) and _read_progress(game, data)):
			return null
		if not (_read_hand(game, data) and _read_offers(game, data) and _read_placed(game, data)):
			return null
		return game

	func _read_island(game: PlacementGame, data: Dictionary) -> bool:
		var rows: Variant = data.get("rows")
		if not (rows is Array) or not rows.all(func(row: Variant) -> bool: return row is String):
			return _refuse("rows must be a list of text rows")
		var island := IslandMap.from_rows(PackedStringArray(rows))
		if island.is_failure():
			return _refuse("rows: " + island.message())
		game._map = island.value()
		var seed_text: Variant = data.get("seed")
		if not (seed_text is String and seed_text.is_valid_int() and seed_text.length() <= 19):
			return _refuse("seed must be a whole number written as text")
		game._run_seed = seed_text.to_int()
		game._rng = SeededRng.new()
		var stream: Variant = data.get("rng")
		if not (stream is Dictionary and game._rng.restore(stream)):
			return _refuse("rng is not a saved random stream")
		return true

	func _read_progress(game: PlacementGame, data: Dictionary) -> bool:
		var score: Variant = _whole(data.get("score"), -_MAX_SCORE, _MAX_SCORE)
		var level: Variant = _whole(data.get("level"), 0, _MAX_COUNT)
		var pending: Variant = _whole(data.get("pending_choices"), 0, _MAX_COUNT)
		var phase := PHASE_NAMES.find(data.get("phase", ""))
		if score == null or level == null or pending == null or phase < 0:
			return _refuse("score, level, pending_choices or phase is missing or out of range")
		game._score = score
		game._level = level
		game._pending_choices = pending
		game._phase = phase as Phase
		return true

	func _read_hand(game: PlacementGame, data: Dictionary) -> bool:
		var hand: Variant = data.get("hand")
		if not (hand is Dictionary):
			return _refuse("hand must be an object")
		for key: Variant in hand:
			var count: Variant = _whole(hand[key], 1, _MAX_COUNT)
			if not (key is String) or not _content.has_building(StringName(key)) or count == null:
				return _refuse("hand has an unknown building or a bad count: %s" % key)
			game._hand[StringName(key)] = count
		return true

	func _read_offers(game: PlacementGame, data: Dictionary) -> bool:
		var offers: Variant = data.get("offers")
		if not (offers is Array) or offers.size() > OFFER_COUNT:
			return _refuse("offers must be a short list")
		for entry: Variant in offers:
			var pack := _content.pack(StringName(entry)) if entry is String else {}
			if pack.is_empty() or not pack["offered"] or game._offers.has(StringName(entry)):
				return _refuse("offers names a pack that cannot be offered: %s" % entry)
			game._offers.append(StringName(entry))
		var choosing := game._phase == Phase.CHOOSING
		if choosing != (not game._offers.is_empty()) or (choosing and game._pending_choices < 1):
			return _refuse("offers do not match the phase")
		return true

	func _read_placed(game: PlacementGame, data: Dictionary) -> bool:
		var placed: Variant = data.get("placed")
		if not (placed is Array) or placed.size() > game._map.width * game._map.height:
			return _refuse("placed must be a list no longer than the map")
		for entry: Variant in placed:
			if not (entry is Dictionary and entry.get("id") is String):
				return _refuse("placed has a malformed entry")
			var id := StringName(entry["id"])
			var x: Variant = _whole(entry.get("x"), 0, game._map.width - 1)
			var y: Variant = _whole(entry.get("y"), 0, game._map.height - 1)
			if not _content.has_building(id) or x == null or y == null:
				return _refuse("placed has an unknown building or a cell off the map")
			var cell := Vector2i(x, y)
			if game._occupied.has(cell) or not game._can_stand(_content.building(id), cell):
				return _refuse("placed has a building where none can stand: %s" % cell)
			game._occupied[cell] = game._placed.size()
			game._placed.append({"id": id, "cell": cell})
		return true

	func _refuse(reason: String) -> bool:
		problem = reason
		return false

	## A whole number in range, or null. JSON numbers arrive as floats.
	func _whole(value: Variant, lowest: int, highest: int) -> Variant:
		var is_number: bool = (
			value is int or (value is float and is_finite(value) and value == floorf(value))
		)
		if not is_number or int(value) < lowest or int(value) > highest:
			return null
		return int(value)
