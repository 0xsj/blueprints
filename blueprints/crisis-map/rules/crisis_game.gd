class_name CrisisGame
extends RefCounted
## One fire season on a map of regions. Fires start, grow, spread downwind and
## burn out; the player sends crews, cuts firebreaks, drops water and buys
## upgrades to keep the towns standing. The scene calls [method step] once per
## simulation tick. The contract is contracts/behavior/crisis-map.md.

enum Phase { PLAYING, WON, LOST }

const PHASE_NAMES: Array[String] = ["playing", "won", "lost"]

## Numbers a scenario sets under "stats", with the range each may take.
const STAT_RANGES := {
	&"growth": Vector2(0.0, 1.0),
	&"crew_power": Vector2(0.0, 1.0),
	&"spread": Vector2(0.0, 1.0),
	&"burn_rate": Vector2(0.0, 100.0),
	&"income": Vector2(0.0, 100.0),
	&"firebreak": Vector2(0.0, 1.0),
	&"drop_power": Vector2(0.0, 1.0),
	&"wind_bonus": Vector2(0.0, 5.0),
}
## Numbers that come from the scenario itself and can also be modified.
const SCENARIO_STATS: Array[StringName] = [&"crews", &"firebreak_cost", &"drop_cost"]

const IGNITION_HEAT := 0.3
const SPREAD_HEAT := 0.2
const MAX_FEED := 60
const _MAX_BUDGET := 1000000.0

var definitions: CrisisDefinitions:
	get:
		return _definitions

var map: HexMap:
	get:
		return _map

var tick: int:
	get:
		return _tick

var phase: Phase:
	get:
		return _phase

## Money available, in whole units.
var budget: int:
	get:
		return int(floor(_budget))

## Index into HexMap.DIRECTIONS that the wind blows toward.
var wind: int:
	get:
		return _wind

var run_seed: int:
	get:
		return _run_seed

## How many entries have been added to the feed since this object was made.
## The feed keeps only the most recent, so the scene notes this before doing
## something and asks [method feed_since] for what that reported.
## True in a dispatch season, where crews drive out from a station and back
## and are no use while on the road.
var dispatch: bool:
	get:
		return _travel > 0

## The region crews set out from in a dispatch season, else HexMap.NONE.
var station: int:
	get:
		return _station

var reported: int:
	get:
		return _feed.total

var _definitions: CrisisDefinitions
var _map: HexMap
var _rng: SeededRng
var _run_seed := 0
var _tick := 0
var _phase: Phase = Phase.PLAYING
var _budget := 0.0
var _wind := 0
var _ignitions_done := 0
var _drop_ready_at := 0
var _towns_lost := 0
var _terrain: Array[StringName] = []
var _fuel := PackedFloat64Array()
var _heat := PackedFloat64Array()
var _burned := PackedByteArray()
var _firebreak := PackedByteArray()
var _crews := PackedInt32Array()
## Ticks a crew takes to cross one region; 0 when crews arrive at once.
var _travel := 0
var _station := HexMap.NONE
var _roads := CrewRoads.new()
var _owned: Array[StringName] = []
var _modifiers := ModifierSet.new()
var _feed := EventLog.new(MAX_FEED)


## True for any number a modifier may change.
static func is_stat(stat: StringName) -> bool:
	return STAT_RANGES.has(stat) or SCENARIO_STATS.has(stat)


## Starts a season on a generated map. With [param as_dispatch], crews
## drive from a station in the first town and take time to arrive.
static func create(
	content: CrisisDefinitions, seed_value: int, as_dispatch: bool = false
) -> CrisisGame:
	var rng := SeededRng.new(seed_value)
	var regions := HexMap.disc(content.radius)
	var order: Array[int] = []
	for index in regions.size():
		order.append(index)
	rng.shuffle(order)

	var town_ids: Array[StringName] = []
	var other_ids: Array[StringName] = []
	for id in content.terrain_ids:
		if content.terrains[id]["town"]:
			town_ids.append(id)
		else:
			for copy in content.terrains[id]["weight"]:
				other_ids.append(id)
	var kinds: Array[StringName] = []
	kinds.resize(regions.size())
	var town_count := mini(content.towns, regions.size() - 1)
	for position in order.size():
		var pool := town_ids if position < town_count else other_ids
		kinds[order[position]] = rng.pick(pool)
	var game := _start(content, regions, kinds, rng, seed_value)
	game._wind = rng.range_int(0, HexMap.DIRECTIONS.size() - 1)
	if as_dispatch:
		game._make_dispatch()
	return game


