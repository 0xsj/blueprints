class_name MergeGame
extends RefCounted
## One game: the board and what lies on it, the energy, the coins, the
## player's level and the orders open. It has no clock of its own: it is
## told how much time has gone by. Its chances come from its seed, so the
## same seed played the same way goes the same way. The contract is
## contracts/behavior/merge-board.md.

## The longest time away that is made up for in one go, in seconds.
const MOST_AWAY := 7.0 * 24.0 * 3600.0
const MAX_COINS := 999999999

var content: MergeDefinitions
var game_seed := 0
## What lies on each square, row by row from the top left: an empty
## dictionary for nothing, or chain (StringName) and tier (int).
var cells: Array[Dictionary] = []
var energy := 0
var coins := 0
var level := 1
var xp := 0
var delivered := 0
## The highest tier ever made, of any chain.
var best_tier := 1
## Each open order: id (int, its own number), wants (an Array of
## dictionaries with chain and tier), coins and xp (int).
var orders: Array[Dictionary] = []
var events := EventLog.new()

var _rng: SeededRng
## Seconds gone towards the next point of energy.
var _towards_energy := 0.0
var _next_order := 1


## A new game from this seed: an empty board, full energy and orders to
## fill.
static func create(definitions: MergeDefinitions, seed_value: int) -> MergeGame:
	var game := MergeGame.new()
	game.content = definitions
	game.game_seed = seed_value
	game._rng = SeededRng.new(seed_value)
	game.energy = definitions.energy_most
	for index in definitions.cell_count():
		game.cells.append({})
	game._fill_orders()
	return game


## What lies on the square at this column and row, or an empty dictionary
## for nothing or for a place off the board.
func item_at(at: Vector2i) -> Dictionary:
	return cells[_index(at)] if _on_board(at) else {}


func free_cells() -> int:
	var free := 0
	for cell in cells:
		free += 1 if cell.is_empty() else 0
	return free


## Whether a chain's crate can be used yet.
func is_open(chain_id: StringName) -> bool:
	var described := content.chain(chain_id)
	return not described.is_empty() and level >= int(described["level"])


## Experience the next level takes, 0 at the last level.
func xp_needed() -> int:
	return content.xp_for(level) if level < content.most_level else 0


## Seconds until the next point of energy, 0 when it is full.
func energy_wait() -> float:
	if energy >= content.energy_most:
		return 0.0
	return maxf(content.energy_seconds - _towards_energy, 0.0)


## Lets time go by: energy comes back, a point every so many seconds, up
## to the most. Time that is not a number, or is less than none, is none;
## more than a week is a week.
func pass_time(seconds: float) -> void:
	if not is_finite(seconds) or seconds <= 0.0:
		return
	if energy >= content.energy_most:
		_towards_energy = 0.0
		return
	_towards_energy += minf(seconds, MOST_AWAY)
	var gained := int(floor(_towards_energy / content.energy_seconds))
	if gained <= 0:
		return
	_towards_energy -= gained * content.energy_seconds
	energy = mini(energy + gained, content.energy_most)
	if energy >= content.energy_most:
		_towards_energy = 0.0


## Takes a new item from a chain's crate and puts it on the free square
## nearest the middle of the board. Mostly it is the first of its chain;
## now and then one or two tiers up. Fails with [code]unknown_chain[/code],
## [code]locked[/code] before the chain's level, [code]no_energy[/code] or
## [code]board_full[/code]. On success the value is the square it went to.
func spawn(chain_id: StringName) -> Outcome:
	if content.chain(chain_id).is_empty():
		return Outcome.failure(&"unknown_chain", "There is no such crate.")
	if not is_open(chain_id):
		return Outcome.failure(&"locked", "That crate is not open yet.")
	if energy < content.spawn_cost:
		return Outcome.failure(&"no_energy", "Not enough energy.")
	var at := _free_square()
	if at.x < 0:
		return Outcome.failure(&"board_full", "There is no room on the board.")
	energy -= content.spawn_cost
	var drawn := _rng.next_float()
	var tier := 1
	if drawn < content.third_tier_chance:
		tier = 3
	elif drawn < content.third_tier_chance + content.second_tier_chance:
		tier = 2
	tier = mini(tier, content.tiers(chain_id))
	cells[_index(at)] = {"chain": chain_id, "tier": tier}
	best_tier = maxi(best_tier, tier)
	events.add({"kind": &"spawned", "at": at, "chain": chain_id, "tier": tier})
	return Outcome.success(at)


