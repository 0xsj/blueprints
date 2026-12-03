class_name CrisisDefinitions
extends RefCounted
## A scenario's content: terrain kinds, upgrades, events and the numbers that
## drive the simulation, checked on the way in. The contract is
## contracts/behavior/crisis-map.md.

const MAX_COST := 100000
const MAX_TICKS := 5000

## Terrain kinds by id. Each is a dictionary with: id, name, fuel (how long it
## can burn), flammability (how readily it burns, 0 for never), value (what it
## is worth unburned), weight (how common it is), town (bool) and color.
var terrains: Dictionary = {}
var terrain_ids: Array[StringName] = []
## Upgrades by id: id, name, description, cost, requires (ids) and modifiers.
var upgrades: Dictionary = {}
var upgrade_ids: Array[StringName] = []
## Random events: id, text, weight, modifiers and wind_shift (bool).
var events: Array[Dictionary] = []

var radius: int = 3
var towns: int = 3
## How many ticks new fires can start for.
var season_ticks: int = 240
## Ticks on which a fire starts somewhere.
var ignition_ticks: Array[int] = []
var start_budget: int = 20
var crews: int = 2
## In a dispatch season, the ticks a crew takes to cross one region on its
## way from the station. A season that is not a dispatch season ignores it.
var crew_travel: int = 2
## A random event happens every this many ticks; 0 for none.
var event_interval: int = 30
## The run is lost when this many towns have burned.
var lose_towns: int = 2
var firebreak_cost: int = 8
var drop_cost: int = 5
var drop_cooldown: int = 12

## Base values of the numbers modifiers can change.
var base_stats: Dictionary = {}


static func load_file(path: String) -> Outcome:
	var loaded := DefinitionReader.load_json(path)
	if loaded.is_failure():
		return loaded
	return from_dictionary(loaded.value())


static func from_dictionary(data: Variant) -> Outcome:
	if not (data is Dictionary):
		return Outcome.failure(DefinitionReader.INVALID, "Definitions must be an object.")
	var definitions := CrisisDefinitions.new()
	var reader := DefinitionReader.new()
	definitions._read(data, reader)
	return reader.outcome(definitions)


func terrain(id: StringName) -> Dictionary:
	return terrains.get(id, {})


func upgrade(id: StringName) -> Dictionary:
	return upgrades.get(id, {})


func _read(data: Dictionary, reader: DefinitionReader) -> void:
	_read_scenario(reader.object(data, "scenario", "definitions"), reader)
	_read_stats(reader.object(data, "stats", "definitions"), reader)

	var listed := reader.list(data, "terrains", "definitions")
	for index in listed.size():
		var where := "terrains[%d]" % index
		_read_terrain(reader.entry(listed[index], where), where, reader)
	var has_town := false
	var has_other := false
	for id in terrain_ids:
		if terrains[id]["town"]:
			has_town = true
		elif terrains[id]["weight"] > 0:
			has_other = true
	if not listed.is_empty() and not (has_town and has_other):
		reader.problem("terrains", "need a town terrain and another terrain with a weight above 0")

	var listed_upgrades := reader.list(data, "upgrades", "definitions", false, true)
	for index in listed_upgrades.size():
		var where := "upgrades[%d]" % index
		_read_upgrade(reader.entry(listed_upgrades[index], where), where, reader)
	for id in upgrade_ids:
		for needed: StringName in upgrades[id]["requires"]:
			if not upgrades.has(needed) or needed == id:
				reader.problem(String(id), "requires unknown upgrade '%s'" % needed)

	var listed_events := reader.list(data, "events", "definitions", false, true)
	for index in listed_events.size():
		var where := "events[%d]" % index
		_read_event(reader.entry(listed_events[index], where), where, reader)


