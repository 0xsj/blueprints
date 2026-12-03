extends TestCase

const Small := preload("res://tests/test_merge_definitions.gd")
const DATA_PATH := "res://data/merge.json"


## The small game: a board three across and two down, five energy that
## comes back one every ten seconds, and two orders of one thing each.
func _game(seed_value: int = 4) -> MergeGame:
	return MergeGame.create(Small.content(), seed_value)


func _put(game: MergeGame, at: Vector2i, chain: StringName, tier: int) -> void:
	game.cells[at.y * game.content.columns + at.x] = {"chain": chain, "tier": tier}


func _kinds(game: MergeGame) -> Array:
	return game.events.recent().map(func(entry: Dictionary) -> StringName: return entry["kind"])


func test_a_game_begins_with_an_empty_board_full_energy_and_orders() -> void:
	var game := _game()
	check_eq(game.free_cells(), 6)
	check_eq(game.energy, 5)
	check_eq(game.coins, 0)
	check_eq(game.level, 1)
	check_eq(game.orders.size(), 2)
	for order in game.orders:
		var wants: Array = order["wants"]
		check_eq(wants.size(), 1)
		check_eq(wants[0]["chain"], &"rock", "only the chain that is open")
		check_eq(wants[0]["tier"], 2, "between the least and one above the level")
		check_eq(order["coins"], 2)
		check_eq(order["xp"], 2)
	check(game.orders[0]["id"] != game.orders[1]["id"])
	check(game.is_open(&"rock") and not game.is_open(&"wood") and not game.is_open(&"none"))
	check(game.item_at(Vector2i(9, 9)).is_empty())
	check_eq(game.xp_needed(), 2)


func test_a_crate_gives_a_new_thing_for_energy() -> void:
	var game := _game()
	var spawned := game.spawn(&"rock")
	check(spawned.is_ok())
	var at: Vector2i = spawned.value()
	check_eq(game.item_at(at), {"chain": &"rock", "tier": 1})
	check_eq(game.energy, 4)
	check_eq(game.free_cells(), 5)
	check_eq(_kinds(game), [&"spawned"])
	check_eq(game.spawn(&"wood").code(), &"locked")
	check_eq(game.spawn(&"none").code(), &"unknown_chain")
	check_eq(game.energy, 4, "a crate refused costs nothing")
	for more in 4:
		check(game.spawn(&"rock").is_ok())
	check_eq(game.spawn(&"rock").code(), &"no_energy")
	game.energy = 5
	check(game.spawn(&"rock").is_ok())
	check_eq(game.spawn(&"rock").code(), &"board_full")
	check_eq(game.energy, 4)


func test_new_things_go_to_the_free_square_nearest_the_middle() -> void:
	var game := _game()
	var first: Vector2i = game.spawn(&"rock").value()
	check_eq(first.x, 1, "the middle column of three")
	var second: Vector2i = game.spawn(&"rock").value()
	check_eq(second.x, 1)
	check(first != second)


func test_now_and_then_a_new_thing_is_a_tier_or_two_up() -> void:
	var content := Small.content()
	content.second_tier_chance = 0.5
	content.third_tier_chance = 0.25
	content.energy_most = 400
	content.columns = 12
	content.rows = 6
	var game := MergeGame.create(content, 9)
	var seen := {1: 0, 2: 0, 3: 0}
	for index in 72:
		var at: Vector2i = game.spawn(&"rock").value()
		seen[int(game.item_at(at)["tier"])] += 1
	check(seen[1] > 5 and seen[2] > 20 and seen[3] > 5, str(seen))
	check_eq(game.best_tier, 3)


func test_two_things_alike_merge_into_the_next() -> void:
	var game := _game()
	_put(game, Vector2i(0, 0), &"rock", 1)
	_put(game, Vector2i(2, 1), &"rock", 1)
	check(game.can_merge(Vector2i(0, 0), Vector2i(2, 1)))
	check_eq(game.move(Vector2i(0, 0), Vector2i(2, 1)).value(), &"merged")
	check_eq(game.item_at(Vector2i(2, 1)), {"chain": &"rock", "tier": 2}, "where it was dropped")
	check(game.item_at(Vector2i(0, 0)).is_empty())
	check_eq(game.best_tier, 2)
	var merged: Dictionary = game.events.recent().back()
	check_eq(merged["kind"], &"merged")
	check_eq(merged["tier"], 2)


