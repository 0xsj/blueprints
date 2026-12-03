extends TestCase

const DATA_PATH := "res://data/board.json"
const ROLL := BoardGame.Phase.ROLL
const DECIDE := BoardGame.Phase.DECIDE
const OVER := BoardGame.Phase.OVER
const NO_ONE := BoardGame.NO_ONE

# The fixture board:
# 0 start, 1 A1, 2 A2, 3 event, 4 B1, 5 tax, 6 rest, 7 B2


## Small, exact content. Each test overrides the few things it is about.
func _content(rules: Dictionary = {}, events: Array = [], heroes: Array = []) -> BoardDefinitions:
	var base_rules := {
		"start_cash": 100,
		"lap_bonus": 10,
		"max_rounds": 50,
		"max_level": 2,
		"dice": 1,
		"die_sides": 6,
		"sell_rate": 0.5,
		"upgrade_cost_rate": 0.5,
		"upgrade_rent_step": 1.0,
		"district_bonus": 2.0,
	}
	base_rules.merge(rules, true)
	var base_heroes := [
		_hero("plain", {"kind": "shield", "name": "Shield", "cooldown": 3}),
		_hero("other", {"kind": "shield", "name": "Shield", "cooldown": 3}),
	]
	var data := {
		"rules": base_rules,
		"districts": [{"id": "a", "name": "A"}, {"id": "b", "name": "B"}],
		"spaces":
		[
			{"kind": "start"},
			{"kind": "property", "name": "A1", "district": "a", "price": 20, "rent": 4},
			{"kind": "property", "name": "A2", "district": "a", "price": 20, "rent": 4},
			{"kind": "event"},
			{"kind": "property", "name": "B1", "district": "b", "price": 40, "rent": 10},
			{"kind": "tax", "amount": 30},
			{"kind": "rest"},
			{"kind": "property", "name": "B2", "district": "b", "price": 40, "rent": 10},
		],
		"events": events,
		"heroes": base_heroes + heroes,
	}
	var outcome := BoardDefinitions.from_dictionary(data)
	check(outcome.is_ok(), "fixture content loads: %s" % [outcome.details()])
	return outcome.value()


func _hero(id: String, power: Dictionary, modifiers: Array = []) -> Dictionary:
	return {"id": id, "name": id.capitalize(), "modifiers": modifiers, "power": power}


func _game(content: BoardDefinitions, heroes: Array = ["plain", "other"]) -> BoardGame:
	var seats := []
	for id: String in heroes:
		seats.append({"hero": id})
	var outcome := BoardGame.create(content, 1, seats)
	check(outcome.is_ok(), "the game starts: %s" % outcome.message())
	return outcome.value()


## Moves the current player and takes or turns down whatever is offered.
func _turn(game: BoardGame, steps: int, take: bool = false) -> void:
	check(game.roll(steps).is_ok(), "roll %d" % steps)
	if game.phase == DECIDE:
		check((game.accept() if take else game.decline()).is_ok(), "decision")


func test_create_checks_the_seats() -> void:
	var content := _content()
	check_eq(BoardGame.create(content, 1, [{"hero": "plain"}]).code(), &"invalid_seats")
	var five := []
	for index in 5:
		five.append({"hero": "plain"})
	check_eq(BoardGame.create(content, 1, five).code(), &"invalid_seats")
	check_eq(
		BoardGame.create(content, 1, [{"hero": "plain"}, {"hero": "nobody"}]).code(),
		&"invalid_seats"
	)
	check_eq(BoardGame.create(content, 1, [{"hero": "plain"}, "x"]).code(), &"invalid_seats")


