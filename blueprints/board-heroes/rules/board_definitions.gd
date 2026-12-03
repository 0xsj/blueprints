class_name BoardDefinitions
extends RefCounted
## A board game's content: the spaces around the board, districts, heroes,
## events and the numbers of the rules, checked on the way in. The contract
## is contracts/behavior/board-heroes.md.

const MAX_CASH := 1000000
const MIN_SPACES := 8
const MAX_SPACES := 48
const MAX_COOLDOWN := 50
const SPACE_KINDS: Array[String] = ["start", "property", "event", "rest", "tax"]
const POWER_KINDS: Array[String] = ["modifiers", "shield", "collect", "jump"]

## The spaces in board order. Each has kind and name. A property also has
## district, price and rent; a tax space has amount.
var spaces: Array[Dictionary] = []
## Districts by id: id, name and color.
var districts: Dictionary = {}
var district_ids: Array[StringName] = []
## Heroes by id: id, name, description, color, modifiers (always on) and
## power, which has name, description, kind, cooldown, amount and modifiers.
var heroes: Dictionary = {}
var hero_ids: Array[StringName] = []
## What can happen on an event space: id, text, weight, cash, move, modifiers.
var events: Array[Dictionary] = []

var start_cash: int = 150
## Paid each time a player passes or lands on the start space.
var lap_bonus: int = 25
## The game ends after this many rounds if more than one player is left.
var max_rounds: int = 20
var max_level: int = 3
var dice: int = 2
var die_sides: int = 6
## The share of a property's worth the bank pays in a forced sale.
var sell_rate: float = 0.5
## An upgrade costs this share of the property's price.
var upgrade_cost_rate: float = 0.5
## Each level adds this share of the base rent.
var upgrade_rent_step: float = 1.0
## Rent is multiplied by this when one player holds the whole district.
var district_bonus: float = 2.0


static func load_file(path: String) -> Outcome:
	var loaded := DefinitionReader.load_json(path)
	if loaded.is_failure():
		return loaded
	return from_dictionary(loaded.value())


static func from_dictionary(data: Variant) -> Outcome:
	if not (data is Dictionary):
		return Outcome.failure(DefinitionReader.INVALID, "Definitions must be an object.")
	var definitions := BoardDefinitions.new()
	var reader := DefinitionReader.new()
	definitions._read(data, reader)
	return reader.outcome(definitions)


func hero(id: StringName) -> Dictionary:
	return heroes.get(id, {})


func district(id: StringName) -> Dictionary:
	return districts.get(id, {})


## The indexes of the properties in a district, in board order.
func district_spaces(id: StringName) -> Array[int]:
	var found: Array[int] = []
	for index in spaces.size():
		if spaces[index]["kind"] == "property" and spaces[index]["district"] == id:
			found.append(index)
	return found


func _read(data: Dictionary, reader: DefinitionReader) -> void:
	_read_rules(reader.object(data, "rules", "definitions"), reader)

	var listed_districts := reader.list(data, "districts", "definitions")
	for index in listed_districts.size():
		var where := "districts[%d]" % index
		_read_district(reader.entry(listed_districts[index], where), where, reader)

	var listed := reader.list(data, "spaces", "definitions")
	if listed.size() > MAX_SPACES or (not listed.is_empty() and listed.size() < MIN_SPACES):
		reader.problem("spaces", "need %d to %d spaces" % [MIN_SPACES, MAX_SPACES])
		listed = []
	for index in listed.size():
		var where := "spaces[%d]" % index
		_read_space(reader.entry(listed[index], where), where, reader)
	_check_board(reader)

	var listed_events := reader.list(data, "events", "definitions", false, true)
	for index in listed_events.size():
		var where := "events[%d]" % index
		_read_event(reader.entry(listed_events[index], where), where, reader)

	var listed_heroes := reader.list(data, "heroes", "definitions")
	for index in listed_heroes.size():
		var where := "heroes[%d]" % index
		_read_hero(reader.entry(listed_heroes[index], where), where, reader)
	if not listed_heroes.is_empty() and hero_ids.is_empty():
		reader.problem("heroes", "need at least one usable hero")


