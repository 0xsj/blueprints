class_name SurvivorDefinitions
extends RefCounted
## The game's content: the arena, the player, the weapons and what else a
## level gained can buy, the enemies and when they come, checked on the
## way in. Lengths are metres and times are seconds. The contract is
## contracts/behavior/arena-survivor.md.

## How a weapon does its harm: bolts fly at the nearest enemy, blades
## circle the player, and a pulse hurts everything near them at once.
const KINDS: Array[String] = ["bolt", "blades", "pulse"]
## What a passive adds to: the most health, the speed, how far away gems
## are picked up from, or health back there and then.
const EFFECTS: Array[String] = ["max_health", "speed", "pickup", "heal"]
const MAX_LEVELS := 8
const MAX_PHASES := 40

## How far from its middle the round arena reaches.
var arena_radius: float = 20.0
## How long a run has to be survived.
var run_seconds: float = 180.0
## The most enemies alive at once; no more come in while there are.
var most_enemies: int = 80
## How far from the player enemies come in.
var spawn_distance: float = 13.0
## What an enemy's health is multiplied by is 1 and this much more for
## every minute of the run gone.
var tougher_a_minute: float = 0.5

var player_health: float = 100.0
var player_speed: float = 5.0
var player_radius: float = 0.4
var pickup_range: float = 1.6
## Seconds an enemy touching the player waits before it hurts them again.
var hurt_gap: float = 0.7
## Experience the second level takes, and how much more each one after.
var xp_first: int = 5
var xp_step: int = 3
## How many things are offered when a level is gained.
var offers: int = 3
## The weapon a run begins with.
var first_weapon: StringName = &""

var weapon_ids: Array[StringName] = []
var passive_ids: Array[StringName] = []
var enemy_ids: Array[StringName] = []
## When enemies come: each phase is a dictionary with from (float, the
## second it begins; the latest begun is the one in force), every (float,
## seconds between one lot and the next), count (int, how many a lot) and
## enemies (an Array[StringName] to pick from, one listed twice coming
## twice as often).
var phases: Array[Dictionary] = []
## Enemies that come once: at (float, the second) and enemy (StringName).
var bosses: Array[Dictionary] = []

var _weapons: Dictionary = {}
var _passives: Dictionary = {}
var _enemies: Dictionary = {}


static func load_file(path: String) -> Outcome:
	var loaded := DefinitionReader.load_json(path)
	if loaded.is_failure():
		return loaded
	return from_dictionary(loaded.value())


## Returns the definitions, or a failure whose details list every problem found.
static func from_dictionary(data: Variant) -> Outcome:
	if not (data is Dictionary):
		return Outcome.failure(DefinitionReader.INVALID, "Definitions must be an object.")
	var definitions := SurvivorDefinitions.new()
	var reader := DefinitionReader.new()
	definitions._read(data, reader)
	return reader.outcome(definitions)


## The weapon with this id, or an empty dictionary. A weapon has: id
## (StringName), name and description (String), kind (StringName, one of
## KINDS), color (Color) and levels, an Array with a dictionary for each
## level it can reach: damage (float), cooldown (float, seconds between
## shots or pulses, and between a blade hurting the same enemy twice),
## count (int, bolts a shot or blades), radius (float, how far out blades
## circle or a pulse reaches), speed (float, metres a second for a bolt,
## turns a second for blades) and pierce (int, enemies a bolt goes on
## through).
func weapon(id: StringName) -> Dictionary:
	return _weapons.get(id, {})


## The passive with this id, or an empty dictionary. A passive has: id
## (StringName), name and description (String), effect (StringName, one
## of EFFECTS), amount (float) and most (int, how often it can be taken).
func passive(id: StringName) -> Dictionary:
	return _passives.get(id, {})


## The enemy with this id, or an empty dictionary. An enemy has: id
## (StringName), name (String), health, speed, damage and radius (float),
## xp (int) and color (Color).
func enemy(id: StringName) -> Dictionary:
	return _enemies.get(id, {})


## Experience needed to go from [param level] to the next.
func xp_for(level: int) -> int:
	return xp_first + xp_step * maxi(level - 1, 0)


## The phase in force [param seconds] into a run, or an empty dictionary
## before the first begins.
func phase_at(seconds: float) -> Dictionary:
	var found := {}
	for phase in phases:
		if phase["from"] <= seconds:
			found = phase
	return found


