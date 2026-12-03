extends TestCase

const Small := preload("res://tests/test_deck_definitions.gd")
const DATA_PATH := "res://data/deck.json"


## The small run: a fight with an imp, a rest, and the king.
func _run(seed_value: int = 3) -> DeckRun:
	return DeckRun.create(Small.content(), seed_value)


## Wins the fight in progress outright.
func _win(run: DeckRun) -> void:
	for enemy in run.battle.enemies:
		enemy["health"] = 0
	run.battle.is_won = true
	run.settle()


func _kinds(run: DeckRun) -> Array:
	return run.events.recent().map(func(entry: Dictionary) -> StringName: return entry["kind"])


func test_a_run_begins_at_its_first_fight_with_the_starter_deck() -> void:
	var run := _run()
	check_eq(run.stage, 0)
	check_eq(run.stage_kind(), &"fight")
	check_eq(run.stage_count(), 3)
	check_eq(run.state, DeckRun.State.BATTLE)
	check_eq(run.health, 30)
	check_eq(run.deck.size(), 6)
	check(run.battle != null)
	check_eq(run.battle.enemies[0]["kind"], &"imp")
	check_eq(run.battle.health, 30)


func test_a_fight_won_offers_cards_and_one_can_be_taken() -> void:
	var run := _run()
	run.settle()
	check_eq(run.state, DeckRun.State.BATTLE, "nothing is settled while the fight goes on")
	run.battle.health = 21
	_win(run)
	check_eq(run.state, DeckRun.State.REWARD)
	check_eq(run.health, 21, "the health left is carried on")
	check_eq(run.fights_won, 1)
	check_eq(run.offers.size(), 2)
	check(run.offers[0] != run.offers[1], "two different cards")
	for id in run.offers:
		check_eq(run.content.card(id)["rarity"], &"common", "never a starter card")
	check_eq(run.take(5).code(), &"bad_choice")
	check_eq(run.take(-2).code(), &"bad_choice")
	var wanted := run.offers[1]
	check(run.take(1).is_ok())
	check_eq(run.deck.back(), wanted)
	check_eq(run.deck.size(), 7)
	check_eq(run.stage, 1, "and the run goes on")
	check_eq(run.take(0).code(), &"no_offer")


func test_the_cards_on_offer_can_all_be_passed_over() -> void:
	var run := _run()
	_win(run)
	check(run.take(-1).is_ok())
	check_eq(run.deck.size(), 6)
	check_eq(run.stage, 1)


func test_a_rest_gives_health_back_or_forgets_a_card() -> void:
	var run := _run()
	check_eq(run.rest().code(), &"not_resting")
	check_eq(run.forget(0).code(), &"not_resting")
	run.battle.health = 10
	_win(run)
	run.take(-1)
	check_eq(run.state, DeckRun.State.REST)
	check(run.battle == null)
	check_eq(run.rest_amount(), 15, "half of thirty")
	check(run.can_forget())
	check_eq(run.rest().value(), 15)
	check_eq(run.health, 25)
	check_eq(run.stage, 2)
	check_eq(run.stage_kind(), &"boss")

	run = _run()
	run.battle.health = 28
	_win(run)
	run.take(-1)
	check_eq(run.rest_amount(), 2, "never past the most")
	check_eq(run.forget(9).code(), &"no_card")
	var gone := run.deck[1]
	check_eq(run.forget(1).value(), gone)
	check_eq(run.deck.size(), 5)
	check_eq(run.health, 28, "forgetting gives no health back")
	check_eq(run.stage, 2)


func test_a_deck_is_never_forgotten_below_its_least() -> void:
	var run := _run()
	_win(run)
	run.take(-1)
	run.deck.resize(5)
	check(not run.can_forget())
	check_eq(run.forget(0).code(), &"deck_too_small")
	check_eq(run.state, DeckRun.State.REST)


func test_the_last_fight_won_wins_the_run() -> void:
	var run := _run()
	_win(run)
	run.take(-1)
	run.rest()
	check_eq(run.battle.enemies[0]["kind"], &"king")
	_win(run)
	check_eq(run.state, DeckRun.State.WON)
	check(run.is_over())
	check(run.offers.is_empty(), "nothing is offered after the last")
	check_eq(_kinds(run).back(), &"run_won")


func test_a_fight_lost_loses_the_run() -> void:
	var run := _run()
	run.battle.health = 0
	run.battle.is_lost = true
	run.settle()
	check_eq(run.state, DeckRun.State.LOST)
	check_eq(run.health, 0)
	check_eq(_kinds(run).back(), &"run_lost")


func test_later_stages_are_tougher() -> void:
	var content := Small.content()
	content.grow_a_stage = 0.5
	var run := DeckRun.create(content, 3)
	check_eq(run.battle.enemies[0]["health"], 10)
	_win(run)
	run.take(-1)
	run.rest()
	check_eq(run.battle.enemies[0]["health"], 40, "the king's twenty, doubled two stages in")
	check_eq(run.battle.intent(0)["amount"], 12, "and he hits twice as hard")


func test_a_run_saved_is_taken_up_at_the_start_of_its_stage() -> void:
	var content: DeckDefinitions = DeckDefinitions.load_file(DATA_PATH).value()
	var run := DeckRun.create(content, 21)
	run.battle.health = 55
	_win(run)
	run.take(0)
	check_eq(run.stage, 1)
	var hand := run.battle.hand.duplicate()
	var foes := run.battle.enemies.duplicate(true)
	run.battle.play(0)
	run.battle.end_turn()
	var saved: Variant = JSON.parse_string(JSON.stringify(run.to_dictionary()))
	var restored := DeckRun.restore(content, saved)
	check(restored.is_ok(), str(restored.details()))
	var again: DeckRun = restored.value()
	check_eq(again.stage, 1)
	check_eq(again.health, 55)
	check_eq(again.deck, run.deck)
	check_eq(again.fights_won, 1)
	check_eq(again.battle.turn, 1, "the fight begins afresh")
	check_eq(again.battle.hand, hand, "with the hand it began with")
	check_eq(again.battle.enemies, foes, "against the same enemies")


func test_a_save_that_does_not_fit_is_refused() -> void:
	var content := Small.content()
	var good := _run().to_dictionary()
	check(DeckRun.restore(content, good).is_ok())
	for change: Array in [
		["stage", 9],
		["health", 0],
		["health", 99],
		["deck", ["hit", "sword"]],
		["deck", []],
		["rng", {"state": "x"}]
	]:
		var bad := good.duplicate(true)
		bad[change[0]] = change[1]
		var restored := DeckRun.restore(content, bad)
		check_eq(restored.code(), &"save_incompatible", str(change))
	check_eq(DeckRun.restore(content, {}).code(), &"save_incompatible")


func test_the_same_seed_played_the_same_way_goes_the_same_way() -> void:
	var content: DeckDefinitions = DeckDefinitions.load_file(DATA_PATH).value()
	var first := DeckRun.create(content, 8)
	var second := DeckRun.create(content, 8)
	DeckPilot.new().play(first)
	DeckPilot.new().play(second)
	check(first.is_over())
	check_eq(first.state, second.state)
	check_eq(first.health, second.health)
	check_eq(first.deck, second.deck)
	check_eq(first.stage, second.stage)
