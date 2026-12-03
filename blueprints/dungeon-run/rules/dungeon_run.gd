class_name DungeonRun
extends RefCounted
## One timed run through a dungeon: a party pulls packs of enemies, fights
## them tick by tick, and must kill every boss and enough of the rest before
## the clock runs out to move its key up. The run holds no nodes and takes no
## time: the scene calls step() for each tick. The contract is
## contracts/behavior/dungeon-run.md.

enum Phase { PLAYING, DONE, ABANDONED }

const MAX_FEED := 40
const NONE := -1
const _CHAMPION_STREAM := 1

## Numbers an affix or an upgrade can change, with the range each may take.
## All start at 1. The enemy numbers apply to enemies outside boss packs and
## the boss numbers to those inside them.
const STAT_RANGES := {
	&"hero_damage": Vector2(0.0, 100.0),
	&"hero_health": Vector2(0.1, 100.0),
	&"healing": Vector2(0.0, 100.0),
	&"damage_taken": Vector2(0.0, 100.0),
	&"cooldown": Vector2(0.1, 10.0),
	&"regen": Vector2(0.0, 100.0),
	&"enemy_health": Vector2(0.1, 100.0),
	&"enemy_damage": Vector2(0.0, 100.0),
	&"boss_health": Vector2(0.1, 100.0),
	&"boss_damage": Vector2(0.0, 100.0),
}

var definitions: DungeonDefinitions:
	get:
		return _definitions

var phase: Phase:
	get:
		return _phase

var dungeon_id: StringName:
	get:
		return _dungeon_id

var level: int:
	get:
		return _level

var run_seed: int:
	get:
		return _run_seed

## Ticks stepped through so far, walking included.
var tick: int:
	get:
		return _tick

## Ticks added to the clock by deaths and wipes.
var penalty: int:
	get:
		return _penalty

var time_limit: int:
	get:
		return _dungeon["time_limit"]

## The section the party is in.
var section: int:
	get:
		return _section

## What the enemies killed so far add up to, and what the run needs.
var forces: int:
	get:
		return _forces

var required_forces: int:
	get:
		return _dungeon["required_forces"]

var deaths: int:
	get:
		return _deaths

## How many entries have been added to the feed since this object was made.
## The feed keeps only the most recent, so the scene compares this before
## and after to know how many of them are new.
var reported: int:
	get:
		return _feed.total

var _definitions: DungeonDefinitions
var _dungeon: Dictionary = {}
var _dungeon_id := &""
var _level := 1
var _rng: SeededRng
var _run_seed := 0
var _phase := Phase.PLAYING
var _tick := 0
var _penalty := 0
var _section := 0
var _forces := 0
var _deaths := 0
var _party: Array[StringName] = []
var _upgrades: Array[StringName] = []
var _affixes: Array[StringName] = []
var _modifiers := ModifierSet.new()
var _heroes: Array[Dictionary] = []
var _enemies: Array[Dictionary] = []
var _packs: Array[Dictionary] = []
## Enemies in the fight, in the order they joined it.
var _engaged: Array[int] = []
var _focus := NONE
var _feed := EventLog.new(MAX_FEED)


## Starts a run of a dungeon at a key level with a party of hero ids and the
## upgrades the player owns. Fails with unknown_dungeon, bad_level, bad_party
## or unknown_upgrade.
static func create(
	content: DungeonDefinitions,
	dungeon: StringName,
	key_level: int,
	party: Array,
	seed_value: int,
	upgrades: Array = []
) -> Outcome:
	var run := DungeonRun.new()
	run._run_seed = seed_value
	var refused := run._set_up(content, dungeon, key_level, party, upgrades)
	if refused != null:
		return refused
	run._rng = SeededRng.new(seed_value)
	return Outcome.success(run)


func hero_count() -> int:
	return _heroes.size()


## One hero as plain values: index, id, name, role, color, health,
## max_health, dead, cooldown (ticks until the ability is ready), shield and
## burst (ticks either has left), and ability (its description from the
## content).
func hero(index: int) -> Dictionary:
	if index < 0 or index >= _heroes.size():
		return {}
	var source := _heroes[index]
	var described := _definitions.hero(source["id"])
	return {
		"index": index,
		"id": source["id"],
		"name": described["name"],
		"role": described["role"],
		"color": described["color"],
		"health": source["health"],
		"max_health": source["max_health"],
		"dead": source["dead"],
		"cooldown": source["cooldown"],
		"shield": source["shield"],
		"burst": source["burst"],
		"ability": described["ability"],
	}


