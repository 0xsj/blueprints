class_name MergeDefinitions
extends RefCounted
## The game's content: the board, the chains of things that merge, the
## energy that making them costs, and what orders ask and pay, checked on
## the way in. The contract is contracts/behavior/merge-board.md.

const MAX_CHAINS := 8
const MAX_TIERS := 12
const MAX_CELLS := 80

var columns: int = 7
var rows: int = 5
## The most energy held, the seconds one more takes to come back, and
## what a new item costs.
var energy_most: int = 40
var energy_seconds: float = 30.0
var spawn_cost: int = 1
## Coins for more energy, and how much that buys.
var refill_cost: int = 20
var refill_energy: int = 10
## Energy given for gaining a level.
var level_energy: int = 15
## How often a new item comes a tier up from the first, and two up, from
## 0 to 1.
var second_tier_chance: float = 0.18
var third_tier_chance: float = 0.02
## How many orders are open at once, and how often one asks for two
## things and not one, from 0 to 1.
var order_slots: int = 3
var two_item_chance: float = 0.35
## An order asks for nothing below this tier, and nothing above this many
## tiers more than the player's level.
var order_least_tier: int = 2
var order_tiers_above_level: int = 2
## An order never asks for anything above this tier, whatever the level.
var order_most_tier: int = 6
## Coins and experience an order pays for each first-tier thing that went
## into what it asks for.
var order_coins: float = 1.0
var order_xp: float = 1.0
## Experience the second level takes, and how much more each one after.
var xp_first: int = 12
var xp_step: int = 10
var most_level: int = 12

## Chain ids in file order.
var chain_ids: Array[StringName] = []

var _chains: Dictionary = {}


static func load_file(path: String) -> Outcome:
	var loaded := DefinitionReader.load_json(path)
	if loaded.is_failure():
		return loaded
	return from_dictionary(loaded.value())


## Returns the definitions, or a failure whose details list every problem found.
static func from_dictionary(data: Variant) -> Outcome:
	if not (data is Dictionary):
		return Outcome.failure(DefinitionReader.INVALID, "Definitions must be an object.")
	var definitions := MergeDefinitions.new()
	var reader := DefinitionReader.new()
	definitions._read(data, reader)
	return reader.outcome(definitions)


## The chain with this id, or an empty dictionary. A chain has: id
## (StringName), name (String, what its crate is called), color (Color),
## level (int, the player's level at which it opens) and items (an
## Array[String], the name of the thing at each tier, the first tier
## first).
func chain(id: StringName) -> Dictionary:
	return _chains.get(id, {})


## How many tiers a chain has, 0 for one that does not exist.
func tiers(id: StringName) -> int:
	return (chain(id).get("items", []) as Array).size()


## What the thing at a tier of a chain is called, tiers counted from 1;
## empty for one that does not exist.
func item_name(id: StringName, tier: int) -> String:
	var items: Array = chain(id).get("items", [])
	return items[tier - 1] if tier >= 1 and tier <= items.size() else ""


## What a thing is worth: 1 at the first tier and double at each one up,
## which is how many first-tier things went into it.
static func worth(tier: int) -> int:
	return 1 << clampi(tier - 1, 0, 30)


## Experience needed to go from [param level] to the next.
func xp_for(level: int) -> int:
	return xp_first + xp_step * maxi(level - 1, 0)


func cell_count() -> int:
	return columns * rows


func _read(data: Dictionary, reader: DefinitionReader) -> void:
	var board := reader.object(data, "board", "definitions", false)
	columns = reader.whole(board, "columns", "board", 2, 12, columns, false)
	rows = reader.whole(board, "rows", "board", 2, 10, rows, false)
	if columns * rows > MAX_CELLS:
		reader.problem("board", "a board holds at most %d squares" % MAX_CELLS)
	var energy := reader.object(data, "energy", "definitions", false)
	energy_most = reader.whole(energy, "most", "energy", 1, 9999, energy_most, false)
	energy_seconds = reader.number(energy, "seconds", "energy", 1.0, 86400.0, energy_seconds, false)
	spawn_cost = reader.whole(energy, "spawn_cost", "energy", 0, 100, spawn_cost, false)
	refill_cost = reader.whole(energy, "refill_cost", "energy", 1, 100000, refill_cost, false)
	refill_energy = reader.whole(energy, "refill_energy", "energy", 1, 9999, refill_energy, false)
	level_energy = reader.whole(energy, "level_energy", "energy", 0, 9999, level_energy, false)
	var spawning := reader.object(data, "spawning", "definitions", false)
	second_tier_chance = reader.number(
		spawning, "second_tier_chance", "spawning", 0.0, 1.0, second_tier_chance, false
	)
	third_tier_chance = reader.number(
		spawning, "third_tier_chance", "spawning", 0.0, 1.0, third_tier_chance, false
	)
	if second_tier_chance + third_tier_chance > 1.0:
		reader.problem("spawning", "the two chances must not add up to more than 1")
	var orders := reader.object(data, "orders", "definitions", false)
	order_slots = reader.whole(orders, "slots", "orders", 1, 5, order_slots, false)
	two_item_chance = reader.number(
		orders, "two_item_chance", "orders", 0.0, 1.0, two_item_chance, false
	)
	order_least_tier = reader.whole(orders, "least_tier", "orders", 1, MAX_TIERS, 2, false)
	order_tiers_above_level = reader.whole(
		orders, "tiers_above_level", "orders", 0, MAX_TIERS, 2, false
	)
	order_most_tier = reader.whole(orders, "most_tier", "orders", 1, MAX_TIERS, 6, false)
	if order_most_tier < order_least_tier:
		reader.problem("orders", "most_tier must not be less than least_tier")
	order_coins = reader.number(orders, "coins", "orders", 0.0, 1000.0, order_coins, false)
	order_xp = reader.number(orders, "xp", "orders", 0.0, 1000.0, order_xp, false)
	var levels := reader.object(data, "levels", "definitions", false)
	xp_first = reader.whole(levels, "xp_first", "levels", 1, 100000, xp_first, false)
	xp_step = reader.whole(levels, "xp_step", "levels", 0, 100000, xp_step, false)
	most_level = reader.whole(levels, "most", "levels", 1, 999, most_level, false)

	var listed := reader.list(data, "chains", "definitions")
	if listed.size() > MAX_CHAINS:
		reader.problem("definitions", "chains must hold at most %d" % MAX_CHAINS)
		return
	for index in listed.size():
		var where := "chains[%d]" % index
		_read_chain(reader.entry(listed[index], where), where, reader)
	var from_the_start := false
	for id in chain_ids:
		from_the_start = from_the_start or int(_chains[id]["level"]) <= 1
	if not chain_ids.is_empty() and not from_the_start:
		reader.problem("chains", "at least one chain must be open at level 1")


func _read_chain(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if _chains.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var items: Array[String] = []
	var listed := reader.list(source, "items", where)
	if listed.size() < 2 or listed.size() > MAX_TIERS:
		reader.problem(where, "a chain has 2 to %d items" % MAX_TIERS)
		return
	for named: Variant in listed:
		if not (named is String) or (named as String).is_empty():
			reader.problem(where, "every item must be a name")
			return
		items.append(named)
	if listed.size() <= order_least_tier:
		reader.problem(where, "a chain needs more items than the least tier orders ask for")
	_chains[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"color": reader.color(source, "color", where, Color.WHITE),
		"level": reader.whole(source, "level", where, 1, 999, 1, false),
		"items": items,
	}
	chain_ids.append(id)