func test_things_not_alike_change_places_and_the_last_of_a_chain_does_not_merge() -> void:
	var game := _game()
	_put(game, Vector2i(0, 0), &"rock", 1)
	_put(game, Vector2i(1, 0), &"rock", 2)
	_put(game, Vector2i(2, 0), &"wood", 1)
	check(not game.can_merge(Vector2i(0, 0), Vector2i(1, 0)), "different tiers")
	check(not game.can_merge(Vector2i(0, 0), Vector2i(2, 0)), "different chains")
	check_eq(game.move(Vector2i(0, 0), Vector2i(1, 0)).value(), &"swapped")
	check_eq(game.item_at(Vector2i(0, 0))["tier"], 2)
	check_eq(game.item_at(Vector2i(1, 0))["tier"], 1)
	check_eq(game.move(Vector2i(0, 0), Vector2i(0, 1)).value(), &"moved")
	check(game.item_at(Vector2i(0, 0)).is_empty())
	_put(game, Vector2i(0, 0), &"rock", 4)
	_put(game, Vector2i(1, 1), &"rock", 4)
	check(not game.can_merge(Vector2i(0, 0), Vector2i(1, 1)), "nothing comes after the last")
	check_eq(game.move(Vector2i(0, 0), Vector2i(1, 1)).value(), &"swapped")


func test_a_move_that_is_not_one_is_refused() -> void:
	var game := _game()
	_put(game, Vector2i(0, 0), &"rock", 1)
	check_eq(game.move(Vector2i(0, 0), Vector2i(0, 0)).code(), &"same_square")
	check_eq(game.move(Vector2i(1, 0), Vector2i(0, 0)).code(), &"nothing_there")
	check_eq(game.move(Vector2i(0, 0), Vector2i(3, 0)).code(), &"off_board")
	check_eq(game.move(Vector2i(-1, 0), Vector2i(0, 0)).code(), &"off_board")
	check(not game.can_merge(Vector2i(0, 0), Vector2i(0, 0)))
	check_eq(game.item_at(Vector2i(0, 0))["tier"], 1)


func test_an_order_is_filled_from_the_board_and_pays() -> void:
	var game := _game()
	check(not game.can_deliver(0))
	check_eq(game.deliver(0).code(), &"not_ready")
	check_eq(game.deliver(7).code(), &"no_order")
	_put(game, Vector2i(1, 1), &"rock", 2)
	check(game.can_deliver(0))
	var first: int = game.orders[0]["id"]
	check_eq(game.deliver(0).value(), 2)
	check(game.item_at(Vector2i(1, 1)).is_empty(), "the thing is handed over")
	check_eq(game.coins, 2)
	check_eq(game.delivered, 1)
	check(game.orders[0]["id"] != first, "a new order takes its place")
	check_eq(game.orders.size(), 2)
	check(_kinds(game).has(&"delivered"))


func test_an_order_for_two_things_needs_both() -> void:
	var game := _game()
	game.orders[0]["wants"] = [{"chain": &"rock", "tier": 2}, {"chain": &"rock", "tier": 2}]
	_put(game, Vector2i(0, 0), &"rock", 2)
	check(not game.can_deliver(0), "one thing does not count twice")
	_put(game, Vector2i(1, 0), &"rock", 2)
	check(game.can_deliver(0))
	game.deliver(0)
	check_eq(game.free_cells(), 6)


func test_experience_gains_levels_which_give_energy_and_open_chains() -> void:
	var game := _game()
	game.energy = 0
	_put(game, Vector2i(0, 0), &"rock", 2)
	game.deliver(0)
	check_eq(game.level, 2, "two experience was the whole of the first level")
	check_eq(game.xp, 0)
	check_eq(game.energy, 3)
	check(game.is_open(&"wood"), "the second chain opens at level 2")
	check(_kinds(game).has(&"level_up"))
	check_eq(game.xp_needed(), 4)
	game.level = 4
	check_eq(game.xp_needed(), 0, "nothing after the last level")
	game._gain(1000)
	check_eq(game.level, 4)