## Starts a season on a given map with a given terrain for each region, for
## fixtures and hand-made scenarios. The wind blows east.
static func create_on(
	content: CrisisDefinitions,
	regions: HexMap,
	kinds: Array[StringName],
	seed_value: int,
	as_dispatch: bool = false
) -> CrisisGame:
	var game := _start(content, regions, kinds, SeededRng.new(seed_value), seed_value)
	if as_dispatch:
		game._make_dispatch()
	return game


## The current value of a number modifiers can change.
func stat(name: StringName) -> float:
	return _modifiers.value_of(name, _base(name))


## How a number reached its current value, for showing to the player.
func stat_breakdown(name: StringName) -> Dictionary:
	return _modifiers.breakdown(name, _base(name))


func total_crews() -> int:
	return maxi(int(floor(stat(&"crews"))), 0)


func free_crews() -> int:
	var assigned := 0
	for count in _crews:
		assigned += count
	return total_crews() - assigned - _roads.away()


## How many crews are on the road, to a fire or back to the station.
func crews_on_the_road() -> int:
	return _roads.away()


## Every crew on the road, for drawing: "to" and "from" are regions, with
## HexMap.NONE standing for the station; "left" and "total" are ticks.
func crew_trips() -> Array[Dictionary]:
	return _roads.trips()


## The ticks a crew sent to a region now would take to get there; 0 when
## crews arrive at once.
func travel_ticks(index: int) -> int:
	if _travel <= 0 or not _map.has(index) or not _map.has(_station):
		return 0
	return _map.distance(_station, index) * _travel


func towns_lost() -> int:
	return _towns_lost


func burning_count() -> int:
	var count := 0
	for heat in _heat:
		if heat > 0.0:
			count += 1
	return count


## The value of everything still unburned.
func score() -> int:
	var total := 0
	for index in _map.size():
		if _burned[index] == 0:
			total += _definitions.terrains[_terrain[index]]["value"]
	return total


func owns(upgrade_id: StringName) -> bool:
	return _owned.has(upgrade_id)


func drop_ready_in() -> int:
	return maxi(_drop_ready_at - _tick, 0)


## Everything the scene needs to draw and describe one region.
func region(index: int) -> Dictionary:
	if not _map.has(index):
		return {}
	var kind: Dictionary = _definitions.terrains[_terrain[index]]
	return {
		"index": index,
		"name": region_name(index),
		"terrain": _terrain[index],
		"town": kind["town"],
		"value": kind["value"],
		"fuel": _fuel[index],
		"full_fuel": kind["fuel"],
		"heat": _heat[index],
		"burning": _heat[index] > 0.0,
		"burned": _burned[index] == 1,
		"firebreak": _firebreak[index] == 1,
		"crews": _crews[index],
		"coming": _roads.coming_to(index),
		"arrives_in": _roads.next_arrival(index),
		"travel": travel_ticks(index),
		"station": index == _station,
	}


func region_name(index: int) -> String:
	if not _map.has(index):
		return ""
	return "%s %d" % [_definitions.terrains[_terrain[index]]["name"], index + 1]


## Recent happenings, oldest first. Each has tick, kind, text and region
## (an index, or HexMap.NONE).
func feed() -> Array[Dictionary]:
	return _feed.recent()


## What has been reported since [member reported] was
## [param reported_before], oldest first, as far as the feed still holds it.
func feed_since(reported_before: int) -> Array[Dictionary]:
	return _feed.since(reported_before)


## Sends a free crew to a burning region. In a dispatch season it sets out
## from the station and fights only once it has arrived.
func assign_crew(index: int) -> Outcome:
	var refusal := _region_refusal(index)
	if refusal != null:
		return refusal
	if _heat[index] <= 0.0:
		return Outcome.failure(&"not_burning", "There is no fire there to fight.")
	if free_crews() <= 0:
		return Outcome.failure(&"no_free_crew", "Every crew is already out.")
	var ticks := travel_ticks(index)
	if ticks > 0:
		_roads.send(index, ticks)
	else:
		_crews[index] += 1
	return Outcome.success(_crews[index])


## Brings one crew back from a region. In a dispatch season it is on the
## road, and no use, until it reaches the station.
func recall_crew(index: int) -> Outcome:
	var refusal := _region_refusal(index)
	if refusal != null:
		return refusal
	if _crews[index] <= 0:
		return Outcome.failure(&"no_crew_there", "No crew is working there.")
	_crews[index] -= 1
	_send_home(index, 1)
	return Outcome.success(_crews[index])


