class_name RealmDefinitions
extends RefCounted
## The game's content: the hero, their skills, the enemies, what gear is
## made from, and the island with its places, people, camps, things to
## gather and quests, checked on the way in. Distances are metres and
## times seconds. The contract is contracts/behavior/realm-walk.md.

const MAX_ENTRIES := 80
const SKILL_KINDS: Array[String] = ["around", "dash"]
const ENEMY_KINDS: Array[String] = ["melee", "ranged"]
const PLACE_KINDS: Array[String] = ["village", "grove", "ruin", "peak", "shore"]
const STEP_KINDS: Array[String] = ["kill", "gather", "talk", "visit"]

## As the relic crawl's hero, and besides: regen (the share of full life
## that comes back each second out of a fight) and interact (how near a
## person or a thing has to be).
var hero: Dictionary = {}
var skills: Array[Dictionary] = []
## Each enemy: id, name, kind, life, damage, speed, radius, reach, windup,
## rest, xp, gold_low, gold_high, color, shot_speed.
var enemies: Dictionary = {}
var enemy_ids: Array[StringName] = []
var gear: GearTable
var world: RealmWorld
## Where a new hero begins and a fallen one wakes: a place's id.
var start := &""
## Each place: id, name, kind, at (Vector2), radius, safe (bool), xp.
var places: Dictionary = {}
var place_ids: Array[StringName] = []
## Each person: id, name, at (Vector2), says (String).
var npcs: Dictionary = {}
var npc_ids: Array[StringName] = []
## Each camp: id, at, radius, danger (int), pack (an Array of {enemy,
## count}), boss (StringName, or none) and respawn (seconds).
var camps: Array[Dictionary] = []
## What can be gathered: id to {id, name, color}; and where: each node
## has id, what (a material) and at.
var materials: Dictionary = {}
var nodes: Array[Dictionary] = []
## Each quest: id, name, giver (a person), needs (a quest, or none),
## offer and thanks (String), steps (each with kind and enemy, what, npc
## or place, and count), and reward: xp, gold, and optionally slot and
## least for a thing.
var quests: Dictionary = {}
var quest_ids: Array[StringName] = []
var drop_chance := 0.12
var life_growth := 0.35
var damage_growth := 0.22
var xp_growth := 0.3
## How long a thing gathered takes to grow back.
var regrow := 120.0


static func load_file(path: String) -> Outcome:
	var loaded := DefinitionReader.load_json(path)
	if loaded.is_failure():
		return loaded
	return from_dictionary(loaded.value())


## Returns the definitions, or a failure whose details list every problem found.
static func from_dictionary(data: Variant) -> Outcome:
	if not (data is Dictionary):
		return Outcome.failure(DefinitionReader.INVALID, "Definitions must be an object.")
	var definitions := RealmDefinitions.new()
	var reader := DefinitionReader.new()
	definitions._read(data, reader)
	return reader.outcome(definitions)


func enemy(id: StringName) -> Dictionary:
	return enemies.get(id, {})


func place(id: StringName) -> Dictionary:
	return places.get(id, {})


func npc(id: StringName) -> Dictionary:
	return npcs.get(id, {})


func quest(id: StringName) -> Dictionary:
	return quests.get(id, {})


func xp_for(level: int) -> int:
	return int(round(float(hero["xp_base"]) * pow(float(hero["xp_growth"]), level - 1)))