func section_count() -> int:
	var sections: Array = _dungeon["sections"]
	return sections.size()


func section_name(index: int) -> String:
	var sections: Array = _dungeon["sections"]
	if index < 0 or index >= sections.size():
		return ""
	return sections[index]["name"]


func pack_count() -> int:
	return _packs.size()


## One pack as plain values: index, name, section, boss, enemies (ids),
## count (the forces it is still worth) and state: &"waiting", &"fighting"
## or &"cleared".
func pack(index: int) -> Dictionary:
	if index < 0 or index >= _packs.size():
		return {}
	var source := _packs[index]
	var alive := 0
	var fighting := false
	for id: int in source["enemies"]:
		var member := _enemies[id]
		if member["health"] > 0:
			alive += 1
		fighting = fighting or member["engaged"]
	var state := &"waiting"
	if alive == 0:
		state = &"cleared"
	elif fighting:
		state = &"fighting"
	return {
		"index": index,
		"name": source["name"],
		"section": source["section"],
		"boss": source["boss"],
		"enemies": source["enemies"].duplicate(),
		"count": _worth(source),
		"state": state,
	}


func enemy_count() -> int:
	return _enemies.size()


## One enemy as plain values: id, kind, name, color, pack, boss, champion,
## count (the forces it is worth), health, max_health, alive, engaged, damage
## (a hit of its now, before armor), and its cast: cast_name (empty when it
## has none), casting (ticks until it lands, 0 when not casting), cast_ticks
## (how long the cast takes) and interruptible.
func enemy(id: int) -> Dictionary:
	if id < 0 or id >= _enemies.size():
		return {}
	var source := _enemies[id]
	var described := _definitions.enemy(source["kind"])
	var cast: Dictionary = described["cast"]
	return {
		"id": id,
		"kind": source["kind"],
		"name": described["name"],
		"color": described["color"],
		"pack": source["pack"],
		"boss": source["boss"],
		"champion": source["champion"],
		"count": source["count"],
		"health": source["health"],
		"max_health": source["max_health"],
		"alive": source["health"] > 0,
		"engaged": source["engaged"],
		"damage": _enemy_hit(source, described["damage"]),
		"cast_name": cast.get("name", ""),
		"casting": source["casting"],
		"cast_ticks": cast.get("ticks", 0),
		"interruptible": cast.get("interruptible", false),
	}


## The enemies in the fight, in the order they joined it.
func engaged() -> Array[int]:
	return _engaged.duplicate()


func in_combat() -> bool:
	return not _engaged.is_empty()


## The enemy the party is attacking: the one chosen with set_focus while it
## lives, otherwise the first that joined the fight. NONE out of combat.
func focus() -> int:
	if _focus != NONE and _enemies[_focus]["engaged"]:
		return _focus
	return _engaged[0] if not _engaged.is_empty() else NONE


## The clock: ticks stepped through plus penalties.
func elapsed() -> int:
	return _tick + _penalty


## Ticks left before the run is no longer in time; never below zero.
func time_left() -> int:
	return maxi(time_limit - elapsed(), 0)


## The affixes this run has, in content order.
func affixes() -> Array[StringName]:
	return _affixes.duplicate()


func party() -> Array[StringName]:
	return _party.duplicate()


func bosses_left() -> int:
	var left := 0
	for source in _packs:
		if source["boss"] and not _cleared(source):
			left += 1
	return left


## What a number affixes and upgrades can change is worth in this run.
func stat(name: StringName) -> float:
	if not STAT_RANGES.has(name):
		return 0.0
	return _modifiers.value_of(name, 1.0)


## The most recent happenings, oldest first. Each has kind, text, tick, and
## hero and enemy (NONE when it is about no particular one).
func feed() -> Array[Dictionary]:
	return _feed.recent()


## What has been reported since [member reported] was
## [param reported_before], oldest first, as far as the feed still holds it.
func feed_since(reported_before: int) -> Array[Dictionary]:
	return _feed.since(reported_before)


