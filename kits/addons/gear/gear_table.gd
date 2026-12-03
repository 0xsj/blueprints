class_name GearTable
extends RefCounted
## What a game's gear is made from: the bases, each giving a slot and one
## stat; the affixes a find can also have; and the rarities, which say how
## many. A game reads one from its own definitions with [method read].
## The contract is contracts/behavior/gear.md.

const MAX_ENTRIES := 60
const SLOTS: Array[StringName] = [&"weapon", &"armour", &"charm"]
## What a thing can add to. Damage, life and armour are plain amounts; the
## rest are hundredths: of a chance for crit, and of what they quicken or
## shorten for haste, speed and cooldown. Leech is life for each blow
## that lands. What each does is the game's to decide.
const STATS: Array[StringName] = [
	&"damage", &"life", &"armour", &"crit", &"haste", &"leech", &"speed", &"cooldown"
]

## Each base a thing is made from: id, slot, name, stat, value, per_level.
var bases: Array[Dictionary] = []
## Each thing a find can also have: id, stat, low, high, per_level.
var affixes: Array[Dictionary] = []
## Each rarity, commonest first: id, name, affixes (how many), weight,
## worth (what one sells for is multiplied by), color.
var rarities: Array[Dictionary] = []


## Reads `bases`, `affixes` and `rarities` from a game's definitions,
## noting every problem with the reader it is handed. Every slot must
## have a base.
static func read(data: Dictionary, reader: DefinitionReader) -> GearTable:
	var table := GearTable.new()
	for index in _entries(data, "bases", reader).size():
		var where := "bases[%d]" % index
		table._read_base(reader.entry(data["bases"][index], where), where, reader)
	for index in _entries(data, "affixes", reader).size():
		var where := "affixes[%d]" % index
		table._read_affix(reader.entry(data["affixes"][index], where), where, reader)
	for index in _entries(data, "rarities", reader).size():
		var where := "rarities[%d]" % index
		table._read_rarity(reader.entry(data["rarities"][index], where), where, reader)
	for slot in SLOTS:
		var has := table.bases.any(func(made: Dictionary) -> bool: return made["slot"] == slot)
		if not has:
			reader.problem("bases", "there must be something for the %s slot" % slot)
	return table


func base(id: StringName) -> Dictionary:
	for described in bases:
		if described["id"] == id:
			return described
	return {}


func rarity(id: StringName) -> Dictionary:
	for described in rarities:
		if described["id"] == id:
			return described
	return {}


## How far down the list of rarities one is: 0 for the commonest, -1 for
## one there is not.
func rarity_rank(id: StringName) -> int:
	for index in rarities.size():
		if rarities[index]["id"] == id:
			return index
	return -1


func affix(id: StringName) -> Dictionary:
	for described in affixes:
		if described["id"] == id:
			return described
	return {}


static func _entries(data: Dictionary, key: String, reader: DefinitionReader) -> Array:
	var listed := reader.list(data, key, "definitions")
	if listed.size() > MAX_ENTRIES:
		reader.problem("definitions", "%s must hold at most %d" % [key, MAX_ENTRIES])
		return []
	return listed


func _read_base(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if not base(id).is_empty():
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var slots: Array = SLOTS.map(func(slot: StringName) -> String: return String(slot))
	var stats: Array = STATS.map(func(stat: StringName) -> String: return String(stat))
	(
		bases
		. append(
			{
				"id": id,
				"slot": StringName(reader.choice(source, "slot", where, slots, "weapon")),
				"name": reader.text(source, "name", where),
				"stat": StringName(reader.choice(source, "stat", where, stats, "damage")),
				"value": reader.number(source, "value", where, 0.0, 100000.0, 1.0),
				"per_level": reader.number(source, "per_level", where, 0.0, 10000.0, 0.0, false),
			}
		)
	)


func _read_affix(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if not affix(id).is_empty():
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var stats: Array = STATS.map(func(stat: StringName) -> String: return String(stat))
	var low := reader.number(source, "low", where, 0.0, 100000.0, 1.0)
	(
		affixes
		. append(
			{
				"id": id,
				"stat": StringName(reader.choice(source, "stat", where, stats, "damage")),
				"low": low,
				"high": maxf(reader.number(source, "high", where, 0.0, 100000.0, low), low),
				"per_level": reader.number(source, "per_level", where, 0.0, 10000.0, 0.0, false),
			}
		)
	)


func _read_rarity(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if not rarity(id).is_empty():
		reader.problem(where, "duplicate id '%s'" % id)
		return
	(
		rarities
		. append(
			{
				"id": id,
				"name": reader.text(source, "name", where),
				"affixes": reader.whole(source, "affixes", where, 0, 6, 0),
				"weight": reader.number(source, "weight", where, 0.0, 100000.0, 1.0),
				"worth": reader.number(source, "worth", where, 0.0, 1000.0, 1.0, false),
				"color": reader.color(source, "color", where, Color("#d9dde3")),
			}
		)
	)