func _read(data: Dictionary, reader: DefinitionReader) -> void:
	_read_hero(reader.object(data, "hero", "definitions"), reader)
	var land := reader.object(data, "world", "definitions")
	world = RealmWorld.create(
		reader.number(land, "size", "world", 80.0, 4000.0, 300.0),
		reader.whole(land, "seed", "world", 0, 1000000, 1),
		reader.number(land, "sea", "world", -50.0, 50.0, 0.0, false)
	)
	for index in _entries(data, "skills", reader).size():
		var where := "skills[%d]" % index
		_read_skill(reader.entry(data["skills"][index], where), where, reader)
	for index in _entries(data, "enemies", reader).size():
		var where := "enemies[%d]" % index
		_read_enemy(reader.entry(data["enemies"][index], where), where, reader)
	gear = GearTable.read(data, reader)
	for index in _entries(data, "places", reader).size():
		var where := "places[%d]" % index
		_read_place(reader.entry(data["places"][index], where), where, reader)
	start = StringName(reader.text(land, "start", "world"))
	if not places.has(start):
		reader.problem("world", "start '%s' is not a place" % start)
	for index in _entries(data, "npcs", reader).size():
		var where := "npcs[%d]" % index
		_read_npc(reader.entry(data["npcs"][index], where), where, reader)
	for index in _entries(data, "camps", reader).size():
		var where := "camps[%d]" % index
		_read_camp(reader.entry(data["camps"][index], where), where, reader)
	for index in _entries(data, "materials", reader).size():
		var where := "materials[%d]" % index
		var source := reader.entry(data["materials"][index], where)
		if not source.is_empty():
			var id := StringName(reader.text(source, "id", where))
			materials[id] = {
				"id": id,
				"name": reader.text(source, "name", where),
				"color": reader.color(source, "color", where, Color("#6fae5c")),
			}
	for index in _entries(data, "nodes", reader).size():
		var where := "nodes[%d]" % index
		var source := reader.entry(data["nodes"][index], where)
		if source.is_empty():
			continue
		var what := StringName(reader.text(source, "what", where))
		if not materials.has(what):
			reader.problem(where, "'%s' is not something to gather" % what)
			continue
		nodes.append({"id": nodes.size(), "what": what, "at": _spot(source, where, reader)})
	for index in _entries(data, "quests", reader).size():
		var where := "quests[%d]" % index
		_read_quest(reader.entry(data["quests"][index], where), where, reader)
	var finds := reader.object(data, "finds", "definitions", false)
	drop_chance = reader.number(finds, "drop_chance", "finds", 0.0, 1.0, drop_chance, false)
	regrow = reader.number(finds, "regrow", "finds", 1.0, 100000.0, regrow, false)
	var scaling := reader.object(data, "scaling", "definitions", false)
	life_growth = reader.number(scaling, "life", "scaling", 0.0, 5.0, life_growth, false)
	damage_growth = reader.number(scaling, "damage", "scaling", 0.0, 5.0, damage_growth, false)
	xp_growth = reader.number(scaling, "xp", "scaling", 0.0, 5.0, xp_growth, false)


func _entries(data: Dictionary, key: String, reader: DefinitionReader) -> Array:
	var listed := reader.list(data, key, "definitions")
	if listed.size() > MAX_ENTRIES:
		reader.problem("definitions", "%s must hold at most %d" % [key, MAX_ENTRIES])
		return []
	return listed


## A place written as [x, y], which must be on dry ground.
func _spot(source: Dictionary, where: String, reader: DefinitionReader) -> Vector2:
	var written: Variant = source.get("at")
	var ok: bool = written is Array and (written as Array).size() == 2
	if ok:
		for part: Variant in written:
			ok = ok and (part is float or part is int) and is_finite(part)
	if not ok:
		reader.problem(where, "at must be two numbers")
		return Vector2.ZERO
	var point := Vector2(written[0], written[1])
	if world != null and not world.is_open(point, 0.6):
		reader.problem(where, "at (%s, %s) is in the sea" % [written[0], written[1]])
	return point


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
		"regen": reader.number(source, "regen", "hero", 0.0, 1.0, 0.04, false),
		"interact": reader.number(source, "interact", "hero", 0.5, 10.0, 2.6, false),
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
	var low := reader.whole(source, "gold_low", where, 0, 100000, 0, false)
	enemies[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"kind": StringName(reader.choice(source, "kind", where, ENEMY_KINDS, "melee")),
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
	}
	enemy_ids.append(id)