func test_a_new_game() -> void:
	var content := _content()
	var seats := [{"hero": "plain", "name": "Ada"}, {"hero": "other", "bot": true}]
	var game: BoardGame = BoardGame.create(content, 7, seats).value()
	check_eq(game.player_count(), 2)
	check_eq(game.phase, ROLL)
	check_eq(game.round_number, 1)
	check_eq(game.current, 0)
	var first := game.player(0)
	check_eq(first["name"], "Ada")
	check_eq(first["cash"], 100)
	check_eq(first["position"], 0)
	check_eq(first["worth"], 100)
	check(not first["bot"], "seats are played by people unless marked")
	check_eq(game.player(1)["name"], "Other", "a seat without a name takes the hero's")
	check(game.player(1)["bot"], "bot is kept")
	check_eq(game.player(9), {})
	check_eq(game.space(1)["owner"], NO_ONE)
	check_eq(game.winner(), NO_ONE)


func test_rolling_is_decided_by_the_seed() -> void:
	var content := _content({"dice": 2})
	var first: BoardGame = (
		BoardGame.create(content, 42, [{"hero": "plain"}, {"hero": "other"}]).value()
	)
	var second: BoardGame = (
		BoardGame.create(content, 42, [{"hero": "plain"}, {"hero": "other"}]).value()
	)
	var rolled: Dictionary = first.roll().value()
	check_eq(second.roll().value(), rolled)
	var dice: Array = rolled["dice"]
	check_eq(dice.size(), 2)
	check_eq(rolled["steps"], dice[0] + dice[1])
	check_eq(rolled["to"], (rolled["from"] + rolled["steps"]) % 8)
	check_eq(first.last_roll, dice)
	for face: int in dice:
		check(face >= 1 and face <= 6, "a face of the die")


func test_buying_a_property() -> void:
	var game := _game(_content())
	check(game.roll(1).is_ok(), "move to A1")
	check_eq(game.phase, DECIDE)
	check_eq(game.pending(), {"kind": &"buy", "space": 1, "cost": 20})
	check_eq(game.roll().code(), &"wrong_phase", "no rolling while deciding")
	check_eq(game.use_power().code(), &"wrong_phase")
	check(game.accept().is_ok(), "buy")
	check_eq(game.space(1)["owner"], 0)
	check_eq(game.player(0)["cash"], 80)
	check_eq(game.player(0)["worth"], 100, "property counts at its price")
	check_eq(game.player(0)["properties"], [1] as Array[int])
	check_eq(game.current, 1, "the turn passes")
	check_eq(game.phase, ROLL)
	check_eq(game.accept().code(), &"wrong_phase")
	check_eq(game.decline().code(), &"wrong_phase")


func test_declining_leaves_it_for_sale() -> void:
	var game := _game(_content())
	_turn(game, 1)
	check_eq(game.space(1)["owner"], NO_ONE)
	check_eq(game.player(0)["cash"], 100)
	check_eq(game.current, 1)


func test_no_offer_without_the_money() -> void:
	var game := _game(_content({"start_cash": 15}))
	check(game.roll(1).is_ok(), "move to A1")
	check_eq(game.phase, ROLL, "nothing to decide")
	check_eq(game.current, 1)
	check_eq(game.feed().back()["kind"], &"pass")


func test_rent_goes_to_the_owner() -> void:
	var game := _game(_content())
	_turn(game, 1, true)
	check(game.roll(1).is_ok(), "the other player lands on A1")
	check_eq(game.player(1)["cash"], 96)
	check_eq(game.player(0)["cash"], 84)
	check_eq(game.current, 0, "paying rent ends the turn")
	check_eq(game.feed().back()["kind"], &"rent")


func test_a_whole_district_doubles_rent() -> void:
	var game := _game(_content())
	_turn(game, 1, true)
	_turn(game, 6)
	check_eq(game.rent(1), 4)
	check(not game.space(1)["complete"], "half a district")
	_turn(game, 1, true)
	check(game.space(1)["complete"], "both of district a")
	check_eq(game.rent(1), 8)
	check_eq(game.rent(2), 8)
	check_eq(game.space(2)["rent_now"], 8)


