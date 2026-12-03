extends TestCase
## The pilot, and through it the numbers: a game keeps going, at a pace
## the energy sets.

const DATA_PATH := "res://data/merge.json"
const Small := preload("res://tests/test_merge_definitions.gd")


func _content() -> MergeDefinitions:
	return MergeDefinitions.load_file(DATA_PATH).value()


func test_the_pilot_gets_on_in_ten_minutes_and_much_further_in_two_hours() -> void:
	var content := _content()
	for seed_value in [1, 2, 3]:
		var game := MergeGame.create(content, seed_value)
		var pilot := MergePilot.new()
		pilot.play(game, 600.0)
		check(
			game.level >= 3 and game.level <= 8,
			"seed %d after ten minutes: %d" % [seed_value, game.level]
		)
		check(game.delivered >= 8)
		var early := game.delivered
		pilot.play(game, 7200.0)
		check(game.level >= 8, "seed %d after two hours more: %d" % [seed_value, game.level])
		check(game.delivered > early + 20, "and orders keep being filled")
		check(game.is_open(content.chain_ids[-1]), "every chain is open by then")


func test_energy_and_not_the_board_is_what_holds_the_pilot_up() -> void:
	var game := MergeGame.create(_content(), 2)
	MergePilot.new().play(game, 3600.0)
	check(game.free_cells() > 10, "the board is not choked: %d free" % game.free_cells())
	check(game.energy < game.content.energy_most / 2, "and the energy is spent")


func test_the_pilot_does_one_thing_at_a_time_and_waits_when_there_is_nothing() -> void:
	var content := Small.content()
	var game := MergeGame.create(content, 1)
	var pilot := MergePilot.new()
	game.cells[0] = {"chain": &"rock", "tier": 2}
	check(pilot.act(game), "it hands over what an order wants")
	check_eq(game.delivered, 1)
	game.cells[0] = {"chain": &"rock", "tier": 1}
	game.cells[1] = {"chain": &"rock", "tier": 1}
	check_eq(pilot.find_merge(game), [Vector2i(0, 0), Vector2i(1, 0)] as Array[Vector2i])
	game.cells[0] = {"chain": &"rock", "tier": 3}
	game.cells[1] = {"chain": &"rock", "tier": 3}
	check(pilot.find_merge(game).is_empty(), "it does not merge past what any order wants")
	game.cells[0] = {}
	game.cells[1] = {}
	game.energy = 0
	game.coins = 0
	check(not pilot.act(game), "no energy and no coins: it waits")
	game.coins = 10
	check(pilot.act(game), "with coins it buys energy")
	check(game.energy > 0)