## Whether the things on two squares would merge: two of the same chain
## and tier, not yet the last of their chain.
func can_merge(from: Vector2i, to: Vector2i) -> bool:
	var moved := item_at(from)
	var onto := item_at(to)
	if from == to or moved.is_empty() or onto.is_empty():
		return false
	if moved["chain"] != onto["chain"] or moved["tier"] != onto["tier"]:
		return false
	return int(moved["tier"]) < content.tiers(moved["chain"])


## Moves the thing on one square to another. Onto an empty square it just
## moves; onto its like the two merge into the next of their chain, there;
## onto anything else the two change places. Fails with
## [code]off_board[/code], [code]nothing_there[/code] or
## [code]same_square[/code]. On success the value is &"moved", &"merged"
## or &"swapped".
func move(from: Vector2i, to: Vector2i) -> Outcome:
	if not _on_board(from) or not _on_board(to):
		return Outcome.failure(&"off_board", "That is not on the board.")
	if from == to:
		return Outcome.failure(&"same_square", "It is there already.")
	var moved := item_at(from)
	if moved.is_empty():
		return Outcome.failure(&"nothing_there", "There is nothing there to move.")
	var onto := item_at(to)
	if can_merge(from, to):
		var tier: int = int(moved["tier"]) + 1
		cells[_index(from)] = {}
		cells[_index(to)] = {"chain": moved["chain"], "tier": tier}
		best_tier = maxi(best_tier, tier)
		events.add(
			{"kind": &"merged", "at": to, "from": from, "chain": moved["chain"], "tier": tier}
		)
		return Outcome.success(&"merged")
	cells[_index(to)] = moved
	cells[_index(from)] = onto
	events.add({"kind": &"moved", "from": from, "to": to})
	return Outcome.success(&"moved" if onto.is_empty() else &"swapped")


## What selling the thing on a square would pay: half its worth, at
## least 1; 0 for an empty square.
func sell_value(at: Vector2i) -> int:
	var item := item_at(at)
	return 0 if item.is_empty() else maxi(MergeDefinitions.worth(item["tier"]) / 2, 1)


## Sells the thing on a square for coins, to make room. Fails with
## [code]nothing_there[/code].
func sell(at: Vector2i) -> Outcome:
	if item_at(at).is_empty():
		return Outcome.failure(&"nothing_there", "There is nothing there to sell.")
	var paid := sell_value(at)
	cells[_index(at)] = {}
	coins = mini(coins + paid, MAX_COINS)
	events.add({"kind": &"sold", "at": at, "coins": paid})
	return Outcome.success(paid)


## Whether everything an order wants is on the board.
func can_deliver(order_index: int) -> bool:
	return not _squares_for(order_index).is_empty()


## Hands over what an order wants, from the board, for its coins and
## experience, and opens a new order in its place. Fails with
## [code]no_order[/code] or [code]not_ready[/code].
func deliver(order_index: int) -> Outcome:
	if order_index < 0 or order_index >= orders.size():
		return Outcome.failure(&"no_order", "There is no such order.")
	var squares := _squares_for(order_index)
	if squares.is_empty():
		return Outcome.failure(&"not_ready", "The board does not have what it asks for.")
	var order := orders[order_index]
	for at in squares:
		cells[at] = {}
	coins = mini(coins + int(order["coins"]), MAX_COINS)
	delivered += 1
	events.add(
		{"kind": &"delivered", "order": order["id"], "coins": order["coins"], "xp": order["xp"]}
	)
	orders[order_index] = _new_order()
	_gain(order["xp"])
	return Outcome.success(order["coins"])