func test_energy_comes_back_with_time_up_to_the_most() -> void:
	var game := _game()
	game.pass_time(100.0)
	check_eq(game.energy, 5, "full stays full")
	check_near(game.energy_wait(), 0.0)
	game.energy = 1
	check_near(game.energy_wait(), 10.0)
	game.pass_time(4.0)
	check_eq(game.energy, 1)
	check_near(game.energy_wait(), 6.0)
	game.pass_time(6.0)
	check_eq(game.energy, 2)
	game.pass_time(25.0)
	check_eq(game.energy, 4)
	check_near(game.energy_wait(), 5.0, 0.001, "the part of a point is kept")
	game.pass_time(100000.0)
	check_eq(game.energy, 5)
	game.energy = 0
	for odd: float in [-50.0, NAN, INF, 0.0]:
		game.pass_time(odd)
	check_eq(game.energy, 0, "time that is not time changes nothing")


func test_coins_buy_energy_and_things_can_be_sold() -> void:
	var game := _game()
	_put(game, Vector2i(0, 0), &"rock", 4)
	_put(game, Vector2i(1, 0), &"rock", 1)
	check_eq(game.sell_value(Vector2i(0, 0)), 4, "half of eight")
	check_eq(game.sell_value(Vector2i(1, 0)), 1, "at least one")
	check_eq(game.sell_value(Vector2i(2, 0)), 0)
	check_eq(game.sell(Vector2i(2, 0)).code(), &"nothing_there")
	check_eq(game.sell(Vector2i(0, 0)).value(), 4)
	check_eq(game.coins, 4)
	check(game.item_at(Vector2i(0, 0)).is_empty())
	check_eq(game.buy_energy().code(), &"full")
	game.energy = 4
	check_eq(game.buy_energy().value(), 5, "no more than the most")
	check_eq(game.coins, 0)
	game.energy = 0
	check_eq(game.buy_energy().code(), &"cannot_afford")


func test_a_game_survives_saving() -> void:
	var content: MergeDefinitions = MergeDefinitions.load_file(DATA_PATH).value()
	var game := MergeGame.create(content, 31)
	MergePilot.new().play(game, 1200.0)
	game.pass_time(7.0)
	var saved: Variant = JSON.parse_string(JSON.stringify(game.to_dictionary()))
	var restored := MergeGame.restore(content, saved)
	check(restored.is_ok(), str(restored.details()))
	var again: MergeGame = restored.value()
	check_eq(again.cells, game.cells)
	check_eq(again.energy, game.energy)
	check_eq(again.coins, game.coins)
	check_eq(again.level, game.level)
	check_eq(again.xp, game.xp)
	check_eq(again.delivered, game.delivered)
	check_near(again.energy_wait(), game.energy_wait(), 0.001)
	check_eq(again.to_dictionary(), game.to_dictionary())
	MergePilot.new().play(game, 600.0)
	MergePilot.new().play(again, 600.0)
	check_eq(again.cells, game.cells, "and goes on the same way afterwards")
	check_eq(again.delivered, game.delivered)


func test_a_save_that_does_not_fit_is_refused() -> void:
	var content := Small.content()
	var good := _game().to_dictionary()
	check(MergeGame.restore(content, good).is_ok())
	var changes: Array = [
		["cells", [[], []]],
		["cells", [["rock", 9], [], [], [], [], []]],
		["cells", [["gold", 1], [], [], [], [], []]],
		["energy", 99],
		["level", 0],
		["orders", []],
		["rng", {}],
	]
	for change: Array in changes:
		var bad := good.duplicate(true)
		bad[change[0]] = change[1]
		check_eq(MergeGame.restore(content, bad).code(), &"save_incompatible", str(change))
	check_eq(MergeGame.restore(content, {}).code(), &"save_incompatible")


func test_the_same_seed_played_the_same_way_goes_the_same_way() -> void:
	var content: MergeDefinitions = MergeDefinitions.load_file(DATA_PATH).value()
	var first := MergeGame.create(content, 5)
	var second := MergeGame.create(content, 5)
	var other := MergeGame.create(content, 6)
	for game: MergeGame in [first, second, other]:
		MergePilot.new().play(game, 1800.0)
	check(first.delivered > 5)
	check_eq(first.cells, second.cells)
	check_eq(first.orders, second.orders)
	check(first.to_dictionary() != other.to_dictionary(), "and another seed another way")