## How the run went, once it is over: completed, timed, chests (0 to 3),
## key_change (levels the key moves by), level, elapsed, limit, deaths,
## forces and valor (the reward). Empty while the run is being played.
func result() -> Dictionary:
	if _phase == Phase.PLAYING:
		return {}
	var completed := _phase == Phase.DONE
	var chests := 0
	if completed and elapsed() <= time_limit:
		chests = 1
		if elapsed() <= floori(time_limit * _definitions.two_chest):
			chests = 2
		if elapsed() <= floori(time_limit * _definitions.three_chest):
			chests = 3
	var valor := 0
	if completed:
		valor = _definitions.valor_per_level * _level * (2 if chests > 0 else 1)
	return {
		"completed": completed,
		"timed": chests > 0,
		"chests": chests,
		"key_change": chests if chests > 0 else -1,
		"dungeon": _dungeon_id,
		"level": _level,
		"elapsed": elapsed(),
		"limit": time_limit,
		"deaths": _deaths,
		"forces": _forces,
		"valor": mini(valor, DungeonDefinitions.MAX_VALOR),
	}


## Brings a pack in the party's section into the fight. It can be done in
## the middle of a fight.
func pull(pack_index: int) -> Outcome:
	if _phase != Phase.PLAYING:
		return Outcome.failure(&"over", "The run is over.")
	if pack_index < 0 or pack_index >= _packs.size():
		return Outcome.failure(&"unknown_pack", "There is no such pack.")
	var source := _packs[pack_index]
	if source["section"] != _section:
		return Outcome.failure(&"not_here", "That pack is in another part of the dungeon.")
	if _cleared(source):
		return Outcome.failure(&"cleared", "That pack is already dead.")
	var joined := 0
	var led := false
	for id: int in source["enemies"]:
		var member := _enemies[id]
		if member["health"] > 0 and not member["engaged"]:
			member["engaged"] = true
			_engaged.append(id)
			joined += 1
			led = led or member["champion"]
	if joined == 0:
		return Outcome.failure(&"already_fighting", "That pack is already in the fight.")
	var first: int = source["enemies"][0]
	var said := "%s joins the fight, with a champion." if led else "%s joins the fight."
	var kind := &"pull_champion" if led else &"pull"
	_report(kind, said % source["name"], NONE, first, source["name"])
	return Outcome.success(joined)


## Chooses the enemy the party attacks.
func set_focus(enemy_id: int) -> Outcome:
	if _phase != Phase.PLAYING:
		return Outcome.failure(&"over", "The run is over.")
	if enemy_id < 0 or enemy_id >= _enemies.size() or not _enemies[enemy_id]["engaged"]:
		return Outcome.failure(&"not_fighting", "That enemy is not in the fight.")
	_focus = enemy_id
	return Outcome.success()


## Uses a hero's ability and starts its cooldown.
func use_ability(hero_index: int) -> Outcome:
	if _phase != Phase.PLAYING:
		return Outcome.failure(&"over", "The run is over.")
	if hero_index < 0 or hero_index >= _heroes.size():
		return Outcome.failure(&"unknown_hero", "There is no such hero.")
	var source := _heroes[hero_index]
	if source["dead"]:
		return Outcome.failure(&"dead", "A fallen hero can do nothing.")
	if source["cooldown"] > 0:
		return Outcome.failure(&"cooling_down", "Not ready yet.", {"ticks": source["cooldown"]})
	var described := _definitions.hero(source["id"])
	var ability: Dictionary = described["ability"]
	match ability["kind"]:
		"shield":
			source["shield"] = ability["ticks"]
		"burst":
			source["burst"] = ability["ticks"]
		"heal":
			for other in _heroes:
				if not other["dead"]:
					var amount := roundi(other["max_health"] * ability["value"] * stat(&"healing"))
					other["health"] = mini(other["health"] + amount, other["max_health"])
		"interrupt":
			var target := focus()
			if target == NONE or _enemies[target]["casting"] <= 0:
				return Outcome.failure(&"nothing_to_interrupt", "The target is not casting.")
			var cast: Dictionary = _definitions.enemy(_enemies[target]["kind"])["cast"]
			if not cast["interruptible"]:
				return Outcome.failure(&"cannot_interrupt", "That cast cannot be stopped.")
			_enemies[target]["casting"] = 0
			_enemies[target]["cast_in"] = cast["every"]
			var stopper: String = described["name"]
			var said := "%s stops %s." % [stopper, cast["name"]]
			_report(&"interrupt", said, hero_index, target, stopper, cast["name"])
	source["cooldown"] = maxi(roundi(ability["cooldown"] * stat(&"cooldown")), 1)
	return Outcome.success()


