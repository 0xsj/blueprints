class_name CrawlDefinitions
extends RefCounted
## The game's content: the hero, their skills, the enemies, the floors of
## the dungeon, and what things can be found and how they are made, checked
## on the way in. Distances are metres and times seconds. The contract is
## contracts/behavior/relic-crawl.md.

const MAX_ENTRIES := 60
const SLOTS: Array[StringName] = [&"weapon", &"armour", &"charm"]
## What a thing can add to. Damage, life and armour are plain amounts; the
## rest are hundredths: of a chance for crit, and of what they quicken
## or shorten for haste, speed and cooldown. Leech is life for each blow
## that lands.
const STATS: Array[StringName] = [
	&"damage", &"life", &"armour", &"crit", &"haste", &"leech", &"speed", &"cooldown"
]
const SKILL_KINDS: Array[String] = ["around", "dash"]
const ENEMY_KINDS: Array[String] = ["melee", "ranged", "boss"]

## The hero before anything is worn: life, damage, speed, radius, reach
## and arc (degrees) of a blow, attack_seconds between blows,
## life_per_level, damage_per_level, xp_base and xp_growth for the levels,
## potions to a floor, potion_heals (a share of full life), bag (how many
## things it holds), pickup (how near a thing is picked up), and
## most_level.
var hero: Dictionary = {}
## Each skill: id, name, kind (&"around" or &"dash"), damage (times the
## hero's), reach or distance, cooldown.
var skills: Array[Dictionary] = []
## Each enemy: id, name, kind, life, damage, speed, radius, reach,
## windup (seconds a blow is shown before it lands), rest (seconds
## between blows), xp, gold_low, gold_high, color, and for those that
## shoot: shot_speed and volley (how many at once).
var enemies: Dictionary = {}
var enemy_ids: Array[StringName] = []
## Each floor: id, name, rooms (int), danger (int, what its enemies and
## its finds are scaled by), packs (an Array of Arrays of {enemy, count}),
## boss (StringName) and guard (a pack that stands with the boss).
var floors: Array[Dictionary] = []
## Each base a thing is made from: id, slot, name, stat, value, per_level.
var bases: Array[Dictionary] = []
## Each thing a find can also have: id, stat, low, high, per_level.
var affixes: Array[Dictionary] = []
## Each rarity, commonest first: id, name, affixes (how many), weight,
## worth (what one sells for is multiplied by), color.
var rarities: Array[Dictionary] = []
## The chance an enemy leaves a thing, how many a boss leaves, and how
## much each floor's danger adds to an enemy's life, damage and xp.
var drop_chance := 0.15
var boss_drops := 2
var life_growth := 0.3
var damage_growth := 0.18
var xp_growth := 0.25
## How much more dangerous every floor is each time the dungeon is
## cleared and begun again.
var deeper := 5


static func load_file(path: String) -> Outcome:
	var loaded := DefinitionReader.load_json(path)
	if loaded.is_failure():
		return loaded
	return from_dictionary(loaded.value())


## Returns the definitions, or a failure whose details list every problem found.
static func from_dictionary(data: Variant) -> Outcome:
	if not (data is Dictionary):
		return Outcome.failure(DefinitionReader.INVALID, "Definitions must be an object.")
	var definitions := CrawlDefinitions.new()
	var reader := DefinitionReader.new()
	definitions._read(data, reader)
	return reader.outcome(definitions)


func enemy(id: StringName) -> Dictionary:
	return enemies.get(id, {})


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


func floor_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for described in floors:
		ids.append(described["id"])
	return ids


## The xp that takes a hero from [param level] to the next.
func xp_for(level: int) -> int:
	return int(round(float(hero["xp_base"]) * pow(float(hero["xp_growth"]), level - 1)))


func _read(data: Dictionary, reader: DefinitionReader) -> void:
	_read_hero(reader.object(data, "hero", "definitions"), reader)
	for index in _entries(data, "skills", reader).size():
		var where := "skills[%d]" % index
		_read_skill(reader.entry(data["skills"][index], where), where, reader)
	for index in _entries(data, "enemies", reader).size():
		var where := "enemies[%d]" % index
		_read_enemy(reader.entry(data["enemies"][index], where), where, reader)
	for index in _entries(data, "bases", reader).size():
		var where := "bases[%d]" % index
		_read_base(reader.entry(data["bases"][index], where), where, reader)
	for index in _entries(data, "affixes", reader).size():
		var where := "affixes[%d]" % index
		_read_affix(reader.entry(data["affixes"][index], where), where, reader)
	for index in _entries(data, "rarities", reader).size():
		var where := "rarities[%d]" % index
		_read_rarity(reader.entry(data["rarities"][index], where), where, reader)
	for index in _entries(data, "floors", reader).size():
		var where := "floors[%d]" % index
		_read_floor(reader.entry(data["floors"][index], where), where, reader)
	var finds := reader.object(data, "finds", "definitions", false)
	drop_chance = reader.number(finds, "drop_chance", "finds", 0.0, 1.0, drop_chance, false)
	boss_drops = reader.whole(finds, "boss_drops", "finds", 0, 10, boss_drops, false)
	var scaling := reader.object(data, "scaling", "definitions", false)
	life_growth = reader.number(scaling, "life", "scaling", 0.0, 5.0, life_growth, false)
	damage_growth = reader.number(scaling, "damage", "scaling", 0.0, 5.0, damage_growth, false)
	xp_growth = reader.number(scaling, "xp", "scaling", 0.0, 5.0, xp_growth, false)
	deeper = reader.whole(scaling, "deeper", "scaling", 0, 100, deeper, false)
	for slot in SLOTS:
		if not bases.any(func(described: Dictionary) -> bool: return described["slot"] == slot):
			reader.problem("bases", "there must be something for the %s slot" % slot)