func _read_place(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if places.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	places[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"kind": StringName(reader.choice(source, "kind", where, PLACE_KINDS, "village")),
		"at": _spot(source, where, reader),
		"radius": reader.number(source, "radius", where, 2.0, 200.0, 14.0, false),
		"safe": reader.flag(source, "safe", where, false),
		"xp": reader.whole(source, "xp", where, 0, 1000000, 10, false),
	}
	place_ids.append(id)


func _read_npc(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if npcs.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	npcs[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"at": _spot(source, where, reader),
		"says": reader.text(source, "says", where),
		"color": reader.color(source, "color", where, Color("#c98a4b")),
	}
	npc_ids.append(id)


func _read_camp(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var pack: Array = []
	var listed := reader.list(source, "pack", where)
	for index in listed.size():
		var spot := "%s.pack[%d]" % [where, index]
		var member := reader.entry(listed[index], spot)
		if member.is_empty():
			continue
		var id := StringName(reader.text(member, "enemy", spot))
		if not enemies.has(id):
			reader.problem(spot, "'%s' is not an enemy" % id)
			continue
		pack.append({"enemy": id, "count": reader.whole(member, "count", spot, 1, 20, 1)})
	var boss := StringName(reader.text(source, "boss", where, "", false))
	if boss != &"" and not enemies.has(boss):
		reader.problem(where, "boss '%s' is not an enemy" % boss)
		boss = &""
	(
		camps
		. append(
			{
				"id": camps.size(),
				"at": _spot(source, where, reader),
				"radius": reader.number(source, "radius", where, 2.0, 60.0, 8.0, false),
				"danger": reader.whole(source, "danger", where, 1, 500, 1),
				"pack": pack,
				"boss": boss,
				"respawn": reader.number(source, "respawn", where, 1.0, 100000.0, 90.0, false),
			}
		)
	)


func _read_quest(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if quests.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var giver := StringName(reader.text(source, "giver", where))
	if not npcs.has(giver):
		reader.problem(where, "giver '%s' is not a person" % giver)
	var needs := StringName(reader.text(source, "needs", where, "", false))
	if needs != &"" and not quests.has(needs):
		reader.problem(where, "needs '%s', which is not a quest written before it" % needs)
	var steps: Array[Dictionary] = []
	var listed := reader.list(source, "steps", where)
	for index in listed.size():
		var spot := "%s.steps[%d]" % [where, index]
		var step := _read_step(reader.entry(listed[index], spot), spot, reader)
		if not step.is_empty():
			steps.append(step)
	var prize := reader.object(source, "reward", where, false)
	var slots: Array = GearTable.SLOTS.map(func(slot: StringName) -> String: return String(slot))
	var least := StringName(reader.text(prize, "least", where, "", false))
	if least != &"" and gear != null and gear.rarity(least).is_empty():
		reader.problem(where, "reward's least '%s' is not a rarity" % least)
	quests[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"giver": giver,
		"needs": needs,
		"offer": reader.text(source, "offer", where),
		"thanks": reader.text(source, "thanks", where),
		"steps": steps,
		"xp": reader.whole(prize, "xp", where, 0, 1000000, 0, false),
		"gold": reader.whole(prize, "gold", where, 0, 1000000, 0, false),
		"slot": StringName(reader.choice(prize, "slot", where, slots, "", false)),
		"least": least,
	}
	quest_ids.append(id)


func _read_step(source: Dictionary, where: String, reader: DefinitionReader) -> Dictionary:
	if source.is_empty():
		return {}
	var kind := StringName(reader.choice(source, "kind", where, STEP_KINDS, "kill"))
	var key := {&"kill": "enemy", &"gather": "what", &"talk": "npc", &"visit": "place"}
	var known := {&"kill": enemies, &"gather": materials, &"talk": npcs, &"visit": places}
	var target := StringName(reader.text(source, key[kind], where))
	if not (known[kind] as Dictionary).has(target):
		reader.problem(where, "%s '%s' is not one there is" % [key[kind], target])
		return {}
	var counted := kind == &"kill" or kind == &"gather"
	return {
		"kind": kind,
		"target": target,
		"count": reader.whole(source, "count", where, 1, 1000, 1, counted) if counted else 1,
	}