## Walks to the next section, which takes travel_ticks of the clock.
func advance() -> Outcome:
	if _phase != Phase.PLAYING:
		return Outcome.failure(&"over", "The run is over.")
	if in_combat():
		return Outcome.failure(&"in_combat", "Finish the fight first.")
	if _section >= section_count() - 1:
		return Outcome.failure(&"no_further", "This is the last part of the dungeon.")
	var ahead := 0
	for source in _packs:
		if source["section"] == _section and source["boss"] and not _cleared(source):
			return Outcome.failure(&"boss_alive", "The boss here bars the way.")
		if source["section"] > _section:
			ahead += _worth(source)
	if _forces + ahead < required_forces:
		return Outcome.failure(
			&"forces_needed",
			"Too few enemies are left ahead to finish the run.",
			{"short": required_forces - _forces - ahead}
		)
	_section += 1
	for walked in _definitions.travel_ticks:
		_tick = mini(_tick + 1, DungeonDefinitions.MAX_TICKS)
		_rest()
		_pass_time()
	var reached := section_name(_section)
	_report(&"advance", "The party reaches %s." % reached, NONE, NONE, reached)
	return Outcome.success(_section)


## Ends the run without finishing it.
func give_up() -> Outcome:
	if _phase != Phase.PLAYING:
		return Outcome.failure(&"over", "The run is over.")
	_phase = Phase.ABANDONED
	_stand_down()
	_report(&"abandoned", "The party leaves the dungeon.", NONE, NONE)
	return Outcome.success()


## Moves the run on by one tick.
func step() -> void:
	if _phase != Phase.PLAYING:
		return
	_tick = mini(_tick + 1, DungeonDefinitions.MAX_TICKS)
	if _engaged.is_empty():
		_rest()
	else:
		_heroes_act()
		_bury()
		_enemies_act()
		_count_the_fallen()
		if _engaged.is_empty():
			_stand_up()
	_pass_time()
	_check_done()


## The run as JSON values, for saving.
func to_dictionary() -> Dictionary:
	var saved_heroes := []
	for source in _heroes:
		(
			saved_heroes
			. append(
				{
					"health": source["health"],
					"dead": source["dead"],
					"cooldown": source["cooldown"],
					"shield": source["shield"],
					"burst": source["burst"],
				}
			)
		)
	var saved_enemies := []
	for source in _enemies:
		(
			saved_enemies
			. append(
				{
					"health": source["health"],
					"cast_in": source["cast_in"],
					"casting": source["casting"],
					"bolster": source["bolster"],
				}
			)
		)
	return {
		"seed": str(_run_seed),
		"rng": _rng.snapshot(),
		"dungeon": String(_dungeon_id),
		"level": _level,
		"party": _party.map(func(id: StringName) -> String: return String(id)),
		"upgrades": _upgrades.map(func(id: StringName) -> String: return String(id)),
		"phase": _phase,
		"tick": _tick,
		"penalty": _penalty,
		"section": _section,
		"forces": _forces,
		"deaths": _deaths,
		"heroes": saved_heroes,
		"enemies": saved_enemies,
		"engaged": _engaged.duplicate(),
		"focus": _focus,
	}


## Rebuilds a run from [method to_dictionary] output. Anything that does not
## fit the given content is refused with [code]save_incompatible[/code] and
## every problem listed; nothing is repaired or guessed.
static func restore(content: DungeonDefinitions, data: Dictionary) -> Outcome:
	var reader := DefinitionReader.new()
	var run := DungeonRun.new()
	run._read_save(content, data, reader)
	if reader.has_problems():
		return Outcome.failure(
			&"save_incompatible",
			"The saved run cannot be continued.",
			{"problems": Array(reader.problems())}
		)
	return Outcome.success(run)