func _read(data: Dictionary, reader: DefinitionReader) -> void:
	var run := reader.object(data, "run", "definitions", false)
	arena_radius = reader.number(run, "arena_radius", "run", 5.0, 200.0, arena_radius, false)
	run_seconds = reader.number(run, "seconds", "run", 10.0, 3600.0, run_seconds, false)
	most_enemies = reader.whole(run, "most_enemies", "run", 1, 400, most_enemies, false)
	spawn_distance = reader.number(run, "spawn_distance", "run", 2.0, 100.0, spawn_distance, false)
	tougher_a_minute = reader.number(
		run, "tougher_a_minute", "run", 0.0, 10.0, tougher_a_minute, false
	)
	offers = reader.whole(run, "offers", "run", 1, 4, offers, false)

	var player := reader.object(data, "player", "definitions", false)
	player_health = reader.number(player, "health", "player", 1.0, 100000.0, player_health, false)
	player_speed = reader.number(player, "speed", "player", 0.5, 50.0, player_speed, false)
	player_radius = reader.number(player, "radius", "player", 0.1, 3.0, player_radius, false)
	pickup_range = reader.number(player, "pickup_range", "player", 0.2, 50.0, pickup_range, false)
	hurt_gap = reader.number(player, "hurt_gap", "player", 0.05, 10.0, hurt_gap, false)
	xp_first = reader.whole(player, "xp_first", "player", 1, 100000, xp_first, false)
	xp_step = reader.whole(player, "xp_step", "player", 0, 100000, xp_step, false)

	var listed := reader.list(data, "weapons", "definitions")
	for index in listed.size():
		var where := "weapons[%d]" % index
		_read_weapon(reader.entry(listed[index], where), where, reader)
	listed = reader.list(data, "passives", "definitions", false, true)
	for index in listed.size():
		var where := "passives[%d]" % index
		_read_passive(reader.entry(listed[index], where), where, reader)
	listed = reader.list(data, "enemies", "definitions")
	for index in listed.size():
		var where := "enemies[%d]" % index
		_read_enemy(reader.entry(listed[index], where), where, reader)

	var first := reader.text(player, "first_weapon", "player", "", false)
	first_weapon = StringName(first) if not first.is_empty() else &""
	if first_weapon == &"" and not weapon_ids.is_empty():
		first_weapon = weapon_ids[0]
	if first_weapon != &"" and not _weapons.has(first_weapon):
		reader.problem("player", "unknown first_weapon '%s'" % first_weapon)

	listed = reader.list(data, "phases", "definitions")
	if listed.size() > MAX_PHASES:
		reader.problem("definitions", "phases must hold at most %d" % MAX_PHASES)
		listed = []
	for index in listed.size():
		var where := "phases[%d]" % index
		_read_phase(reader.entry(listed[index], where), where, reader)
	listed = reader.list(data, "bosses", "definitions", false, true)
	for index in listed.size():
		var where := "bosses[%d]" % index
		var source := reader.entry(listed[index], where)
		if source.is_empty():
			continue
		var enemy_id := StringName(reader.text(source, "enemy", where))
		if not _enemies.has(enemy_id):
			reader.problem(where, "unknown enemy '%s'" % enemy_id)
			continue
		bosses.append(
			{"at": reader.number(source, "at", where, 0.0, 3600.0, 0.0), "enemy": enemy_id}
		)


func _read_weapon(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if _weapons.has(id) or _passives.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var stages: Array[Dictionary] = []
	var listed := reader.list(source, "levels", where)
	if listed.size() > MAX_LEVELS:
		reader.problem(where, "levels must hold at most %d" % MAX_LEVELS)
		return
	for index in listed.size():
		var spot := "%s.levels[%d]" % [where, index]
		var stage := reader.entry(listed[index], spot)
		if stage.is_empty():
			continue
		(
			stages
			. append(
				{
					"damage": reader.number(stage, "damage", spot, 0.0, 100000.0, 1.0),
					"cooldown": reader.number(stage, "cooldown", spot, 0.05, 60.0, 1.0, false),
					"count": reader.whole(stage, "count", spot, 1, 24, 1, false),
					"radius": reader.number(stage, "radius", spot, 0.2, 50.0, 2.0, false),
					"speed": reader.number(stage, "speed", spot, 0.05, 100.0, 12.0, false),
					"pierce": reader.whole(stage, "pierce", spot, 0, 50, 0, false),
				}
			)
		)
	_weapons[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"description": reader.text(source, "description", where),
		"kind": StringName(reader.choice(source, "kind", where, KINDS, KINDS[0])),
		"color": reader.color(source, "color", where, Color.WHITE),
		"levels": stages,
	}
	weapon_ids.append(id)


func _read_passive(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if _weapons.has(id) or _passives.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	_passives[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"description": reader.text(source, "description", where),
		"effect": StringName(reader.choice(source, "effect", where, EFFECTS, EFFECTS[0])),
		"amount": reader.number(source, "amount", where, 0.001, 100000.0, 1.0),
		"most": reader.whole(source, "most", where, 1, 1000, 5, false),
	}
	passive_ids.append(id)


func _read_enemy(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if _enemies.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	_enemies[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"health": reader.number(source, "health", where, 1.0, 1000000.0, 10.0),
		"speed": reader.number(source, "speed", where, 0.05, 50.0, 2.0),
		"damage": reader.number(source, "damage", where, 0.0, 100000.0, 5.0),
		"radius": reader.number(source, "radius", where, 0.1, 5.0, 0.4, false),
		"xp": reader.whole(source, "xp", where, 0, 100000, 1, false),
		"color": reader.color(source, "color", where, Color.WHITE),
	}
	enemy_ids.append(id)


func _read_phase(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var kinds: Array[StringName] = []
	for named: Variant in reader.list(source, "enemies", where):
		if not (named is String) or not _enemies.has(StringName(named)):
			reader.problem(where, "unknown enemy '%s'" % str(named))
			continue
		kinds.append(StringName(named))
	var from := reader.number(source, "from", where, 0.0, 3600.0, 0.0)
	if not phases.is_empty() and from <= phases[-1]["from"]:
		reader.problem(where, "each phase must begin later than the one before")
	(
		phases
		. append(
			{
				"from": from,
				"every": reader.number(source, "every", where, 0.05, 600.0, 1.0),
				"count": reader.whole(source, "count", where, 1, 100, 1, false),
				"enemies": kinds,
			}
		)
	)
