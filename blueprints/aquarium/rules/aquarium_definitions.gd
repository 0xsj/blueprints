class_name AquariumDefinitions
extends RefCounted
## An aquarium game's content: tanks, species, upgrades, goals, events and
## the numbers of the simulation, checked on the way in. The contract is
## contracts/behavior/aquarium.md.

const MAX_COINS := 100000000
const MAX_TANKS := 8
const MAX_CAPACITY := 40
const MAX_TICKS := 100000
const GOAL_KINDS: Array[String] = ["creatures", "species", "adults", "content", "tanks", "earned"]

## Kinds of tank by id: id, name, price, capacity and color. The first one
## listed is the tank a new aquarium starts with.
var tanks: Dictionary = {}
var tank_ids: Array[StringName] = []
## Species by id: id, name, description, color, price, size, appeal (coins a
## tick when adult and content), appetite (hunger gained a tick), food_cost,
## school (how many of its kind it wants in its tank, itself included),
## grow_ticks and requires (a goal id, or empty).
var species: Dictionary = {}
var species_ids: Array[StringName] = []
## Upgrades by id: id, name, description, cost, requires and modifiers.
var upgrades: Dictionary = {}
var upgrade_ids: Array[StringName] = []
## Goals by id: id, text, kind, target and reward.
var goals: Dictionary = {}
var goal_ids: Array[StringName] = []
## What can happen now and then: id, text, weight, coins and modifiers.
var events: Array[Dictionary] = []
## Names given to new creatures. May be empty.
var names: Array[String] = []

var start_coins: int = 60
var max_tanks: int = 4
## The share of a creature's price paid back when it is sold.
var sell_rate: float = 0.5
## Dirt a tank gains each tick for each unit of size living in it.
var dirt_per_size: float = 0.001
var clean_cost: int = 4
## Ticks of misery before a creature falls sick, and before a sick one leaves.
var sick_after: int = 40
var leave_after: int = 120
## The share of its appeal a creature earns before it is grown.
var young_share: float = 0.5
## The most ticks that are made up for after time away.
var catch_up_limit: int = 3600
## The share of their usual takings visitors pay while the player is away.
var away_share: float = 0.25
## An event is considered every this many ticks; 0 turns events off.
var event_every: int = 60
var event_chance: float = 0.5


static func load_file(path: String) -> Outcome:
	var loaded := DefinitionReader.load_json(path)
	if loaded.is_failure():
		return loaded
	return from_dictionary(loaded.value())


static func from_dictionary(data: Variant) -> Outcome:
	if not (data is Dictionary):
		return Outcome.failure(DefinitionReader.INVALID, "Definitions must be an object.")
	var definitions := AquariumDefinitions.new()
	var reader := DefinitionReader.new()
	definitions._read(data, reader)
	return reader.outcome(definitions)


func tank(id: StringName) -> Dictionary:
	return tanks.get(id, {})


func kind(id: StringName) -> Dictionary:
	return species.get(id, {})


func upgrade(id: StringName) -> Dictionary:
	return upgrades.get(id, {})


func goal(id: StringName) -> Dictionary:
	return goals.get(id, {})


func _read(data: Dictionary, reader: DefinitionReader) -> void:
	_read_rules(reader.object(data, "rules", "definitions"), reader)

	# Goals first: species and upgrades refer to them.
	var listed_goals := reader.list(data, "goals", "definitions", false, true)
	for index in listed_goals.size():
		var where := "goals[%d]" % index
		_read_goal(reader.entry(listed_goals[index], where), where, reader)

	var listed_tanks := reader.list(data, "tanks", "definitions")
	for index in listed_tanks.size():
		var where := "tanks[%d]" % index
		_read_tank(reader.entry(listed_tanks[index], where), where, reader)

	var listed_species := reader.list(data, "species", "definitions")
	for index in listed_species.size():
		var where := "species[%d]" % index
		_read_species(reader.entry(listed_species[index], where), where, reader)
	_check_species(reader)

	var listed_upgrades := reader.list(data, "upgrades", "definitions", false, true)
	for index in listed_upgrades.size():
		var where := "upgrades[%d]" % index
		_read_upgrade(reader.entry(listed_upgrades[index], where), where, reader)
	for id in upgrade_ids:
		for needed: StringName in upgrades[id]["requires"]:
			if not upgrades.has(needed) or needed == id:
				reader.problem("upgrades", "'%s' requires unknown upgrade '%s'" % [id, needed])

	var listed_events := reader.list(data, "events", "definitions", false, true)
	for index in listed_events.size():
		var where := "events[%d]" % index
		_read_event(reader.entry(listed_events[index], where), where, reader)

	for given: Variant in reader.list(data, "names", "definitions", false, true):
		if given is String and not given.is_empty():
			names.append(given)
		else:
			reader.problem("names", "every name must be text")