## Builds the party and the dungeon's enemies, fresh. The champions follow
## from the seed alone, so a saved run finds the same ones. Returns the
## refusal, or null when all is well.
func _set_up(
	content: DungeonDefinitions,
	dungeon: StringName,
	key_level: int,
	party_ids: Array,
	upgrades: Array
) -> Outcome:
	_definitions = content
	if not content.dungeons.has(dungeon):
		return Outcome.failure(&"unknown_dungeon", "There is no such dungeon.")
	if key_level < 1 or key_level > content.max_level:
		return Outcome.failure(&"bad_level", "The key level is out of range.")
	if not content.party_is_valid(party_ids):
		return Outcome.failure(&"bad_party", "That party cannot set out.")
	_dungeon = content.dungeon(dungeon)
	_dungeon_id = dungeon
	_level = key_level
	for name: StringName in STAT_RANGES:
		var limits: Vector2 = STAT_RANGES[name]
		_modifiers.set_limit(name, limits.x, limits.y)
	for given: Variant in upgrades:
		var id := StringName(str(given))
		if not content.upgrades.has(id) or _upgrades.has(id):
			return Outcome.failure(&"unknown_upgrade", "Unknown or repeated upgrade '%s'." % id)
		_upgrades.append(id)
		_modifiers.add_all(StringName("upgrade:%s" % id), content.upgrade(id)["modifiers"])
	_affixes = content.affixes_at(key_level)
	for id in _affixes:
		_modifiers.add_all(StringName("affix:%s" % id), content.affix(id)["modifiers"])

	for given: Variant in party_ids:
		var id := StringName(str(given))
		var full := maxi(roundi(content.hero(id)["health"] * stat(&"hero_health")), 1)
		_party.append(id)
		(
			_heroes
			. append(
				{
					"id": id,
					"max_health": full,
					"health": full,
					"dead": false,
					"cooldown": 0,
					"shield": 0,
					"burst": 0,
				}
			)
		)

	var tougher := pow(1.0 + content.level_health_step, key_level - 1)
	var chooser := SeededRng.new(_run_seed, _CHAMPION_STREAM)
	var sections: Array = _dungeon["sections"]
	for section_index in sections.size():
		for described: Dictionary in sections[section_index]["packs"]:
			var members: Array[int] = []
			var boss: bool = described["boss"]
			for kind: StringName in described["enemies"]:
				var base: Dictionary = content.enemy(kind)
				var share := stat(&"boss_health" if boss else &"enemy_health")
				var champion := not boss and chooser.chance(content.champion_chance)
				var worth: int = base["count"] * (content.champion_forces if champion else 1)
				if champion:
					share *= content.champion_health
				var full := maxi(roundi(base["health"] * tougher * share), 1)
				var cast: Dictionary = base["cast"]
				members.append(_enemies.size())
				(
					_enemies
					. append(
						{
							"kind": kind,
							"pack": _packs.size(),
							"boss": boss,
							"champion": champion,
							"count": worth,
							"max_health": full,
							"health": full,
							"engaged": false,
							"cast_in": cast.get("every", 0),
							"casting": 0,
							"bolster": 0,
						}
					)
				)
			(
				_packs
				. append(
					{
						"name": described["name"],
						"section": section_index,
						"boss": boss,
						"enemies": members,
					}
				)
			)
	return null


func _cleared(source: Dictionary) -> bool:
	for id: int in source["enemies"]:
		if _enemies[id]["health"] > 0:
			return false
	return true


## The forces a pack's living enemies are worth.
func _worth(source: Dictionary) -> int:
	var total := 0
	for id: int in source["enemies"]:
		if _enemies[id]["health"] > 0:
			total += _enemies[id]["count"]
	return total


## Cooldowns and lasting abilities run down at the end of every tick, in a
## fight or out of one, so each lasts exactly the ticks it says.
func _pass_time() -> void:
	for source in _heroes:
		source["cooldown"] = maxi(source["cooldown"] - 1, 0)
		source["shield"] = maxi(source["shield"] - 1, 0)
		source["burst"] = maxi(source["burst"] - 1, 0)