func _read_rules(source: Dictionary, reader: DefinitionReader) -> void:
	var where := "rules"
	start_cash = reader.whole(source, "start_cash", where, 1, MAX_CASH, start_cash, false)
	lap_bonus = reader.whole(source, "lap_bonus", where, 0, MAX_CASH, lap_bonus, false)
	max_rounds = reader.whole(source, "max_rounds", where, 1, 500, max_rounds, false)
	max_level = reader.whole(source, "max_level", where, 0, 10, max_level, false)
	dice = reader.whole(source, "dice", where, 1, 4, dice, false)
	die_sides = reader.whole(source, "die_sides", where, 2, 20, die_sides, false)
	sell_rate = reader.number(source, "sell_rate", where, 0.0, 1.0, sell_rate, false)
	upgrade_cost_rate = reader.number(
		source, "upgrade_cost_rate", where, 0.0, 10.0, upgrade_cost_rate, false
	)
	upgrade_rent_step = reader.number(
		source, "upgrade_rent_step", where, 0.0, 10.0, upgrade_rent_step, false
	)
	district_bonus = reader.number(
		source, "district_bonus", where, 1.0, 10.0, district_bonus, false
	)


func _read_district(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if districts.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	districts[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"color": reader.color(source, "color", where, Color.WHITE),
	}
	district_ids.append(id)


func _read_space(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	var kind := reader.choice(source, "kind", where, SPACE_KINDS, "rest")
	var space := {
		"kind": kind,
		"name": reader.text(source, "name", where, kind.capitalize(), kind == "property"),
	}
	if kind == "property":
		var district_id := StringName(reader.text(source, "district", where))
		if not districts.has(district_id):
			reader.problem(where, "unknown district '%s'" % district_id)
		space["district"] = district_id
		space["price"] = reader.whole(source, "price", where, 1, MAX_CASH, 1)
		space["rent"] = reader.whole(source, "rent", where, 0, MAX_CASH, 0)
	elif kind == "tax":
		space["amount"] = reader.whole(source, "amount", where, 0, MAX_CASH, 0)
	spaces.append(space)


func _check_board(reader: DefinitionReader) -> void:
	if spaces.is_empty():
		return
	var starts := 0
	var properties := 0
	for space in spaces:
		if space["kind"] == "start":
			starts += 1
		elif space["kind"] == "property":
			properties += 1
	if spaces[0]["kind"] != "start" or starts != 1:
		reader.problem("spaces", "the first space, and only the first, must be the start")
	if properties < 2:
		reader.problem("spaces", "need at least two properties")
	for id in district_ids:
		if district_spaces(id).is_empty():
			reader.problem("districts", "district '%s' has no properties" % id)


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
				"cash": reader.whole(source, "cash", where, -MAX_CASH, MAX_CASH, 0, false),
				"move": reader.whole(source, "move", where, -MAX_SPACES, MAX_SPACES, 0, false),
				"modifiers": _read_modifiers(source, where, reader, true),
			}
		)
	)


func _read_hero(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if heroes.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var power_where := where + ".power"
	var given := reader.object(source, "power", where)
	var kind := reader.choice(given, "kind", power_where, POWER_KINDS, "shield")
	var power := {
		"name": reader.text(given, "name", power_where),
		"description": reader.text(given, "description", power_where, "", false),
		"kind": kind,
		"cooldown": reader.whole(given, "cooldown", power_where, 1, MAX_COOLDOWN, 1),
		"amount": reader.whole(given, "amount", power_where, 1, MAX_CASH, 1, kind == "collect"),
		"modifiers": _read_modifiers(given, power_where, reader, true),
	}
	if kind == "modifiers" and power["modifiers"].is_empty():
		reader.problem(power_where, "a modifiers power needs modifiers")
	heroes[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"description": reader.text(source, "description", where, "", false),
		"color": reader.color(source, "color", where, Color.WHITE),
		"modifiers": _read_modifiers(source, where, reader, false),
		"power": power,
	}
	hero_ids.append(id)


## A list of modifier descriptions, checked by trying them on a scratch set.
## Every one must name a known stat. A hero's standing modifiers must not be
## timed; a power's or an event's must be, so that they wear off.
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
		if not BoardGame.STAT_RANGES.has(StringName(description["stat"])):
			reader.problem(
				where, "modifier %d names unknown stat '%s'" % [index, description["stat"]]
			)
		var ticks := int(description.get("ticks", 0))
		if timed and ticks <= 0:
			reader.problem(where, "modifier %d needs ticks above 0" % index)
		if not timed and ticks != 0:
			reader.problem(where, "modifier %d must not have ticks" % index)
	return listed
