class_name RunnerProgress
extends RefCounted
## What a player keeps between runs: the coins they have banked and the
## level of each upgrade bought with them. The contract is
## contracts/behavior/lane-runner.md.

const MAX_BANK := 1000000000

var definitions: RunnerDefinitions:
	get:
		return _definitions

## Coins to spend.
var bank: int:
	get:
		return _bank

var _definitions: RunnerDefinitions
var _bank := 0
var _levels: Dictionary = {}


static func create(content: RunnerDefinitions) -> RunnerProgress:
	var progress := RunnerProgress.new()
	progress._definitions = content
	return progress


## Adds the coins of a run to the bank. Returns what was added: nothing for
## a number below one.
func deposit(coins: int) -> int:
	var added := clampi(coins, 0, MAX_BANK - _bank)
	_bank += added
	return added


## How many levels of an upgrade are owned; none of one that is unknown.
func level(upgrade_id: StringName) -> int:
	return _levels.get(upgrade_id, 0)


## How many levels an upgrade has; none for one that is unknown.
func most(upgrade_id: StringName) -> int:
	var described := _definitions.upgrade(upgrade_id)
	return 0 if described.is_empty() else (described["costs"] as Array).size()


## What the next level of an upgrade costs, or -1 when there is none.
func next_cost(upgrade_id: StringName) -> int:
	var owned := level(upgrade_id)
	if owned >= most(upgrade_id):
		return -1
	return _definitions.upgrade(upgrade_id)["costs"][owned]


## Buys the next level of an upgrade with coins from the bank. Every later
## run has it.
func buy(upgrade_id: StringName) -> Outcome:
	if _definitions.upgrade(upgrade_id).is_empty():
		return Outcome.failure(&"unknown_upgrade", "There is no such upgrade.")
	var cost := next_cost(upgrade_id)
	if cost < 0:
		return Outcome.failure(&"full", "There is no more of it to buy.")
	if _bank < cost:
		return Outcome.failure(&"cannot_afford", "Not enough coins.", {"cost": cost})
	_bank -= cost
	_levels[upgrade_id] = level(upgrade_id) + 1
	return Outcome.success(_levels[upgrade_id])


## What the upgrades owned add to a run, for RunnerRun.create: each effect
## that has anything, to the sum of its upgrades' amounts by their levels.
func boosts() -> Dictionary:
	var total := {}
	for id in _definitions.upgrade_ids:
		var owned := level(id)
		if owned > 0:
			var described := _definitions.upgrade(id)
			var effect := String(described["effect"])
			total[effect] = total.get(effect, 0.0) + described["amount"] * owned
	return total


## The progress as JSON values, for saving.
func to_dictionary() -> Dictionary:
	var saved := {}
	for id: StringName in _levels:
		saved[String(id)] = _levels[id]
	return {"bank": _bank, "levels": saved}


## Rebuilds progress from [method to_dictionary] output. Anything that does
## not fit the given content is refused with [code]save_incompatible[/code]
## and every problem listed; nothing is repaired or guessed.
static func restore(content: RunnerDefinitions, data: Dictionary) -> Outcome:
	var reader := DefinitionReader.new()
	var progress := RunnerProgress.create(content)
	progress._bank = reader.whole(data, "bank", "save", 0, MAX_BANK, 0)
	var saved := reader.object(data, "levels", "save")
	for key: Variant in saved:
		var id := StringName(str(key))
		var highest := progress.most(id)
		if highest == 0:
			reader.problem("save.levels", "unknown upgrade '%s'" % id)
			continue
		progress._levels[id] = reader.whole(saved, str(key), "save.levels", 1, highest, 1)
	if reader.has_problems():
		return Outcome.failure(
			&"save_incompatible",
			"The saved progress cannot be continued.",
			{"problems": Array(reader.problems())}
		)
	return Outcome.success(progress)