## Cuts a firebreak, which makes a region much harder for fire to enter.
func build_firebreak(index: int) -> Outcome:
	var refusal := _region_refusal(index)
	if refusal != null:
		return refusal
	if _firebreak[index] == 1:
		return Outcome.failure(&"already_built", "That region already has a firebreak.")
	var flammable: bool = _definitions.terrains[_terrain[index]]["flammability"] > 0.0
	if _heat[index] > 0.0 or _burned[index] == 1 or not flammable:
		return Outcome.failure(&"cannot_build", "A firebreak cannot be cut there now.")
	var paid := _pay(stat(&"firebreak_cost"))
	if paid != null:
		return paid
	_firebreak[index] = 1
	return Outcome.success()


## Drops water on a burning region, cooling it at once. Has a cooldown.
func water_drop(index: int) -> Outcome:
	var refusal := _region_refusal(index)
	if refusal != null:
		return refusal
	if _heat[index] <= 0.0:
		return Outcome.failure(&"not_burning", "There is no fire there to fight.")
	if drop_ready_in() > 0:
		return Outcome.failure(
			&"not_ready", "The aircraft is refilling.", {"ticks": drop_ready_in()}
		)
	var paid := _pay(stat(&"drop_cost"))
	if paid != null:
		return paid
	_drop_ready_at = _tick + _definitions.drop_cooldown
	_heat[index] = maxf(_heat[index] - stat(&"drop_power"), 0.0)
	if _heat[index] <= 0.0:
		_put_out(index)
	return Outcome.success()


## Buys an upgrade, applying its modifiers for the rest of the season.
func buy_upgrade(upgrade_id: StringName) -> Outcome:
	if _phase != Phase.PLAYING:
		return Outcome.failure(&"game_over", "The season is over.")
	var upgrade := _definitions.upgrade(upgrade_id)
	if upgrade.is_empty():
		return Outcome.failure(&"unknown_upgrade", "There is no such upgrade.")
	if _owned.has(upgrade_id):
		return Outcome.failure(&"already_owned", "You already have that.")
	for needed: StringName in upgrade["requires"]:
		if not _owned.has(needed):
			return Outcome.failure(
				&"requirement_missing",
				"%s is needed first." % _definitions.upgrade(needed)["name"],
				{"requires": String(needed)}
			)
	var paid := _pay(upgrade["cost"])
	if paid != null:
		return paid
	_owned.append(upgrade_id)
	_modifiers.add_all(_upgrade_source(upgrade_id), upgrade["modifiers"])
	_report(&"upgrade", "%s is now in use." % upgrade["name"], HexMap.NONE, upgrade["name"])
	return Outcome.success()


## Advances the season by one tick. Does nothing once it is over.
func step() -> void:
	if _phase != Phase.PLAYING:
		return
	_start_scheduled_fires()
	_roll_event()
	_move_crews()
	_burn()
	_budget = minf(_budget + stat(&"income"), _MAX_BUDGET)
	_modifiers.advance(1)
	_tick += 1
	if _towns_lost >= _definitions.lose_towns:
		_phase = Phase.LOST
	elif _season_over() and burning_count() == 0:
		_phase = Phase.WON


## Everything needed to continue this season later, as JSON values. The feed
## of recent happenings is not kept.
func to_dictionary() -> Dictionary:
	var cells := []
	var kinds := []
	for index in _map.size():
		var coordinate := _map.cell(index)
		cells.append([coordinate.x, coordinate.y])
		kinds.append(String(_terrain[index]))
	var owned := []
	for id in _owned:
		owned.append(String(id))
	return {
		"seed": str(_run_seed),
		"rng": _rng.snapshot(),
		"tick": _tick,
		"phase": PHASE_NAMES[_phase],
		"budget": _budget,
		"wind": _wind,
		"ignitions_done": _ignitions_done,
		"drop_ready_at": _drop_ready_at,
		"cells": cells,
		"terrain": kinds,
		"fuel": Array(_fuel),
		"heat": Array(_heat),
		"burned": Array(_burned),
		"firebreak": Array(_firebreak),
		"crews": Array(_crews),
		"travel": _travel,
		"station": _station,
		"trips": _roads.to_array(),
		"owned": owned,
		"modifiers": _modifiers.to_array(),
	}