func _entries(data: Dictionary, key: String, reader: DefinitionReader) -> Array:
	var listed := reader.list(data, key, "definitions")
	if listed.size() > MAX_ENTRIES:
		reader.problem("definitions", "%s must hold at most %d" % [key, MAX_ENTRIES])
		return []
	return listed


func _read_hero(source: Dictionary, reader: DefinitionReader) -> void:
	hero = {
		"life": reader.number(source, "life", "hero", 1.0, 100000.0, 100.0),
		"damage": reader.number(source, "damage", "hero", 0.1, 100000.0, 10.0),
		"speed": reader.number(source, "speed", "hero", 0.5, 30.0, 6.0),
		"radius": reader.number(source, "radius", "hero", 0.1, 2.0, 0.45, false),
		"reach": reader.number(source, "reach", "hero", 0.5, 10.0, 2.2),
		"arc": reader.number(source, "arc", "hero", 10.0, 360.0, 110.0, false),
		"attack_seconds": reader.number(source, "attack_seconds", "hero", 0.1, 5.0, 0.4),
		"life_per_level": reader.number(source, "life_per_level", "hero", 0.0, 1000.0, 12.0),
		"damage_per_level": reader.number(source, "damage_per_level", "hero", 0.0, 1000.0, 1.0),
		"xp_base": reader.whole(source, "xp_base", "hero", 1, 1000000, 40),
		"xp_growth": reader.number(source, "xp_growth", "hero", 1.0, 3.0, 1.3),
		"most_level": reader.whole(source, "most_level", "hero", 1, 200, 40, false),
		"potions": reader.whole(source, "potions", "hero", 0, 20, 3),
		"potion_heals": reader.number(source, "potion_heals", "hero", 0.0, 1.0, 0.4),
		"bag": reader.whole(source, "bag", "hero", 1, 60, 12),
		"pickup": reader.number(source, "pickup", "hero", 0.2, 10.0, 1.2, false),
	}


func _read_skill(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if skills.any(func(described: Dictionary) -> bool: return described["id"] == id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	(
		skills
		. append(
			{
				"id": id,
				"name": reader.text(source, "name", where),
				"kind": StringName(reader.choice(source, "kind", where, SKILL_KINDS, "around")),
				"damage": reader.number(source, "damage", where, 0.0, 100.0, 1.0),
				"reach": reader.number(source, "reach", where, 0.5, 30.0, 3.0, false),
				"distance": reader.number(source, "distance", where, 0.5, 30.0, 5.0, false),
				"cooldown": reader.number(source, "cooldown", where, 0.1, 600.0, 5.0),
			}
		)
	)


func _read_enemy(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if enemies.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var kind := StringName(reader.choice(source, "kind", where, ENEMY_KINDS, "melee"))
	var low := reader.whole(source, "gold_low", where, 0, 100000, 0, false)
	var described := {
		"id": id,
		"name": reader.text(source, "name", where),
		"kind": kind,
		"life": reader.number(source, "life", where, 1.0, 1000000.0, 20.0),
		"damage": reader.number(source, "damage", where, 0.0, 100000.0, 5.0),
		"speed": reader.number(source, "speed", where, 0.0, 30.0, 3.0),
		"radius": reader.number(source, "radius", where, 0.1, 5.0, 0.45, false),
		"reach": reader.number(source, "reach", where, 0.3, 40.0, 1.4),
		"windup": reader.number(source, "windup", where, 0.05, 10.0, 0.5),
		"rest": reader.number(source, "rest", where, 0.0, 60.0, 1.0),
		"xp": reader.whole(source, "xp", where, 0, 1000000, 5),
		"gold_low": low,
		"gold_high": maxi(reader.whole(source, "gold_high", where, 0, 100000, low, false), low),
		"color": reader.color(source, "color", where, Color("#8a5a44")),
		"shot_speed": reader.number(source, "shot_speed", where, 0.5, 60.0, 9.0, false),
		"volley":
		reader.whole(source, "volley", where, 0, 12, 1 if kind == &"ranged" else 0, false),
	}
	enemies[id] = described
	enemy_ids.append(id)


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


func _read_floor(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if floor_ids().has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var packs: Array = []
	var listed := reader.list(source, "packs", where)
	for index in listed.size():
		var spot := "%s.packs[%d]" % [where, index]
		if listed[index] is Array:
			packs.append(_read_pack(listed[index], spot, reader))
		else:
			reader.problem(spot, "a pack is a list of enemies and how many")
	var guard: Variant = source.get("guard", [])
	var boss := StringName(reader.text(source, "boss", where))
	if not enemies.has(boss):
		reader.problem(where, "boss '%s' is not an enemy" % boss)
	(
		floors
		. append(
			{
				"id": id,
				"name": reader.text(source, "name", where),
				"rooms": reader.whole(source, "rooms", where, 3, 12, 5),
				"danger": reader.whole(source, "danger", where, 1, 500, floors.size() + 1, false),
				"packs": packs,
				"boss": boss,
				"guard": _read_pack(guard, where + ".guard", reader) if guard is Array else [],
			}
		)
	)


func _read_pack(listed: Array, where: String, reader: DefinitionReader) -> Array:
	var pack: Array = []
	for index in listed.size():
		var spot := "%s[%d]" % [where, index]
		var member := reader.entry(listed[index], spot)
		if member.is_empty():
			continue
		var id := StringName(reader.text(member, "enemy", spot))
		if not enemies.has(id):
			reader.problem(spot, "'%s' is not an enemy" % id)
			continue
		pack.append({"enemy": id, "count": reader.whole(member, "count", spot, 1, 20, 1)})
	return pack
