class_name DungeonDefinitions
extends RefCounted
## A dungeon game's content: heroes, enemies, dungeons, affixes, upgrades and
## the numbers of a run, checked on the way in. The contract is
## contracts/behavior/dungeon-run.md.

const MAX_HEALTH := 10000000
const MAX_TICKS := 100000
const MAX_LEVEL := 40
const MAX_PARTY := 5
const MAX_FORCES := 100000
const MAX_VALOR := 100000000
const ROLES: Array[String] = ["tank", "healer", "damage"]
const ABILITY_KINDS: Array[String] = ["shield", "heal", "burst", "interrupt"]
const CAST_TARGETS: Array[String] = ["party", "random", "tank"]
const AFFIX_KINDS: Array[String] = ["none", "bursting", "bolster"]

## Heroes by id: id, name, role, color, health, damage (a tick), healing (a
## tick, to the most hurt hero), armor (the share of a hit that gets
## through), cleave (the share of its damage every other enemy takes) and
## ability: name, description, kind, value, ticks and cooldown.
var heroes: Dictionary = {}
var hero_ids: Array[StringName] = []
## Enemies by id: id, name, color, health, damage (a tick, to whoever it is
## attacking), count (what it adds to the forces when it dies) and cast, which
## is empty or name, ticks (how long it takes), every (ticks from one cast
## ending to the next starting), damage, target and interruptible.
var enemies: Dictionary = {}
var enemy_ids: Array[StringName] = []
## Dungeons by id: id, name, time_limit (ticks), required_forces and
## sections, each a name and packs; a pack is a name, whether it is a boss,
## and its enemies' ids.
var dungeons: Dictionary = {}
var dungeon_ids: Array[StringName] = []
## Affixes by id: id, name, description, from_level, kind, value and
## modifiers. An affix applies to every run at or above its level.
var affixes: Dictionary = {}
var affix_ids: Array[StringName] = []
## Upgrades by id: id, name, description, cost, requires and modifiers.
var upgrades: Dictionary = {}
var upgrade_ids: Array[StringName] = []
## The heroes a new player sets out with.
var party: Array[StringName] = []

var max_level: int = 20
## The most heroes that can set out together.
var party_size: int = 4
## Ticks added to the clock when a hero dies, and again when the whole party
## does.
var death_penalty: int = 10
var wipe_penalty: int = 20
## Ticks it takes to walk to the next section.
var travel_ticks: int = 10
## The share of its health a hero recovers each tick out of combat.
var regen: float = 0.05
## The share of its health a fallen hero stands up with when a fight is won.
var revive_health: float = 0.4
## How much more health and damage enemies have for each level above the
## first, compounding.
var level_health_step: float = 0.08
var level_damage_step: float = 0.08
## The share of the time limit a run must finish within to move the key up
## two levels, and three.
var two_chest: float = 0.8
var three_chest: float = 0.6
var valor_per_level: int = 10
## The chance that an enemy outside a boss pack is a champion in a given
## run, how much more health and damage a champion has, and how many times
## its count it is worth toward the forces. With no chance there are none.
var champion_chance: float = 0.0
var champion_health: float = 1.5
var champion_damage: float = 1.25
var champion_forces: int = 2


static func load_file(path: String) -> Outcome:
	var loaded := DefinitionReader.load_json(path)
	if loaded.is_failure():
		return loaded
	return from_dictionary(loaded.value())


static func from_dictionary(data: Variant) -> Outcome:
	if not (data is Dictionary):
		return Outcome.failure(DefinitionReader.INVALID, "Definitions must be an object.")
	var definitions := DungeonDefinitions.new()
	var reader := DefinitionReader.new()
	definitions._read(data, reader)
	return reader.outcome(definitions)


func hero(id: StringName) -> Dictionary:
	return heroes.get(id, {})


func enemy(id: StringName) -> Dictionary:
	return enemies.get(id, {})


func dungeon(id: StringName) -> Dictionary:
	return dungeons.get(id, {})


func affix(id: StringName) -> Dictionary:
	return affixes.get(id, {})


func upgrade(id: StringName) -> Dictionary:
	return upgrades.get(id, {})


## The affixes a run at this level has, in content order.
func affixes_at(level: int) -> Array[StringName]:
	var active: Array[StringName] = []
	for id in affix_ids:
		if affixes[id]["from_level"] <= level:
			active.append(id)
	return active


## Whether these heroes can set out together: one to party_size of them,
## all known, none twice.
func party_is_valid(members: Array) -> bool:
	if members.is_empty() or members.size() > party_size:
		return false
	var seen := {}
	for member: Variant in members:
		var id := StringName(str(member))
		if not heroes.has(id) or seen.has(id):
			return false
		seen[id] = true
	return true