## Rebuilds a season from [method to_dictionary] output. Anything that does
## not fit the given content is refused with [code]save_incompatible[/code]
## and every problem listed; nothing is repaired or guessed.
static func restore(content: CrisisDefinitions, data: Dictionary) -> Outcome:
	var reader := DefinitionReader.new()
	var game := CrisisGame.new()
	game._definitions = content
	game._read_save(data, reader)
	if reader.has_problems():
		return Outcome.failure(
			&"save_incompatible",
			"The saved season cannot be continued.",
			{"problems": Array(reader.problems())}
		)
	return Outcome.success(game)


static func _start(
	content: CrisisDefinitions,
	regions: HexMap,
	kinds: Array[StringName],
	rng: SeededRng,
	seed_value: int
) -> CrisisGame:
	var game := CrisisGame.new()
	game._definitions = content
	game._map = regions
	game._rng = rng
	game._run_seed = seed_value
	game._budget = content.start_budget
	game._terrain = kinds.duplicate()
	var count := regions.size()
	game._fuel.resize(count)
	game._heat.resize(count)
	game._burned.resize(count)
	game._firebreak.resize(count)
	game._crews.resize(count)
	for index in count:
		game._fuel[index] = content.terrains[kinds[index]]["fuel"]
	game._set_limits()
	return game


func _set_limits() -> void:
	for name: StringName in STAT_RANGES:
		var limits: Vector2 = STAT_RANGES[name]
		_modifiers.set_limit(name, limits.x, limits.y)
	_modifiers.set_limit(&"crews", 0.0, 50.0)
	_modifiers.set_limit(&"firebreak_cost", 0.0, CrisisDefinitions.MAX_COST)
	_modifiers.set_limit(&"drop_cost", 0.0, CrisisDefinitions.MAX_COST)


func _base(name: StringName) -> float:
	match name:
		&"crews":
			return _definitions.crews
		&"firebreak_cost":
			return _definitions.firebreak_cost
		&"drop_cost":
			return _definitions.drop_cost
	return _definitions.base_stats.get(name, 0.0)


## Makes this a dispatch season, with its station in the first town.
func _make_dispatch() -> void:
	for index in _map.size():
		if _definitions.terrains[_terrain[index]]["town"]:
			_station = index
			_travel = _definitions.crew_travel
			return


## Puts [param count] crews that were at a region on the road home. Where
## crews arrive at once they are simply free again.
func _send_home(index: int, count: int) -> void:
	var ticks := travel_ticks(index)
	if ticks <= 0:
		return
	for crew in count:
		_roads.send_home(index, ticks)


## Moves crews on the road by one tick. A crew that reaches a fire starts
## fighting it; one that finds the fire gone turns for home.
func _move_crews() -> void:
	for index in _roads.advance():
		if _heat[index] > 0.0:
			_crews[index] += 1
			_report(&"crew_arrived", "A crew has reached %s." % region_name(index), index)
		else:
			_send_home(index, 1)


func _season_over() -> bool:
	return (
		_tick >= _definitions.season_ticks and _ignitions_done >= _definitions.ignition_ticks.size()
	)


func _start_scheduled_fires() -> void:
	var ticks := _definitions.ignition_ticks
	while _ignitions_done < ticks.size() and ticks[_ignitions_done] <= _tick:
		_ignitions_done += 1
		var candidates: Array[int] = []
		for index in _map.size():
			if _can_catch(index):
				candidates.append(index)
		if candidates.is_empty():
			continue
		var chosen: int = _rng.pick(candidates)
		_heat[chosen] = IGNITION_HEAT
		_report(&"ignition", "Fire reported in %s." % region_name(chosen), chosen)


func _roll_event() -> void:
	var interval := _definitions.event_interval
	if interval <= 0 or _definitions.events.is_empty() or _tick == 0 or _tick % interval != 0:
		return
	var total := 0
	for event in _definitions.events:
		total += event["weight"]
	var roll := _rng.range_int(1, total)
	for event in _definitions.events:
		roll -= event["weight"]
		if roll > 0:
			continue
		_modifiers.add_all(StringName("event:%s:%d" % [event["id"], _tick]), event["modifiers"])
		if event["wind_shift"]:
			_wind = _rng.range_int(0, HexMap.DIRECTIONS.size() - 1)
		_report(&"event", event["text"], HexMap.NONE)
		return