## Buys energy with coins. Fails with [code]cannot_afford[/code], or
## [code]full[/code] when there is no room for any.
func buy_energy() -> Outcome:
	if energy >= content.energy_most:
		return Outcome.failure(&"full", "The energy is full.")
	if coins < content.refill_cost:
		return Outcome.failure(&"cannot_afford", "Not enough coins.")
	coins -= content.refill_cost
	energy = mini(energy + content.refill_energy, content.energy_most)
	events.add({"kind": &"energy_bought"})
	return Outcome.success(energy)


## The game as JSON values, for saving.
func to_dictionary() -> Dictionary:
	var board: Array = []
	for cell in cells:
		board.append([] if cell.is_empty() else [String(cell["chain"]), cell["tier"]])
	var open: Array = []
	for order in orders:
		var wants: Array = []
		for wanted: Dictionary in order["wants"]:
			wants.append([String(wanted["chain"]), wanted["tier"]])
		open.append({"wants": wants, "coins": order["coins"], "xp": order["xp"]})
	return {
		"seed": game_seed,
		"cells": board,
		"orders": open,
		"energy": energy,
		"towards_energy": _towards_energy,
		"coins": coins,
		"level": level,
		"xp": xp,
		"delivered": delivered,
		"best_tier": best_tier,
		"rng": _rng.snapshot(),
	}


## Rebuilds a game from [method to_dictionary] output. Anything that does
## not fit the given content is refused with [code]save_incompatible[/code]
## and every problem listed; nothing is repaired or guessed.
static func restore(definitions: MergeDefinitions, data: Dictionary) -> Outcome:
	var reader := DefinitionReader.new()
	var game := MergeGame.new()
	game.content = definitions
	game.game_seed = reader.whole(data, "seed", "save", -2147483648, 2147483647, 0)
	game.energy = reader.whole(data, "energy", "save", 0, definitions.energy_most, 0)
	game._towards_energy = reader.number(
		data, "towards_energy", "save", 0.0, definitions.energy_seconds, 0.0
	)
	game.coins = reader.whole(data, "coins", "save", 0, MAX_COINS, 0)
	game.level = reader.whole(data, "level", "save", 1, definitions.most_level, 1)
	game.xp = reader.whole(data, "xp", "save", 0, 100000000, 0)
	game.delivered = reader.whole(data, "delivered", "save", 0, 100000000, 0)
	game.best_tier = reader.whole(data, "best_tier", "save", 1, MergeDefinitions.MAX_TIERS, 1)
	var board := reader.list(data, "cells", "save")
	if board.size() != definitions.cell_count():
		reader.problem("save", "cells must hold one entry for each square of the board")
		board = []
	for index in board.size():
		game.cells.append(_read_item(board[index], true, "save.cells[%d]" % index, game, reader))
	var open := reader.list(data, "orders", "save")
	if open.size() != definitions.order_slots:
		reader.problem("save", "orders must hold %d" % definitions.order_slots)
		open = []
	for index in open.size():
		var where := "save.orders[%d]" % index
		var source := reader.entry(open[index], where)
		var wants: Array[Dictionary] = []
		for wanted: Variant in reader.list(source, "wants", where):
			wants.append(_read_item(wanted, false, where, game, reader))
		(
			game
			. orders
			. append(
				{
					"id": game._next_order,
					"wants": wants,
					"coins": reader.whole(source, "coins", where, 0, MAX_COINS, 0),
					"xp": reader.whole(source, "xp", where, 0, MAX_COINS, 0),
				}
			)
		)
		game._next_order += 1
	game._rng = SeededRng.new(game.game_seed)
	var chances := reader.object(data, "rng", "save")
	if not reader.has_problems() and not game._rng.restore(chances):
		reader.problem("save", "rng is not a state this game made")
	if reader.has_problems():
		return Outcome.failure(
			&"save_incompatible",
			"The saved game cannot be continued.",
			{"problems": Array(reader.problems())}
		)
	return Outcome.success(game)