func test_upgrading_raises_rent() -> void:
	var game := _game(_content())
	_turn(game, 1, true)
	_turn(game, 6)
	check(game.roll(8).is_ok(), "all the way round to A1")
	check_eq(game.pending(), {"kind": &"upgrade", "space": 1, "cost": 10})
	check(game.accept().is_ok(), "upgrade")
	check_eq(game.space(1)["level"], 1)
	check_eq(game.rent(1), 8, "one level adds the base rent again")
	check_eq(game.player(0)["worth"], 110 - 0, "cash 80 + 10 lap - 10, property 20 + 10")
	_turn(game, 6)
	_turn(game, 8, true)
	check_eq(game.space(1)["level"], 2)
	check_eq(game.rent(1), 12)
	_turn(game, 6)
	check(game.roll(8).is_ok(), "round again")
	check_eq(game.phase, ROLL, "no offer at the top level")
	check_eq(game.current, 1)


func test_passing_the_start_pays_the_lap_bonus() -> void:
	var game := _game(_content())
	_turn(game, 6)
	_turn(game, 6)
	check(game.roll(2).is_ok(), "6 + 2 lands exactly on the start")
	check_eq(game.player(0)["cash"], 110)
	check_eq(game.player(0)["laps"], 1)
	check_eq(game.player(0)["position"], 0)
	_turn(game, 4)
	check_eq(game.player(1)["position"], 2, "6 + 4 passes the start and stops on A2")
	check_eq(game.player(1)["cash"], 110)
	check_eq(game.player(1)["laps"], 1)
	check_eq(game.feed().back()["kind"], &"lap")


func test_tax_goes_to_the_bank() -> void:
	var game := _game(_content())
	check(game.roll(5).is_ok(), "the tax space")
	check_eq(game.player(0)["cash"], 70)
	check_eq(game.player(1)["cash"], 100)
	check_eq(game.current, 1)


func test_selling_to_pay() -> void:
	var game := _game(_content({"start_cash": 45}))
	_turn(game, 1, true)
	_turn(game, 6)
	check_eq(game.player(0)["cash"], 25)
	check(game.roll(4).is_ok(), "A1 to the tax space, owing 30 with 25")
	check_eq(game.space(1)["owner"], NO_ONE, "A1 went back to the bank")
	check_eq(game.player(0)["cash"], 5, "25 + half of 20, less 30")
	check(not game.player(0)["out"], "still in")
	var kinds := game.feed().map(func(entry: Dictionary) -> StringName: return entry["kind"])
	check(kinds.has(&"sale"), "the sale is reported")


func test_a_player_who_cannot_pay_is_out_and_the_last_one_wins() -> void:
	var game := _game(_content({"start_cash": 25}))
	check(game.roll(5).is_ok(), "owes 30 with 25 and nothing to sell")
	check(game.player(0)["out"], "out")
	check_eq(game.player(0)["cash"], 0)
	check_eq(game.phase, OVER)
	check_eq(game.winner(), 1)
	check_eq(game.standings(), [1, 0] as Array[int])
	check_eq(game.roll().code(), &"wrong_phase")
	check_eq(game.suggest(), &"")
	check_eq(game.play_suggested().code(), &"wrong_phase")


func test_what_a_bankrupt_player_had_goes_to_the_owner() -> void:
	var content := _content({"start_cash": 42})
	var game := _game(content)
	_turn(game, 4, true)
	check(game.roll(4).is_ok(), "lands on B1 owing 10")
	check_eq(game.player(1)["cash"], 32)
	check_eq(game.player(0)["cash"], 12)
	# Leave the second player 3 by moving them to the tax space.
	_turn(game, 2)
	check(game.roll(1).is_ok(), "B1 to tax: pays 30 of 32")
	check_eq(game.player(1)["cash"], 2)
	_turn(game, 2)
	check(game.roll(7).is_ok(), "tax round to B1, collecting 10 on the way and owing 10")
	check_eq(game.player(1)["cash"], 2)
	check_eq(game.player(0)["cash"], 32, "12 + 10 lap + 10 rent")


func test_three_players_carry_on_when_one_is_out() -> void:
	var game := _game(_content({"start_cash": 25}), ["plain", "other", "plain"])
	check(game.roll(5).is_ok(), "the first player goes out")
	check_eq(game.phase, ROLL)
	check_eq(game.current, 1)
	_turn(game, 6)
	_turn(game, 6)
	check_eq(game.current, 1, "the player who is out is skipped")
	check_eq(game.round_number, 2)