## Out of combat, the living recover.
func _rest() -> void:
	var share := _definitions.regen * stat(&"regen")
	for source in _heroes:
		if not source["dead"] and source["health"] < source["max_health"]:
			var gained := maxi(roundi(source["max_health"] * share), 1)
			source["health"] = mini(source["health"] + gained, source["max_health"])


## Every living hero hits the focus, with a share of the blow to every other
## enemy in the fight; then every healer mends whoever is most hurt.
func _heroes_act() -> void:
	var target := focus()
	for source in _heroes:
		if source["dead"]:
			continue
		var described := _definitions.hero(source["id"])
		var blow: float = described["damage"] * stat(&"hero_damage")
		if source["burst"] > 0:
			blow *= described["ability"]["value"]
		var dealt := roundi(blow)
		if dealt > 0 and target != NONE:
			var splash := roundi(blow * described["cleave"])
			for id in _engaged:
				var taken := dealt if id == target else splash
				_enemies[id]["health"] = maxi(_enemies[id]["health"] - taken, 0)
		var mended := roundi(described["healing"] * stat(&"healing"))
		if mended > 0:
			var patient := _most_hurt()
			if patient != NONE:
				var hurt := _heroes[patient]
				hurt["health"] = mini(hurt["health"] + mended, hurt["max_health"])


## The living hero missing the largest share of health, or NONE when nobody
## is hurt. Earlier in the party wins a tie.
func _most_hurt() -> int:
	var chosen := NONE
	var lowest := 1.0
	for index in _heroes.size():
		var source := _heroes[index]
		if source["dead"]:
			continue
		var share: float = float(source["health"]) / source["max_health"]
		if share < lowest:
			lowest = share
			chosen = index
	return chosen


## Takes the dead out of the fight, counts their forces and applies what
## the affixes do when an enemy dies.
func _bury() -> void:
	var fallen: Array[int] = []
	for id in _engaged:
		if _enemies[id]["health"] <= 0:
			fallen.append(id)
	for id in fallen:
		var source := _enemies[id]
		source["engaged"] = false
		source["casting"] = 0
		_engaged.erase(id)
		_forces = mini(_forces + source["count"], DungeonDefinitions.MAX_FORCES)
		if _cleared(_packs[source["pack"]]):
			var kind := &"boss_down" if source["boss"] else &"pack_down"
			var beaten: String = _packs[source["pack"]]["name"]
			_report(kind, "%s is defeated." % beaten, NONE, id, beaten)
		if source["boss"]:
			continue
		for affix_id in _affixes:
			var affix := _definitions.affix(affix_id)
			match affix["kind"]:
				"bursting":
					for hero_data in _heroes:
						_hurt(hero_data, hero_data["max_health"] * affix["value"], 1.0)
				"bolster":
					for other in _engaged:
						if not _enemies[other]["boss"]:
							_enemies[other]["bolster"] += 1
	if _focus != NONE and not _enemies[_focus]["engaged"]:
		_focus = NONE


## Every enemy in the fight hits whoever holds its attention and gets on
## with its cast.
func _enemies_act() -> void:
	for id in _engaged:
		var source := _enemies[id]
		var described := _definitions.enemy(source["kind"])
		var victim := _front()
		if victim == NONE:
			return
		var armor: float = _definitions.hero(_heroes[victim]["id"])["armor"]
		_hurt(_heroes[victim], _enemy_hit(source, described["damage"]), armor)

		var cast: Dictionary = described["cast"]
		if cast.is_empty():
			continue
		if source["casting"] > 0:
			source["casting"] -= 1
			if source["casting"] == 0:
				_land(source, cast, id)
				source["cast_in"] = cast["every"]
		else:
			source["cast_in"] -= 1
			if source["cast_in"] <= 0:
				source["casting"] = cast["ticks"]
				var caster: String = described["name"]
				_report(
					&"cast",
					"%s begins %s." % [caster, cast["name"]],
					NONE,
					id,
					caster,
					cast["name"]
				)