## A thing as it is saved, a chain and a tier, read back; or nothing, for
## an empty square, where that is allowed.
static func _read_item(
	value: Variant, may_be_empty: bool, where: String, game: MergeGame, reader: DefinitionReader
) -> Dictionary:
	if value is Array and (value as Array).is_empty() and may_be_empty:
		return {}
	if not (value is Array) or (value as Array).size() != 2 or not (value[0] is String):
		reader.problem(where, "a thing is written as [chain, tier]")
		return {}
	var chain_id := StringName(value[0])
	var most := game.content.tiers(chain_id)
	if most == 0:
		reader.problem(where, "unknown chain '%s'" % chain_id)
		return {}
	var held := {"tier": value[1]}
	return {"chain": chain_id, "tier": reader.whole(held, "tier", where, 1, most, 1)}


func _on_board(at: Vector2i) -> bool:
	return at.x >= 0 and at.y >= 0 and at.x < content.columns and at.y < content.rows


func _index(at: Vector2i) -> int:
	return at.y * content.columns + at.x


## The free square nearest the middle of the board, or (-1, -1).
func _free_square() -> Vector2i:
	var middle := Vector2(content.columns - 1, content.rows - 1) / 2.0
	var best := Vector2i(-1, -1)
	var least := INF
	for row in content.rows:
		for column in content.columns:
			var at := Vector2i(column, row)
			var distance := Vector2(at).distance_squared_to(middle)
			if cells[_index(at)].is_empty() and distance < least:
				least = distance
				best = at
	return best


## The squares holding what an order wants, one for each thing wanted, or
## none at all when anything is missing.
func _squares_for(order_index: int) -> Array[int]:
	var found: Array[int] = []
	if order_index < 0 or order_index >= orders.size():
		return found
	for wanted: Dictionary in orders[order_index]["wants"]:
		var at := -1
		for index in cells.size():
			var cell := cells[index]
			var fits: bool = (
				not cell.is_empty()
				and cell["chain"] == wanted["chain"]
				and cell["tier"] == wanted["tier"]
			)
			if fits and not found.has(index):
				at = index
				break
		if at < 0:
			return [] as Array[int]
		found.append(at)
	return found


func _fill_orders() -> void:
	while orders.size() < content.order_slots:
		orders.append(_new_order())


## An order for one thing or two, from the chains open, of tiers the
## player's level allows, paying by what they are worth.
func _new_order() -> Dictionary:
	var open: Array[StringName] = []
	for id in content.chain_ids:
		if is_open(id):
			open.append(id)
	var count := 2 if _rng.chance(content.two_item_chance) else 1
	var wants: Array[Dictionary] = []
	var worth := 0
	for index in count:
		var chain_id := open[_rng.range_int(0, open.size() - 1)]
		var highest := mini(level + content.order_tiers_above_level, content.tiers(chain_id))
		highest = mini(highest, content.order_most_tier)
		var lowest := mini(content.order_least_tier, highest)
		var tier := _rng.range_int(lowest, highest)
		wants.append({"chain": chain_id, "tier": tier})
		worth += MergeDefinitions.worth(tier)
	var order := {
		"id": _next_order,
		"wants": wants,
		"coins": maxi(int(round(worth * content.order_coins)), 1),
		"xp": maxi(int(round(worth * content.order_xp)), 1),
	}
	_next_order += 1
	return order


## Adds experience, and gains every level it now reaches: each gives
## energy, and may open a chain.
func _gain(amount: int) -> void:
	xp += amount
	while level < content.most_level and xp >= content.xp_for(level):
		xp -= content.xp_for(level)
		level += 1
		energy = mini(energy + content.level_energy, content.energy_most)
		events.add({"kind": &"level_up", "level": level})
