extends TestCase
## The pilot, and through it the numbers: a run can be won by a plain
## plan, though not every time, and not by doing nothing.

const DATA_PATH := "res://data/deck.json"
const Small := preload("res://tests/test_deck_definitions.gd")


func _content() -> DeckDefinitions:
	return DeckDefinitions.load_file(DATA_PATH).value()


func test_the_pilot_wins_some_runs_and_gets_far_in_the_rest() -> void:
	var content := _content()
	var won := 0
	var runs := 30
	for seed_value in range(1, runs + 1):
		var run := DeckRun.create(content, seed_value)
		DeckPilot.new().play(run)
		check(run.is_over(), "seed %d came to an end" % seed_value)
		check(run.stage >= content.stages.size() / 2, "seed %d got past half way" % seed_value)
		won += 1 if run.state == DeckRun.State.WON else 0
	check(won >= runs / 5, "it wins at least one run in five: %d of %d" % [won, runs])
	check(won <= runs * 9 / 10, "and not nearly all of them: %d of %d" % [won, runs])


func test_ending_every_turn_at_once_loses() -> void:
	var content := _content()
	var run := DeckRun.create(content, 1)
	for turn in 200:
		if run.battle.is_over():
			break
		run.battle.end_turn()
	run.settle()
	check_eq(run.state, DeckRun.State.LOST)
	check_eq(run.stage, 0, "in the very first fight")


func test_the_pilot_finishes_an_enemy_when_it_can_and_blocks_when_it_cannot() -> void:
	var content := Small.content()
	var deck: Array[StringName] = [&"wall", &"hit"]
	var battle := DeckBattle.create(
		content, deck, [&"imp"] as Array[StringName], 30, 30, SeededRng.new(1)
	)
	battle.hand = [&"wall", &"hit"] as Array[StringName]
	battle.enemies[0]["health"] = 5
	var pilot := DeckPilot.new()
	check_eq(pilot.choose(battle), 1, "the hit that ends it")
	battle.enemies[0]["health"] = 10
	check_eq(pilot.choose(battle), 0, "the wall, with four coming")
	battle.block = 4
	check_eq(pilot.choose(battle), 1, "and the hit once that is covered")
	battle.energy = 0
	check_eq(pilot.choose(battle), -1, "nothing it can pay for")


func test_the_pilot_takes_a_rare_card_and_rests_when_hurt() -> void:
	var run := DeckRun.create(_content(), 2)
	var pilot := DeckPilot.new()
	run.offers = [&"lunge", &"whirlwind", &"brace"] as Array[StringName]
	check_eq(pilot.pick(run), 1)
	run.offers = [&"lunge", &"brace"] as Array[StringName]
	check_eq(pilot.pick(run), 0)
	run.offers = [] as Array[StringName]
	check_eq(pilot.pick(run), -1)
	run.state = DeckRun.State.REST
	run.battle = null
	run.health = 20
	pilot.act(run)
	check(run.health > 20, "hurt, it rests")