## A finished cast strikes the whole party, one hero at random or the hero
## in front. Only the hero in front has armor against it.
func _land(source: Dictionary, cast: Dictionary, id: int) -> void:
	var amount := _enemy_hit(source, cast["damage"])
	var name: String = _definitions.enemy(source["kind"])["name"]
	_report(&"cast_lands", "%s lands %s." % [name, cast["name"]], NONE, id, name, cast["name"])
	match cast["target"]:
		"party":
			for hero_data in _heroes:
				_hurt(hero_data, amount, 1.0)
		"random":
			var living: Array[int] = []
			for index in _heroes.size():
				if not _heroes[index]["dead"] and _heroes[index]["health"] > 0:
					living.append(index)
			if not living.is_empty():
				var chosen: int = _rng.pick(living)
				_hurt(_heroes[chosen], amount, 1.0)
		_:
			var victim := _front()
			if victim != NONE:
				var armor: float = _definitions.hero(_heroes[victim]["id"])["armor"]
				_hurt(_heroes[victim], amount, armor)


## What a blow of an enemy's is worth at this key level, with the run's
## affixes and however often the enemy has been bolstered.
func _enemy_hit(source: Dictionary, base: int) -> int:
	var harder := pow(1.0 + _definitions.level_damage_step, _level - 1)
	harder *= stat(&"boss_damage" if source["boss"] else &"enemy_damage")
	if source["champion"]:
		harder *= _definitions.champion_damage
	for affix_id in _affixes:
		var affix := _definitions.affix(affix_id)
		if affix["kind"] == "bolster":
			harder *= 1.0 + affix["value"] * source["bolster"]
	return roundi(base * harder)


## The hero the enemies attack: the first tank still standing, or failing
## that the first hero still standing.
func _front() -> int:
	var fallback := NONE
	for index in _heroes.size():
		var source := _heroes[index]
		if source["dead"] or source["health"] <= 0:
			continue
		if _definitions.hero(source["id"])["role"] == "tank":
			return index
		if fallback == NONE:
			fallback = index
	return fallback


## Takes health from a hero: the amount, less what armor and a shield turn
## aside. A hero at zero falls when the tick's blows have all landed.
func _hurt(hero_data: Dictionary, amount: float, armor: float) -> void:
	if hero_data["dead"] or hero_data["health"] <= 0:
		return
	var taken := amount * armor * stat(&"damage_taken")
	if hero_data["shield"] > 0:
		taken *= _definitions.hero(hero_data["id"])["ability"]["value"]
	hero_data["health"] = maxi(hero_data["health"] - roundi(taken), 0)


## Heroes at zero health fall, each costing time. When nobody is left the
## fight is lost.
func _count_the_fallen() -> void:
	var standing := 0
	for index in _heroes.size():
		var source := _heroes[index]
		if source["dead"]:
			continue
		if source["health"] > 0:
			standing += 1
			continue
		source["dead"] = true
		source["shield"] = 0
		source["burst"] = 0
		_deaths += 1
		_penalty = mini(_penalty + _definitions.death_penalty, DungeonDefinitions.MAX_TICKS)
		var name: String = _definitions.hero(source["id"])["name"]
		_report(&"death", "%s falls." % name, index, NONE, name)
	if standing == 0:
		_penalty = mini(_penalty + _definitions.wipe_penalty, DungeonDefinitions.MAX_TICKS)
		_stand_down()
		for source in _heroes:
			source["dead"] = false
			source["health"] = source["max_health"]
		_report(&"wipe", "The party is beaten and starts the fight again.", NONE, NONE)


## Ends the fight without a winner: the enemies still alive recover and go
## back to waiting.
func _stand_down() -> void:
	for id in _engaged:
		var source := _enemies[id]
		source["engaged"] = false
		source["health"] = source["max_health"]
		source["casting"] = 0
		source["cast_in"] = _definitions.enemy(source["kind"])["cast"].get("every", 0)
		source["bolster"] = 0
	_engaged.clear()
	_focus = NONE


## A fight is won: the fallen get up with part of their health.
func _stand_up() -> void:
	for source in _heroes:
		if source["dead"]:
			source["dead"] = false
			source["health"] = maxi(roundi(source["max_health"] * _definitions.revive_health), 1)


func _check_done() -> void:
	if _forces < required_forces or bosses_left() > 0:
		return
	_phase = Phase.DONE
	_stand_down()
	_report(&"done", "The dungeon is cleared.", NONE, NONE)