func _burn() -> void:
	var growth := stat(&"growth")
	var crew_power := stat(&"crew_power")
	var spread := stat(&"spread")
	var burn_rate := stat(&"burn_rate")
	var firebreak := stat(&"firebreak")
	var wind_bonus := stat(&"wind_bonus")
	var caught: Array[int] = []
	for index in _map.size():
		var heat := _heat[index]
		if heat <= 0.0:
			continue
		var flammability: float = _definitions.terrains[_terrain[index]]["flammability"]
		# Spread uses the heat the region had when the tick began, so the
		# order regions are visited in cannot change the result.
		for direction in HexMap.DIRECTIONS.size():
			var other := _map.neighbour(index, direction)
			if other == HexMap.NONE or not _can_catch(other) or caught.has(other):
				continue
			var chance: float = (
				spread * heat * _definitions.terrains[_terrain[other]]["flammability"]
			)
			chance *= _wind_factor(direction, wind_bonus)
			if _firebreak[other] == 1:
				chance *= firebreak
			if _rng.chance(chance):
				caught.append(other)
		_fuel[index] -= heat * burn_rate
		if _fuel[index] <= 0.0:
			_burn_out(index)
			continue
		_heat[index] = minf(heat + growth * flammability - _crews[index] * crew_power, 1.0)
		if _heat[index] <= 0.0:
			_put_out(index)
	for index in caught:
		_heat[index] = SPREAD_HEAT
		_report(&"spread", "Fire has spread to %s." % region_name(index), index)


## Fire spreads fastest the way the wind blows, a little faster to either
## side of that, and slowest straight into the wind.
func _wind_factor(direction: int, wind_bonus: float) -> float:
	var away := absi(direction - _wind)
	away = mini(away, HexMap.DIRECTIONS.size() - away)
	match away:
		0:
			return 1.0 + wind_bonus
		1:
			return 1.0 + wind_bonus * 0.5
		3:
			return 0.5
	return 1.0


func _can_catch(index: int) -> bool:
	return (
		_heat[index] <= 0.0
		and _burned[index] == 0
		and _definitions.terrains[_terrain[index]]["flammability"] > 0.0
	)


func _burn_out(index: int) -> void:
	_fuel[index] = 0.0
	_heat[index] = 0.0
	_burned[index] = 1
	_send_home(index, _crews[index])
	_crews[index] = 0
	if _definitions.terrains[_terrain[index]]["town"]:
		_towns_lost += 1
		_report(&"town_lost", "%s has been lost." % region_name(index), index)
	else:
		_report(&"burned", "%s has burned out." % region_name(index), index)


func _put_out(index: int) -> void:
	_heat[index] = 0.0
	_send_home(index, _crews[index])
	_crews[index] = 0
	_report(&"out", "The fire in %s is out." % region_name(index), index)


## [param subject] is what the text names when that is not a region, so that
## whoever shows the entry can word it again in another language.
func _report(kind: StringName, text: String, region_index: int, subject: String = "") -> void:
	_feed.add(
		{"tick": _tick, "kind": kind, "text": text, "region": region_index, "subject": subject}
	)


## Takes money, or returns the failure that stops it.
func _pay(cost: float) -> Outcome:
	var whole_cost := int(ceil(cost))
	if budget < whole_cost:
		return Outcome.failure(
			&"not_enough_budget", "That costs %d and you have %d." % [whole_cost, budget]
		)
	_budget -= whole_cost
	return null


func _region_refusal(index: int) -> Outcome:
	if _phase != Phase.PLAYING:
		return Outcome.failure(&"game_over", "The season is over.")
	if not _map.has(index):
		return Outcome.failure(&"unknown_region", "There is no such region.")
	return null


static func _upgrade_source(upgrade_id: StringName) -> StringName:
	return StringName("upgrade:%s" % upgrade_id)