func _read_rules(source: Dictionary, reader: DefinitionReader) -> void:
	var where := "rules"
	start_coins = reader.whole(source, "start_coins", where, 0, MAX_COINS, start_coins, false)
	max_tanks = reader.whole(source, "max_tanks", where, 1, MAX_TANKS, max_tanks, false)
	sell_rate = reader.number(source, "sell_rate", where, 0.0, 1.0, sell_rate, false)
	dirt_per_size = reader.number(source, "dirt_per_size", where, 0.0, 1.0, dirt_per_size, false)
	clean_cost = reader.whole(source, "clean_cost", where, 0, MAX_COINS, clean_cost, false)
	sick_after = reader.whole(source, "sick_after", where, 1, MAX_TICKS, sick_after, false)
	leave_after = reader.whole(source, "leave_after", where, 1, MAX_TICKS, leave_after, false)
	if leave_after <= sick_after:
		reader.problem(where, "leave_after must be more than sick_after")
	young_share = reader.number(source, "young_share", where, 0.0, 1.0, young_share, false)
	away_share = reader.number(source, "away_share", where, 0.0, 1.0, away_share, false)
	catch_up_limit = reader.whole(
		source, "catch_up_limit", where, 0, MAX_TICKS, catch_up_limit, false
	)
	event_every = reader.whole(source, "event_every", where, 0, MAX_TICKS, event_every, false)
	event_chance = reader.number(source, "event_chance", where, 0.0, 1.0, event_chance, false)


func _read_goal(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if goals.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	goals[id] = {
		"id": id,
		"text": reader.text(source, "text", where),
		"kind": reader.choice(source, "kind", where, GOAL_KINDS, "creatures"),
		"target": reader.whole(source, "target", where, 1, MAX_COINS, 1),
		"reward": reader.whole(source, "reward", where, 0, MAX_COINS, 0, false),
	}
	goal_ids.append(id)


func _read_tank(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if tanks.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	tanks[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"price": reader.whole(source, "price", where, 0, MAX_COINS, 0),
		"capacity": reader.whole(source, "capacity", where, 1, MAX_CAPACITY, 1),
		"color": reader.color(source, "color", where, Color("#3d7ea6")),
	}
	tank_ids.append(id)


func _read_species(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if species.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var needed := StringName(reader.text(source, "requires", where, "", false))
	if needed != &"" and not goals.has(needed):
		reader.problem(where, "requires unknown goal '%s'" % needed)
	species[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"description": reader.text(source, "description", where, "", false),
		"color": reader.color(source, "color", where, Color.WHITE),
		"price": reader.whole(source, "price", where, 0, MAX_COINS, 0),
		"size": reader.whole(source, "size", where, 1, MAX_CAPACITY, 1),
		"appeal": reader.number(source, "appeal", where, 0.0, 1000.0, 0.0),
		"appetite": reader.number(source, "appetite", where, 0.0, 1.0, 0.01),
		"food_cost": reader.number(source, "food_cost", where, 0.0, 1000.0, 1.0, false),
		"school": reader.whole(source, "school", where, 1, MAX_CAPACITY, 1, false),
		"grow_ticks": reader.whole(source, "grow_ticks", where, 0, MAX_TICKS, 0, false),
		"requires": needed,
	}
	species_ids.append(id)


## A new aquarium must be able to begin: some species has to be available
## from the start, affordable, and small enough for the first tank.
func _check_species(reader: DefinitionReader) -> void:
	if species_ids.is_empty() or tank_ids.is_empty():
		return
	var room: int = tanks[tank_ids[0]]["capacity"]
	for id in species_ids:
		var entry: Dictionary = species[id]
		if entry["requires"] == &"" and entry["price"] <= start_coins and entry["size"] <= room:
			return
	reader.problem("species", "none can be bought and housed at the start")


func _read_upgrade(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if upgrades.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var needed: Array[StringName] = []
	for given: Variant in reader.list(source, "requires", where, false, true):
		needed.append(StringName(str(given)))
	var changes := _read_modifiers(source, where, reader, false)
	if changes.is_empty():
		reader.problem(where, "an upgrade needs modifiers")
	upgrades[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"description": reader.text(source, "description", where, "", false),
		"cost": reader.whole(source, "cost", where, 0, MAX_COINS, 0),
		"requires": needed,
		"modifiers": changes,
	}
	upgrade_ids.append(id)


func _read_event(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	(
		events
		. append(
			{
				"id": StringName(reader.text(source, "id", where)),
				"text": reader.text(source, "text", where),
				"weight": reader.whole(source, "weight", where, 1, 100, 1, false),
				"coins": reader.whole(source, "coins", where, 0, MAX_COINS, 0, false),
				"modifiers": _read_modifiers(source, where, reader, true),
			}
		)
	)


## A list of modifier descriptions, checked by trying them on a scratch set.
## Every one must name a known stat. An upgrade's must not be timed; an
## event's must be, so that they wear off.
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
		if not AquariumGame.STAT_RANGES.has(StringName(description["stat"])):
			reader.problem(
				where, "modifier %d names unknown stat '%s'" % [index, description["stat"]]
			)
		var ticks := int(description.get("ticks", 0))
		if timed and ticks <= 0:
			reader.problem(where, "modifier %d needs ticks above 0" % index)
		if not timed and ticks != 0:
			reader.problem(where, "modifier %d must not have ticks" % index)
	return listed