func _read(data: Dictionary, reader: DefinitionReader) -> void:
	_read_rules(reader.object(data, "rules", "definitions"), reader)
	_read_each(data, "heroes", reader, _read_hero, false)
	_read_each(data, "enemies", reader, _read_enemy, false)
	_read_each(data, "dungeons", reader, _read_dungeon, false)
	_read_each(data, "affixes", reader, _read_affix, true)
	_read_each(data, "upgrades", reader, _read_upgrade, true)
	for id in upgrade_ids:
		for needed: StringName in upgrades[id]["requires"]:
			if not upgrades.has(needed) or needed == id:
				reader.problem("upgrades", "'%s' requires unknown upgrade '%s'" % [id, needed])

	for given: Variant in reader.list(data, "party", "definitions"):
		party.append(StringName(str(given)))
	if not party.is_empty() and not party_is_valid(party):
		reader.problem("party", "must be one to %d different known heroes" % party_size)


func _read_each(
	data: Dictionary, key: String, reader: DefinitionReader, read: Callable, optional: bool
) -> void:
	var listed := reader.list(data, key, "definitions", not optional, optional)
	for index in listed.size():
		var where := "%s[%d]" % [key, index]
		var source := reader.entry(listed[index], where)
		if not source.is_empty():
			read.call(source, where, reader)


func _read_rules(source: Dictionary, reader: DefinitionReader) -> void:
	var where := "rules"
	max_level = reader.whole(source, "max_level", where, 1, MAX_LEVEL, max_level, false)
	party_size = reader.whole(source, "party_size", where, 1, MAX_PARTY, party_size, false)
	death_penalty = reader.whole(source, "death_penalty", where, 0, MAX_TICKS, death_penalty, false)
	wipe_penalty = reader.whole(source, "wipe_penalty", where, 0, MAX_TICKS, wipe_penalty, false)
	travel_ticks = reader.whole(source, "travel_ticks", where, 0, 1000, travel_ticks, false)
	regen = reader.number(source, "regen", where, 0.001, 1.0, regen, false)
	revive_health = reader.number(source, "revive_health", where, 0.01, 1.0, revive_health, false)
	level_health_step = reader.number(
		source, "level_health_step", where, 0.0, 1.0, level_health_step, false
	)
	level_damage_step = reader.number(
		source, "level_damage_step", where, 0.0, 1.0, level_damage_step, false
	)
	two_chest = reader.number(source, "two_chest", where, 0.0, 1.0, two_chest, false)
	three_chest = reader.number(source, "three_chest", where, 0.0, 1.0, three_chest, false)
	if three_chest > two_chest:
		reader.problem(where, "three_chest must not be more than two_chest")
	valor_per_level = reader.whole(
		source, "valor_per_level", where, 0, MAX_VALOR, valor_per_level, false
	)
	champion_chance = reader.number(
		source, "champion_chance", where, 0.0, 1.0, champion_chance, false
	)
	champion_health = reader.number(
		source, "champion_health", where, 1.0, 10.0, champion_health, false
	)
	champion_damage = reader.number(
		source, "champion_damage", where, 1.0, 10.0, champion_damage, false
	)
	champion_forces = reader.whole(source, "champion_forces", where, 1, 10, champion_forces, false)