func _read_save(data: Dictionary, reader: DefinitionReader) -> void:
	var where := "save"
	var cells: Array[Vector2i] = []
	for pair: Variant in reader.list(data, "cells", where):
		var holder := {"q": 0, "r": 0}
		if pair is Array and pair.size() == 2:
			holder = {"q": pair[0], "r": pair[1]}
		else:
			reader.problem(where, "cells must hold pairs of coordinates")
		cells.append(
			Vector2i(
				reader.whole(holder, "q", where, -50, 50, 0),
				reader.whole(holder, "r", where, -50, 50, 0)
			)
		)
	var regions := HexMap.from_cells(cells) if not cells.is_empty() else Outcome.failure(&"none")
	if regions.is_failure():
		reader.problem(where, "cells do not describe a map")
		return
	_map = regions.value()
	var count := _map.size()

	var kinds := reader.list(data, "terrain", where)
	if kinds.size() != count:
		reader.problem(where, "terrain must have one entry per region")
		return
	for kind: Variant in kinds:
		if not (kind is String and _definitions.terrains.has(StringName(kind))):
			reader.problem(where, "terrain names unknown kind '%s'" % kind)
			return
		_terrain.append(StringName(kind))

	_fuel = PackedFloat64Array(_numbers(data, "fuel", count, 0.0, 1000.0, reader))
	_heat = PackedFloat64Array(_numbers(data, "heat", count, 0.0, 1.0, reader))
	_burned = PackedByteArray(_numbers(data, "burned", count, 0.0, 1.0, reader, true))
	_firebreak = PackedByteArray(_numbers(data, "firebreak", count, 0.0, 1.0, reader, true))
	_crews = PackedInt32Array(_numbers(data, "crews", count, 0.0, 50.0, reader, true))
	if reader.has_problems():
		return
	for index in count:
		if _burned[index] == 1:
			if _heat[index] > 0.0:
				reader.problem(where, "region %d is both burned out and burning" % index)
			if _definitions.terrains[_terrain[index]]["town"]:
				_towns_lost += 1

	_tick = reader.whole(data, "tick", where, 0, 1000000, 0)
	_wind = reader.whole(data, "wind", where, 0, HexMap.DIRECTIONS.size() - 1, 0)
	_ignitions_done = reader.whole(
		data, "ignitions_done", where, 0, _definitions.ignition_ticks.size(), 0
	)
	_drop_ready_at = reader.whole(data, "drop_ready_at", where, 0, 2000000, 0)
	_budget = reader.number(data, "budget", where, 0.0, _MAX_BUDGET, 0.0)
	_phase = PHASE_NAMES.find(reader.choice(data, "phase", where, PHASE_NAMES, "playing")) as Phase

	var seed_text := reader.text(data, "seed", where, "0")
	if seed_text.is_valid_int() and seed_text.length() <= 19:
		_run_seed = seed_text.to_int()
	else:
		reader.problem(where, "seed must be a whole number written as text")
	_rng = SeededRng.new()
	if not _rng.restore(reader.object(data, "rng", where)):
		reader.problem(where, "rng is not a saved random stream")

	for id: Variant in reader.list(data, "owned", where, true, true):
		if (
			not (id is String and _definitions.upgrades.has(StringName(id)))
			or _owned.has(StringName(id))
		):
			reader.problem(where, "owned names an unknown or repeated upgrade '%s'" % id)
		else:
			_owned.append(StringName(id))
	_set_limits()
	var saved_modifiers := reader.list(data, "modifiers", where, true, true)
	if not _modifiers.restore(saved_modifiers):
		reader.problem(where, "modifiers cannot be used")
	_travel = reader.whole(data, "travel", where, 0, 20, 0, false)
	_station = reader.whole(data, "station", where, HexMap.NONE, count - 1, HexMap.NONE, false)
	if _travel > 0 and not _map.has(_station):
		reader.problem(where, "a dispatch season needs a station")
	if not _roads.restore(reader.list(data, "trips", where, false, true), count):
		reader.problem(where, "trips are not crews on the road")
	if _travel <= 0 and _roads.away() > 0:
		reader.problem(where, "crews are on the road in a season without roads")
	if free_crews() < 0:
		reader.problem(where, "more crews are out than exist")


## A list of [param count] finite numbers in a range, or an empty list with a
## problem recorded. With [param whole], each must be a whole number.
func _numbers(
	data: Dictionary,
	key: String,
	count: int,
	lowest: float,
	highest: float,
	reader: DefinitionReader,
	whole: bool = false
) -> Array:
	var values := reader.list(data, key, "save", true, true)
	var usable := values.size() == count
	for value: Variant in values:
		var is_number: bool = (value is float or value is int) and is_finite(value)
		if not is_number or value < lowest or value > highest:
			usable = false
		elif whole and value != floorf(value):
			usable = false
	if usable:
		return values
	reader.problem("save", "%s must be %d numbers from %s to %s" % [key, count, lowest, highest])
	var blank := []
	blank.resize(count)
	blank.fill(0)
	return blank
