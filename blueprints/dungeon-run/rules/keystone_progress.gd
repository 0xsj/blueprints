class_name KeystoneProgress
extends RefCounted
## What a player keeps between runs: the level of their key, the valor they
## have earned, the upgrades bought with it and their best run of each
## dungeon. The contract is contracts/behavior/dungeon-run.md.

var definitions: DungeonDefinitions:
	get:
		return _definitions

## The level the next run is played at.
var key_level: int:
	get:
		return _key_level

var valor: int:
	get:
		return _valor

var _definitions: DungeonDefinitions
var _key_level := 1
var _valor := 0
var _owned: Array[StringName] = []
var _best: Dictionary = {}


static func create(content: DungeonDefinitions) -> KeystoneProgress:
	var progress := KeystoneProgress.new()
	progress._definitions = content
	return progress


func owns(upgrade_id: StringName) -> bool:
	return _owned.has(upgrade_id)


## The upgrades owned, in the order they were bought, to start a run with.
func upgrades() -> Array[StringName]:
	return _owned.duplicate()


## The best run in time of a dungeon: level and elapsed. Empty when it has
## never been finished in time.
func best(dungeon_id: StringName) -> Dictionary:
	var found: Dictionary = _best.get(dungeon_id, {})
	return found.duplicate()


## Takes in the result of a finished run: the key moves by its key_change,
## staying between 1 and the highest level; its valor is added; and a run
## in time at a higher level than the best, or the same level faster,
## becomes the best. Returns key_level and valor as they now stand and
## whether the run was a new best. A run still being played is refused.
func record(result: Dictionary) -> Outcome:
	if result.is_empty() or not result.has("key_change"):
		return Outcome.failure(&"not_over", "The run is not over.")
	var change := int(result["key_change"])
	_key_level = clampi(_key_level + change, 1, _definitions.max_level)
	_valor = clampi(_valor + int(result.get("valor", 0)), 0, DungeonDefinitions.MAX_VALOR)
	var improved := false
	var dungeon_id := StringName(str(result.get("dungeon", "")))
	if result.get("timed", false) and _definitions.dungeons.has(dungeon_id):
		var held: Dictionary = _best.get(dungeon_id, {})
		var level := int(result["level"])
		var took := int(result["elapsed"])
		improved = (
			held.is_empty()
			or level > held["level"]
			or (level == held["level"] and took < held["elapsed"])
		)
		if improved:
			_best[dungeon_id] = {"level": level, "elapsed": took}
	return Outcome.success({"key_level": _key_level, "valor": _valor, "best": improved})


## Buys an upgrade with valor. Every later run starts with it.
func buy_upgrade(upgrade_id: StringName) -> Outcome:
	var described := _definitions.upgrade(upgrade_id)
	if described.is_empty():
		return Outcome.failure(&"unknown_upgrade", "There is no such upgrade.")
	if _owned.has(upgrade_id):
		return Outcome.failure(&"already_owned", "You already have it.")
	for needed: StringName in described["requires"]:
		if not _owned.has(needed):
			return Outcome.failure(
				&"locked", "Needs %s first." % _definitions.upgrade(needed)["name"]
			)
	if _valor < described["cost"]:
		return Outcome.failure(&"cannot_afford", "Not enough valor.", {"cost": described["cost"]})
	_valor -= described["cost"]
	_owned.append(upgrade_id)
	return Outcome.success()


## The progress as JSON values, for saving.
func to_dictionary() -> Dictionary:
	var saved_best := {}
	for id: StringName in _best:
		saved_best[String(id)] = _best[id].duplicate()
	return {
		"key_level": _key_level,
		"valor": _valor,
		"upgrades": _owned.map(func(id: StringName) -> String: return String(id)),
		"best": saved_best,
	}


## Rebuilds progress from [method to_dictionary] output. Anything that does
## not fit the given content is refused with [code]save_incompatible[/code]
## and every problem listed; nothing is repaired or guessed.
static func restore(content: DungeonDefinitions, data: Dictionary) -> Outcome:
	var reader := DefinitionReader.new()
	var progress := KeystoneProgress.create(content)
	var where := "save"
	progress._key_level = reader.whole(data, "key_level", where, 1, content.max_level, 1)
	progress._valor = reader.whole(data, "valor", where, 0, DungeonDefinitions.MAX_VALOR, 0)
	for given: Variant in reader.list(data, "upgrades", where, true, true):
		var id := StringName(str(given))
		if not content.upgrades.has(id) or progress._owned.has(id):
			reader.problem(where, "unknown or repeated upgrade '%s'" % id)
		else:
			progress._owned.append(id)
	var saved_best := reader.object(data, "best", where)
	for key: Variant in saved_best:
		var id := StringName(str(key))
		var at := "%s.best.%s" % [where, id]
		if not content.dungeons.has(id):
			reader.problem(at, "unknown dungeon")
			continue
		var entry := reader.entry(saved_best[key], at)
		progress._best[id] = {
			"level": reader.whole(entry, "level", at, 1, content.max_level, 1),
			"elapsed": reader.whole(entry, "elapsed", at, 0, DungeonDefinitions.MAX_TICKS, 0),
		}
	if reader.has_problems():
		return Outcome.failure(
			&"save_incompatible",
			"The saved progress cannot be continued.",
			{"problems": Array(reader.problems())}
		)
	return Outcome.success(progress)