func test_the_game_ends_after_the_last_round() -> void:
	var game := _game(_content({"max_rounds": 2}))
	_turn(game, 1, true)
	_turn(game, 6)
	check_eq(game.round_number, 2)
	_turn(game, 5)
	check_eq(game.phase, ROLL)
	_turn(game, 6)
	check_eq(game.phase, OVER)
	# The first player has 80 + 20 in property - 0; the second paid 30 tax... no:
	# first: bought A1 (80 cash + 20), then rest. second: rest, then B1 declined.
	check_eq(game.player(0)["worth"], 100)
	check_eq(game.player(1)["worth"], 110, "collected the lap bonus")
	check_eq(game.winner(), 1)
	check_eq(game.feed().back()["kind"], &"over")


func test_an_earlier_seat_wins_a_tie() -> void:
	var game := _game(_content({"max_rounds": 1}))
	_turn(game, 6)
	_turn(game, 6)
	check_eq(game.phase, OVER)
	check_eq(game.winner(), 0)


func test_shield_waives_one_rent() -> void:
	var game := _game(_content())
	_turn(game, 1, true)
	check(game.power_ready(), "ready at the start")
	check(game.use_power().is_ok(), "shield up")
	check_eq(game.use_power().code(), &"not_ready")
	check(game.player(1)["shield"], "shielded")
	check_eq(game.phase, ROLL, "the player still rolls")
	check(game.roll(1).is_ok(), "onto A1")
	check_eq(game.player(1)["cash"], 100, "no rent")
	check(not game.player(1)["shield"], "used up")
	check_eq(game.feed().back()["kind"], &"shield")
	_turn(game, 6)
	check(game.roll(8).is_ok(), "back onto A1")
	check_eq(game.player(1)["cash"], 106, "lap bonus, less rent this time")


func test_cooldown_counts_own_turns() -> void:
	var game := _game(_content())
	check(game.use_power().is_ok(), "used")
	check_eq(game.player(0)["cooldown"], 3)
	_turn(game, 6)
	check_eq(game.player(0)["cooldown"], 2, "the turn it was used in counts")
	_turn(game, 6)
	check_eq(game.player(0)["cooldown"], 2, "another player's turn does not")
	_turn(game, 6)
	_turn(game, 6)
	_turn(game, 6)
	_turn(game, 6)
	check_eq(game.player(0)["cooldown"], 0)
	check_eq(game.use_power().code(), &"no_effect", "already shielded, and not spent")
	check_eq(game.player(0)["cooldown"], 0)


func test_collect_takes_from_everyone_else() -> void:
	var taker := _hero("taker", {"kind": "collect", "name": "Collect", "cooldown": 2, "amount": 30})
	var game := _game(_content({"start_cash": 40}, [], [taker]), ["taker", "plain", "other"])
	_turn(game, 6)
	check(game.roll(5).is_ok(), "the second player pays tax and has 10")
	_turn(game, 6)
	var used := game.use_power()
	check(used.is_ok(), used.message())
	check_eq(used.value()["collected"], 40, "30 and all 10 of the other's")
	check_eq(game.player(0)["cash"], 80)
	check_eq(game.player(1)["cash"], 0)
	check(not game.player(1)["out"], "collecting never puts anyone out")
	check_eq(game.player(2)["cash"], 10)
	check_eq(game.phase, ROLL, "the player still rolls")


func test_jump_goes_to_the_next_free_property() -> void:
	var jumper := _hero("jumper", {"kind": "jump", "name": "Jump", "cooldown": 2})
	var game := _game(_content({}, [], [jumper]), ["plain", "jumper"])
	_turn(game, 1, true)
	var used := game.use_power()
	check(used.is_ok(), used.message())
	check_eq(used.value()["space"], 2, "A1 is taken, so A2")
	check_eq(game.player(1)["position"], 2)
	check_eq(game.phase, DECIDE, "the jump is the move")
	check_eq(game.pending()["kind"], &"buy")
	check(game.accept().is_ok(), "buy A2")
	check_eq(game.current, 0)