func _read_hero(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	var id := StringName(reader.text(source, "id", where))
	if heroes.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var at := "%s.ability" % where
	var given := reader.object(source, "ability", where)
	var kind := reader.choice(given, "kind", at, ABILITY_KINDS, "burst")
	# A shield and a burst last a while; a heal and an interrupt are done at once.
	var lasting := kind == "shield" or kind == "burst"
	var ability := {
		"name": reader.text(given, "name", at),
		"description": reader.text(given, "description", at, "", false),
		"kind": kind,
		"value": reader.number(given, "value", at, 0.0, 100.0, 1.0, kind != "interrupt"),
		"ticks": reader.whole(given, "ticks", at, 1, MAX_TICKS, 1, lasting),
		"cooldown": reader.whole(given, "cooldown", at, 1, MAX_TICKS, 1),
	}
	heroes[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"role": reader.choice(source, "role", where, ROLES, "damage"),
		"color": reader.color(source, "color", where, Color.WHITE),
		"health": reader.whole(source, "health", where, 1, MAX_HEALTH, 1),
		"damage": reader.whole(source, "damage", where, 0, MAX_HEALTH, 0),
		"healing": reader.whole(source, "healing", where, 0, MAX_HEALTH, 0, false),
		"armor": reader.number(source, "armor", where, 0.0, 1.0, 1.0, false),
		"cleave": reader.number(source, "cleave", where, 0.0, 1.0, 0.0, false),
		"ability": ability,
	}
	hero_ids.append(id)


func _read_enemy(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	var id := StringName(reader.text(source, "id", where))
	if enemies.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var cast := {}
	if source.has("cast"):
		var at := "%s.cast" % where
		var given := reader.object(source, "cast", where)
		cast = {
			"name": reader.text(given, "name", at),
			"ticks": reader.whole(given, "ticks", at, 1, MAX_TICKS, 1),
			"every": reader.whole(given, "every", at, 1, MAX_TICKS, 1),
			"damage": reader.whole(given, "damage", at, 0, MAX_HEALTH, 0),
			"target": reader.choice(given, "target", at, CAST_TARGETS, "party"),
			"interruptible": reader.flag(given, "interruptible", at, true),
		}
	enemies[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"color": reader.color(source, "color", where, Color.WHITE),
		"health": reader.whole(source, "health", where, 1, MAX_HEALTH, 1),
		"damage": reader.whole(source, "damage", where, 0, MAX_HEALTH, 0),
		"count": reader.whole(source, "count", where, 0, MAX_FORCES, 0, false),
		"cast": cast,
	}
	enemy_ids.append(id)


func _read_dungeon(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	var id := StringName(reader.text(source, "id", where))
	if dungeons.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var sections: Array[Dictionary] = []
	var total := 0
	var listed := reader.list(source, "sections", where)
	for index in listed.size():
		var at := "%s.sections[%d]" % [where, index]
		var given := reader.entry(listed[index], at)
		if given.is_empty():
			continue
		var packs: Array[Dictionary] = []
		var listed_packs := reader.list(given, "packs", at)
		for pack_index in listed_packs.size():
			var pack_at := "%s.packs[%d]" % [at, pack_index]
			var pack := _read_pack(reader.entry(listed_packs[pack_index], pack_at), pack_at, reader)
			if pack.is_empty():
				continue
			for member: StringName in pack["enemies"]:
				total += enemies[member]["count"]
			packs.append(pack)
		sections.append({"name": reader.text(given, "name", at), "packs": packs})
	var required := reader.whole(source, "required_forces", where, 0, MAX_FORCES, 0)
	if required > total:
		reader.problem(where, "requires %d forces but holds only %d" % [required, total])
	dungeons[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"time_limit": reader.whole(source, "time_limit", where, 1, MAX_TICKS, 1),
		"required_forces": required,
		"sections": sections,
	}
	dungeon_ids.append(id)


func _read_pack(source: Dictionary, where: String, reader: DefinitionReader) -> Dictionary:
	if source.is_empty():
		return {}
	var members: Array[StringName] = []
	for given: Variant in reader.list(source, "enemies", where):
		var member := StringName(str(given))
		if enemies.has(member):
			members.append(member)
		else:
			reader.problem(where, "unknown enemy '%s'" % member)
	if members.is_empty():
		return {}
	return {
		"name": reader.text(source, "name", where, enemies[members[0]]["name"], false),
		"boss": reader.flag(source, "boss", where, false),
		"enemies": members,
	}


func _read_affix(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	var id := StringName(reader.text(source, "id", where))
	if affixes.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var kind := reader.choice(source, "kind", where, AFFIX_KINDS, "none", false)
	var changes := _read_modifiers(source, where, reader)
	if kind == "none" and changes.is_empty():
		reader.problem(where, "an affix needs a kind or modifiers")
	affixes[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"description": reader.text(source, "description", where, "", false),
		"from_level": reader.whole(source, "from_level", where, 1, MAX_LEVEL, 1),
		"kind": kind,
		"value": reader.number(source, "value", where, 0.0, 10.0, 0.0, kind != "none"),
		"modifiers": changes,
	}
	affix_ids.append(id)


func _read_upgrade(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	var id := StringName(reader.text(source, "id", where))
	if upgrades.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var needed: Array[StringName] = []
	for given: Variant in reader.list(source, "requires", where, false, true):
		needed.append(StringName(str(given)))
	var changes := _read_modifiers(source, where, reader)
	if changes.is_empty():
		reader.problem(where, "an upgrade needs modifiers")
	upgrades[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"description": reader.text(source, "description", where, "", false),
		"cost": reader.whole(source, "cost", where, 0, MAX_VALOR, 0),
		"requires": needed,
		"modifiers": changes,
	}
	upgrade_ids.append(id)


## A list of modifier descriptions, checked by trying them on a scratch set.
## Every one must name a known stat and last for the whole run.
func _read_modifiers(source: Dictionary, where: String, reader: DefinitionReader) -> Array:
	var listed := reader.list(source, "modifiers", where, false, true)
	var tried := ModifierSet.new().add_all(&"check", listed)
	if tried.is_failure():
		reader.problem(where, "modifier %d cannot be used" % tried.details().get("index", 0))
		return []
	for index in listed.size():
		var description: Dictionary = listed[index]
		if not DungeonRun.STAT_RANGES.has(StringName(description["stat"])):
			reader.problem(
				where, "modifier %d names unknown stat '%s'" % [index, description["stat"]]
			)
		if int(description.get("ticks", 0)) != 0:
			reader.problem(where, "modifier %d must not have ticks" % index)
	return listed