## [param subject] and [param detail] are the names the sentence is about,
## so a scene can word it again in another language.
func _report(
	kind: StringName, text: String, hero_index: int, enemy_id: int, subject := "", detail := ""
) -> void:
	_feed.add(
		{
			"kind": kind,
			"text": text,
			"hero": hero_index,
			"enemy": enemy_id,
			"tick": _tick,
			"subject": subject,
			"detail": detail
		}
	)


func _read_save(content: DungeonDefinitions, data: Dictionary, reader: DefinitionReader) -> void:
	var where := "save"
	var seed_text := reader.text(data, "seed", where)
	if seed_text.is_valid_int() and seed_text.length() <= 18:
		_run_seed = seed_text.to_int()
	else:
		reader.problem(where, "seed must be a whole number")
	_rng = SeededRng.new()
	if not _rng.restore(reader.object(data, "rng", where)):
		reader.problem(where, "rng cannot be used")
	var refused := _set_up(
		content,
		StringName(reader.text(data, "dungeon", where)),
		reader.whole(data, "level", where, 1, DungeonDefinitions.MAX_LEVEL, 1),
		reader.list(data, "party", where),
		reader.list(data, "upgrades", where, true, true)
	)
	if refused != null:
		reader.problem(where, refused.message())
		return

	var most := DungeonDefinitions.MAX_TICKS
	_phase = reader.whole(data, "phase", where, 0, Phase.size() - 1, 0) as Phase
	_tick = reader.whole(data, "tick", where, 0, most, 0)
	_penalty = reader.whole(data, "penalty", where, 0, most, 0)
	_section = reader.whole(data, "section", where, 0, section_count() - 1, 0)
	_deaths = reader.whole(data, "deaths", where, 0, most, 0)
	_forces = reader.whole(data, "forces", where, 0, DungeonDefinitions.MAX_FORCES, 0)

	var saved_heroes := reader.list(data, "heroes", where)
	var saved_enemies := reader.list(data, "enemies", where)
	if saved_heroes.size() != _heroes.size() or saved_enemies.size() != _enemies.size():
		reader.problem(where, "does not hold this party and this dungeon's enemies")
		return
	for index in _heroes.size():
		var at := "%s.heroes[%d]" % [where, index]
		var saved := reader.entry(saved_heroes[index], at)
		var source := _heroes[index]
		source["health"] = reader.whole(saved, "health", at, 0, source["max_health"], 0)
		source["dead"] = reader.flag(saved, "dead", at, false, true)
		source["cooldown"] = reader.whole(saved, "cooldown", at, 0, most, 0)
		source["shield"] = reader.whole(saved, "shield", at, 0, most, 0)
		source["burst"] = reader.whole(saved, "burst", at, 0, most, 0)
		if source["dead"] != (source["health"] == 0):
			reader.problem(at, "is dead with health, or alive without")
	var slain := 0
	for id in _enemies.size():
		var at := "%s.enemies[%d]" % [where, id]
		var saved := reader.entry(saved_enemies[id], at)
		var source := _enemies[id]
		source["health"] = reader.whole(saved, "health", at, 0, source["max_health"], 0)
		source["cast_in"] = reader.whole(saved, "cast_in", at, 0, most, 0)
		source["casting"] = reader.whole(saved, "casting", at, 0, most, 0)
		source["bolster"] = reader.whole(saved, "bolster", at, 0, _enemies.size(), 0)
		if source["health"] == 0:
			slain += source["count"]
	if slain != _forces:
		reader.problem(where, "forces do not match the enemies killed")

	for given: Variant in reader.list(data, "engaged", where, true, true):
		var id := int(given) if given is float or given is int else NONE
		if id < 0 or id >= _enemies.size() or _engaged.has(id) or _enemies[id]["health"] == 0:
			reader.problem(where, "engaged names an enemy that cannot be fighting")
			continue
		if _packs[_enemies[id]["pack"]]["section"] != _section:
			reader.problem(where, "engaged names an enemy in another section")
			continue
		_enemies[id]["engaged"] = true
		_engaged.append(id)
	_focus = reader.whole(data, "focus", where, NONE, _enemies.size() - 1, NONE)
	if _focus != NONE and not _enemies[_focus]["engaged"]:
		reader.problem(where, "focus is not in the fight")
	if _phase != Phase.PLAYING and not _engaged.is_empty():
		reader.problem(where, "a finished run has a fight in it")