func test_jump_wraps_and_is_refused_when_nothing_is_free() -> void:
	var jumper := _hero("jumper", {"kind": "jump", "name": "Jump", "cooldown": 1})
	var game := _game(_content({"start_cash": 500}, [], [jumper]), ["jumper", "plain"])
	_turn(game, 7, true)
	_turn(game, 6)
	check_eq(game.use_power().value()["space"], 1, "wraps past the start")
	check_eq(game.player(0)["laps"], 1)
	check(game.accept().is_ok(), "A1")
	_turn(game, 6)
	check(game.use_power().is_ok(), "A2")
	check(game.accept().is_ok(), "A2")
	_turn(game, 6)
	check(game.use_power().is_ok(), "B1")
	check(game.accept().is_ok(), "B1")
	_turn(game, 6)
	check_eq(game.use_power().code(), &"no_target")
	check_eq(game.player(0)["cooldown"], 0, "a refused power is not spent")


func test_a_power_can_change_numbers_for_a_while() -> void:
	var saver := _hero(
		"saver",
		{
			"kind": "modifiers",
			"name": "Save",
			"cooldown": 4,
			"modifiers": [{"stat": "rent_paid", "op": "multiply", "value": 0.5, "ticks": 2}],
		}
	)
	var game := _game(_content({}, [], [saver]), ["plain", "saver"])
	_turn(game, 4, true)
	check(game.use_power().is_ok(), "half rent")
	check_near(game.stat(1, &"rent_paid"), 0.5)
	check_eq(game.rent(4, 1), 5)
	check_eq(game.rent(4), 10, "the listed rent is unchanged")
	check(game.roll(4).is_ok(), "onto B1")
	check_eq(game.player(1)["cash"], 95)
	_turn(game, 6)
	check_near(game.stat(1, &"rent_paid"), 0.5, 1e-9, "lasts a second turn")
	_turn(game, 6)
	check_near(game.stat(1, &"rent_paid"), 1.0, 1e-9, "then wears off")


func test_a_hero_changes_its_own_numbers_only() -> void:
	var buyer := _hero(
		"buyer",
		{"kind": "shield", "name": "Shield", "cooldown": 2},
		[
			{"stat": "buy_cost", "op": "multiply", "value": 0.5},
			{"stat": "upgrade_cost", "op": "multiply", "value": 0.5},
			{"stat": "lap_bonus", "op": "add", "value": 5},
			{"stat": "rent_income", "op": "scale", "value": 0.5},
			{"stat": "move_bonus", "op": "add", "value": 1},
		]
	)
	var game := _game(_content({}, [], [buyer]), ["buyer", "plain"])
	check_eq(game.buy_cost(0, 1), 10)
	check_eq(game.buy_cost(1, 1), 20)
	check_eq(game.upgrade_cost(0, 1), 5)
	check_eq(game.upgrade_cost(1, 1), 10)
	check_near(game.stat(0, &"lap_bonus"), 15.0)
	check_near(game.stat(1, &"lap_bonus"), 10.0)
	check_near(game.stat(0, &"luck"), 0.0, 1e-9, "an unknown stat is 0")
	_turn(game, 1, true)
	check_eq(game.player(0)["cash"], 90)
	check_eq(game.rent(1), 6, "4 and a half more")
	var rolled: Dictionary = game.roll().value()
	check_eq(rolled["steps"], rolled["dice"][0], "no bonus for the plain hero")
	if game.phase == DECIDE:
		game.decline()
	rolled = game.roll().value()
	check_eq(rolled["steps"], rolled["dice"][0] + 1, "the hero moves one further")