func _read_scenario(source: Dictionary, reader: DefinitionReader) -> void:
	var where := "scenario"
	radius = reader.whole(source, "radius", where, 1, HexMap.MAX_RADIUS, radius, false)
	towns = reader.whole(source, "towns", where, 1, 12, towns, false)
	season_ticks = reader.whole(source, "season_ticks", where, 1, MAX_TICKS, season_ticks, false)
	start_budget = reader.whole(source, "start_budget", where, 0, MAX_COST, start_budget, false)
	crews = reader.whole(source, "crews", where, 0, 50, crews, false)
	crew_travel = reader.whole(source, "crew_travel", where, 1, 20, crew_travel, false)
	event_interval = reader.whole(
		source, "event_interval", where, 0, MAX_TICKS, event_interval, false
	)
	lose_towns = reader.whole(source, "lose_towns", where, 1, 12, lose_towns, false)
	firebreak_cost = reader.whole(
		source, "firebreak_cost", where, 0, MAX_COST, firebreak_cost, false
	)
	drop_cost = reader.whole(source, "drop_cost", where, 0, MAX_COST, drop_cost, false)
	drop_cooldown = reader.whole(source, "drop_cooldown", where, 0, MAX_TICKS, drop_cooldown, false)
	if lose_towns > towns:
		reader.problem(where, "lose_towns cannot be more than towns")
	# A season with no fires is allowed; it is how a quiet fixture is written.
	var ticks := reader.list(source, "ignition_ticks", where, true, true)
	for index in ticks.size():
		var holder := {"tick": ticks[index]}
		var tick := reader.whole(
			holder, "tick", "%s.ignition_ticks[%d]" % [where, index], 0, MAX_TICKS, -1
		)
		if tick >= 0:
			ignition_ticks.append(tick)
	ignition_ticks.sort()


func _read_stats(source: Dictionary, reader: DefinitionReader) -> void:
	for stat: StringName in CrisisGame.STAT_RANGES:
		var limits: Vector2 = CrisisGame.STAT_RANGES[stat]
		base_stats[stat] = reader.number(
			source, String(stat), "stats", limits.x, limits.y, limits.x
		)
	for key: Variant in source:
		if not CrisisGame.STAT_RANGES.has(StringName(str(key))):
			reader.problem("stats", "unknown stat '%s'" % key)


func _read_terrain(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if terrains.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	terrains[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"fuel": reader.number(source, "fuel", where, 0.0, 1000.0, 0.0),
		"flammability": reader.number(source, "flammability", where, 0.0, 3.0, 0.0),
		"value": reader.whole(source, "value", where, 0, 1000, 0),
		"weight": reader.whole(source, "weight", where, 0, 100, 0, false),
		"town": reader.flag(source, "town", where, false),
		"color": reader.color(source, "color", where, Color.WHITE),
	}
	terrain_ids.append(id)


func _read_upgrade(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if upgrades.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var requires: Array[StringName] = []
	for needed: Variant in reader.list(source, "requires", where, false, true):
		requires.append(StringName(str(needed)))
	upgrades[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"description": reader.text(source, "description", where, "", false),
		"cost": reader.whole(source, "cost", where, 0, MAX_COST, 0),
		"requires": requires,
		"modifiers": _read_modifiers(source, where, reader, false),
	}
	upgrade_ids.append(id)


func _read_event(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var event := {
		"id": StringName(reader.text(source, "id", where)),
		"text": reader.text(source, "text", where),
		"weight": reader.whole(source, "weight", where, 1, 100, 1, false),
		"wind_shift": reader.flag(source, "wind_shift", where, false),
		"modifiers": _read_modifiers(source, where, reader, true),
	}
	events.append(event)


## A list of modifier descriptions, checked by trying them on a scratch set.
## Every one must name a known stat; an event's must also be timed, so that
## nothing an event does lasts for ever.
func _read_modifiers(
	source: Dictionary, where: String, reader: DefinitionReader, timed: bool
) -> Array:
	var listed := reader.list(source, "modifiers", where, false, true)
	var tried := ModifierSet.new().add_all(&"check", listed)
	if tried.is_failure():
		reader.problem(where, "modifier %d cannot be used" % tried.details().get("index", 0))
		return []
	for index in listed.size():
		var description: Dictionary = listed[index]
		if not CrisisGame.is_stat(StringName(description["stat"])):
			reader.problem(
				where, "modifier %d names unknown stat '%s'" % [index, description["stat"]]
			)
		if timed and int(description.get("ticks", 0)) <= 0:
			reader.problem(where, "modifier %d needs ticks above 0" % index)
	return listed