func test_event_cash() -> void:
	var gain := [{"id": "gain", "text": "Gain.", "cash": 12}]
	var game := _game(_content({}, gain))
	check(game.roll(3).is_ok(), "the event space")
	check_eq(game.player(0)["cash"], 112)
	check_eq(game.current, 1)
	var entry: Dictionary = game.feed().back()
	check_eq(entry["kind"], &"event")
	check_eq(entry["text"], "Gain.")
	var loss := [{"id": "loss", "text": "Lose.", "cash": -200}]
	var hard := _game(_content({}, loss), ["plain", "other", "plain"])
	check(hard.roll(3).is_ok(), "a loss that cannot be paid")
	check(hard.player(0)["out"], "out")
	check_eq(hard.current, 1)


func test_event_moves() -> void:
	var ahead := [{"id": "ahead", "text": "Ahead.", "move": 1}]
	var game := _game(_content({}, ahead))
	check(game.roll(3).is_ok(), "the event space")
	check_eq(game.player(0)["position"], 4)
	check_eq(game.phase, DECIDE, "the space reached is dealt with")
	check_eq(game.pending()["space"], 4)
	var back := [{"id": "back", "text": "Back.", "move": -3}]
	var other := _game(_content({}, back))
	check(other.roll(3).is_ok(), "the event space")
	check_eq(other.player(0)["position"], 0)
	check_eq(other.player(0)["cash"], 100, "going backwards pays no lap bonus")
	var loop := [{"id": "loop", "text": "Loop.", "move": 8}]
	var third := _game(_content({}, loop))
	check(third.roll(3).is_ok(), "an event that leads back to an event space")
	check_eq(third.player(0)["position"], 3)
	check_eq(third.player(0)["cash"], 110, "one lap bonus and no second event")
	check_eq(third.current, 1)


func test_event_modifiers_wear_off() -> void:
	var boom := [
		{
			"id": "boom",
			"text": "Boom.",
			"modifiers": [{"stat": "rent_income", "op": "scale", "value": 1.0, "ticks": 2}],
		}
	]
	var game := _game(_content({}, boom))
	check(game.roll(3).is_ok(), "the event space")
	check_near(game.stat(0, &"rent_income"), 2.0, 1e-9, "the turn it happened in counts as one")
	_turn(game, 6)
	check_near(game.stat(0, &"rent_income"), 2.0, 1e-9, "another player's turn does not count")
	_turn(game, 3)
	check_near(game.stat(0, &"rent_income"), 1.0, 1e-9, "gone after the second turn")


func test_feed_is_capped() -> void:
	var game := _game(_content())
	for turn in 80:
		_turn(game, 5 if game.player(game.current)["cash"] > 60 else 8)
		if game.phase == OVER:
			break
	check(game.feed().size() <= BoardGame.MAX_FEED, "no more than the cap")
	check(game.feed().size() > 0, "something happened")


func test_save_round_trip_continues_identically() -> void:
	var loaded := BoardDefinitions.load_file(DATA_PATH)
	check(loaded.is_ok(), loaded.message())
	var content: BoardDefinitions = loaded.value()
	var seats := [{"hero": "merchant", "name": "Ada"}, {"hero": "courier", "bot": true}]
	seats.append({"hero": "landlord", "bot": true})
	var game: BoardGame = BoardGame.create(content, 2026, seats).value()
	var saw_decide := false
	for step in 400:
		if game.phase == OVER:
			break
		# JSON text and back, as the save store does.
		var text := JSON.stringify(game.to_dictionary())
		var restored := BoardGame.restore(content, JSON.parse_string(text))
		check(restored.is_ok(), "step %d: %s %s" % [step, restored.message(), restored.details()])
		if restored.is_failure():
			return
		var copy: BoardGame = restored.value()
		check_eq(copy.to_dictionary(), game.to_dictionary(), "step %d" % step)
		saw_decide = saw_decide or game.phase == DECIDE
		check(game.play_suggested().is_ok(), "original plays")
		check(copy.play_suggested().is_ok(), "copy plays")
		check_eq(copy.to_dictionary(), game.to_dictionary(), "after step %d" % step)
	check(saw_decide, "a save was taken while a choice was on offer")
	check_eq(game.phase, OVER, "the game finished")
	check_eq(game.player(0)["name"], "Ada")


func test_restore_refuses_what_does_not_fit() -> void:
	var content := _content()
	var game := _game(content)
	_turn(game, 1, true)
	var good := game.to_dictionary()
	check(BoardGame.restore(content, good).is_ok(), "the untouched save loads")
	var cases := {
		"seed": func(d: Dictionary) -> void: d["seed"] = "abc",
		"rng": func(d: Dictionary) -> void: d["rng"] = {},
		"phase": func(d: Dictionary) -> void: d["phase"] = "sleeping",
		"round": func(d: Dictionary) -> void: d["round"] = 0,
		"current": func(d: Dictionary) -> void: d["current"] = 2,
		"one player": func(d: Dictionary) -> void: d["players"] = [d["players"][0]],
		"hero": func(d: Dictionary) -> void: d["players"][0]["hero"] = "nobody",
		"cash": func(d: Dictionary) -> void: d["players"][0]["cash"] = -5,
		"position": func(d: Dictionary) -> void: d["players"][1]["position"] = 8,
		"modifiers": func(d: Dictionary) -> void: d["players"][0]["modifiers"] = [{"stat": 1}],
		"owners size": func(d: Dictionary) -> void: d["owners"] = [0],
		"owner": func(d: Dictionary) -> void: d["owners"][2] = 5,
		"owned start": func(d: Dictionary) -> void: d["owners"][0] = 0,
		"level": func(d: Dictionary) -> void: d["levels"][1] = 3,
		"level without owner": func(d: Dictionary) -> void: d["levels"][2] = 1,
		"no offer": func(d: Dictionary) -> void: d["phase"] = "decide",
		"current out": func(d: Dictionary) -> void: d["players"][1]["out"] = true,
		"die": func(d: Dictionary) -> void: d["last_roll"] = [9],
	}
	for label: String in cases:
		var broken: Dictionary = good.duplicate(true)
		var change: Callable = cases[label]
		change.call(broken)
		var outcome := BoardGame.restore(content, broken)
		check_eq(outcome.code(), &"save_incompatible", label)
		check(not outcome.details().get("problems", []).is_empty(), "%s lists problems" % label)
	check_eq(BoardGame.restore(content, {}).code(), &"save_incompatible")


func test_computer_players_finish_every_game() -> void:
	var loaded := BoardDefinitions.load_file(DATA_PATH)
	check(loaded.is_ok(), loaded.message())
	var content: BoardDefinitions = loaded.value()
	for seed_value in 30:
		var seats := []
		for index in 2 + seed_value % 3:
			seats.append({"hero": String(content.hero_ids[(seed_value + index) % 4]), "bot": true})
		var game: BoardGame = BoardGame.create(content, seed_value, seats).value()
		var steps := 0
		while game.phase != OVER and steps < 2000:
			check(game.play_suggested().is_ok(), "seed %d step %d" % [seed_value, steps])
			steps += 1
			var total := 0
			for index in game.player_count():
				var described := game.player(index)
				check(described["cash"] >= 0, "seed %d: cash never goes below 0" % seed_value)
				total += described["properties"].size()
				if described["out"]:
					check(described["properties"].is_empty(), "a player who is out owns nothing")
			check(total <= 15, "no property has two owners")
		check_eq(game.phase, OVER, "seed %d ends" % seed_value)
		check(game.round_number <= content.max_rounds + 1, "inside the round limit")
		check(not game.player(game.winner())["out"], "the winner is still in")


func test_turns_and_reports_are_counted() -> void:
	var game := _game(_content())
	check_eq(game.turn, 0)
	check_eq(game.reported, 0)
	game.roll(1)
	check_eq(game.turn, 0, "an offer keeps the turn open")
	game.accept()
	check_eq(game.turn, 1)
	check_eq(game.reported, game.feed().size())
	# The count keeps rising after the feed has stopped growing.
	for step in 400:
		if game.phase == OVER:
			break
		game.play_suggested()
	check_eq(game.feed().size(), BoardGame.MAX_FEED)
	check(game.reported > BoardGame.MAX_FEED, "more was reported than the feed keeps")
