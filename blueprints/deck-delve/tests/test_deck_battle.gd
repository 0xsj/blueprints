extends TestCase

const Small := preload("res://tests/test_deck_definitions.gd")


## A fight with exactly these cards in hand, in this order, and more of
## the same to draw; against these enemies.
func _battle(hand: Array, enemies: Array, health: int = 30) -> DeckBattle:
	var deck: Array[StringName] = []
	for id: String in hand:
		deck.append(StringName(id))
	var kinds: Array[StringName] = []
	for id: String in enemies:
		kinds.append(StringName(id))
	var battle := DeckBattle.create(Small.content(), deck, kinds, health, 30, SeededRng.new(5))
	battle.hand.clear()
	battle.draw_pile.clear()
	for id: String in hand:
		battle.hand.append(StringName(id))
	return battle


func _kinds(battle: DeckBattle) -> Array:
	return battle.events.recent().map(func(entry: Dictionary) -> StringName: return entry["kind"])


func test_a_fight_begins_with_a_hand_drawn_and_energy_to_spend() -> void:
	var content := Small.content()
	var battle := DeckBattle.create(
		content, content.starter_deck, [&"imp"] as Array[StringName], 25, 30, SeededRng.new(1)
	)
	check_eq(battle.hand.size(), 3)
	check_eq(battle.draw_pile.size(), 3)
	check_eq(battle.energy, 3)
	check_eq(battle.health, 25)
	check_eq(battle.turn, 1)
	check_eq(battle.enemies.size(), 1)
	check_eq(battle.enemies[0]["health"], 10)
	check_eq(battle.intent(0), {"do": &"attack", "amount": 4, "times": 1})
	check_eq(battle.incoming(), 4)
	check(battle.intent(3).is_empty())
	var other := DeckBattle.create(
		content, content.starter_deck, [&"imp"] as Array[StringName], 25, 30, SeededRng.new(1)
	)
	check_eq(other.hand, battle.hand, "the same seed deals the same hand")


func test_a_card_costs_energy_and_does_what_it_says() -> void:
	var battle := _battle(["hit", "wall", "hit", "hit"], ["king"])
	check(battle.play(0).is_ok())
	check_eq(battle.energy, 2)
	check_eq(battle.enemies[0]["health"], 15)
	check_eq(battle.hand, [&"wall", &"hit", &"hit"] as Array[StringName])
	check_eq(battle.discard_pile, [&"hit"] as Array[StringName])
	battle.play(0)
	check_eq(battle.block, 4)
	check_eq(battle.incoming(), 2, "the block covers four of the six coming")
	battle.play(0)
	check_eq(battle.energy, 0)
	check(not battle.can_play(0))
	check_eq(battle.play(0).code(), &"cannot_afford")
	check_eq(battle.play(7).code(), &"no_card")
	check_eq(battle.play(-1).code(), &"no_card")
	check_eq(_kinds(battle).count(&"played"), 3)


func test_ending_the_turn_lets_the_enemies_act_and_deals_a_new_hand() -> void:
	var battle := _battle(["wall", "hit"], ["imp"])
	battle.discard_pile = [&"hit", &"hit", &"hit"] as Array[StringName]
	battle.play(0)
	check(battle.end_turn().is_ok())
	check_eq(battle.health, 30, "four blocked")
	check_eq(battle.block, 0, "block does not last")
	check_eq(battle.turn, 2)
	check_eq(battle.energy, 3)
	check_eq(battle.hand.size(), 3, "the discard pile was shuffled back in to draw from")
	check_eq(battle.intent(0)["do"], &"block", "and the enemy's next move is up")
	battle.end_turn()
	check_eq(battle.enemies[0]["block"], 3)
	check_eq(battle.intent(0)["do"], &"attack", "its moves go round again")
	battle.hand = [&"hit"] as Array[StringName]
	battle.play(0)
	check_eq(battle.enemies[0]["health"], 8, "its block took three of the five")
	check_eq(battle.enemies[0]["block"], 0)
	battle.end_turn()
	check_eq(battle.health, 26, "nothing blocked this time")


func test_an_attack_of_several_hits_is_blocked_hit_by_hit() -> void:
	var battle := _battle(["wall"], ["bat"])
	battle.block = 3
	battle.end_turn()
	check_eq(battle.health, 29, "two and two against three block")
	check_eq(_kinds(battle).count(&"hurt"), 2)


func test_weak_hurts_less_and_exposed_is_hurt_more() -> void:
	var battle := _battle(["hex", "hit", "hit"], ["king"])
	check_eq(battle.intent(0)["amount"], 6)
	battle.play(0)
	check_eq(battle.enemies[0]["weak"], 2)
	check_eq(battle.enemies[0]["exposed"], 1)
	check_eq(battle.intent(0)["amount"], 4, "three quarters of six, rounded down")
	check_eq(battle.damage_to(0, 5), 7, "half as much again, rounded down")
	battle.play(0)
	check_eq(battle.enemies[0]["health"], 13)
	battle.end_turn()
	check_eq(battle.health, 26)
	check_eq(battle.enemies[0]["weak"], 1, "a turn of each is used up")
	check_eq(battle.enemies[0]["exposed"], 0)
	check_eq(battle.damage_to(0, 5), 5)
	check_eq(battle.damage_to(9, 5), 0)


func test_enemies_can_weaken_and_expose_the_player() -> void:
	var battle := _battle(["hit"], ["bat", "king"])
	battle.enemies[0]["next"] = 1
	battle.end_turn()
	check_eq(battle.weak, 0, "one turn of weakness, and the turn it was given in used it")
	battle = _battle(["hit"], ["bat", "king"])
	battle.enemies[0]["next"] = 2
	battle.end_turn()
	check_eq(battle.exposed, 1)
	check_eq(battle.health, 30 - 9, "the king's six, half as much again, in the same turn")
	check_eq(battle.intent(1)["amount"], 9, "and what he shows next says so")
	battle.weak = 2
	check_eq(battle.damage_to(1, 5), 3, "weak, the player hurts less")


func test_aimed_cards_go_at_the_enemy_aimed_at_and_others_at_all() -> void:
	var battle := _battle(["hit", "sweep", "flurry"], ["imp", "bat"])
	battle.energy = 9
	check_eq(battle.target, 0)
	check(battle.aim(1).is_ok())
	battle.play(0)
	check_eq(battle.enemies[1]["health"], 1)
	check_eq(battle.enemies[0]["health"], 10)
	check_eq(battle.aim(5).code(), &"bad_target")
	battle.play(0)
	check_eq(battle.enemies[0]["health"], 7, "the sweep hit both")
	check_eq(battle.enemies[1]["health"], 0)
	check_eq(battle.target, 0, "aim moved on from the one that fell")
	check_eq(battle.aim(1).code(), &"bad_target", "nobody aims at the fallen")
	check(battle.intent(1).is_empty())
	battle.play(0)
	check_eq(battle.enemies[0]["health"], 1, "two, three times")
	check(_kinds(battle).has(&"enemy_fell"))


func test_the_fight_is_won_when_the_last_enemy_falls() -> void:
	var battle := _battle(["hit", "hit", "hit"], ["imp"])
	battle.play(0)
	check(not battle.is_over())
	battle.play(0)
	check(battle.is_won and battle.is_over())
	check_eq(_kinds(battle).back(), &"won")
	check_eq(battle.play(0).code(), &"over")
	check_eq(battle.end_turn().code(), &"over")


func test_the_fight_is_lost_at_no_health() -> void:
	var battle := _battle(["hit"], ["king", "imp"], 5)
	battle.end_turn()
	check(battle.is_lost)
	check_eq(battle.health, 0)
	check_eq(_kinds(battle).back(), &"lost")
	check_eq(_kinds(battle).count(&"enemy_acted"), 1, "the second enemy never got its turn")


func test_drawing_and_energy_from_a_card_and_a_card_used_once() -> void:
	var battle := _battle(["think", "hit"], ["king"])
	battle.draw_pile = [&"wall", &"wall", &"wall"] as Array[StringName]
	battle.play(0)
	check_eq(battle.energy, 4, "it cost nothing and gave one")
	check_eq(battle.hand, [&"hit", &"wall", &"wall"] as Array[StringName])
	check_eq(battle.exhausted, [&"think"] as Array[StringName])
	check(battle.discard_pile.is_empty(), "it is out of the fight, not in the discards")


func test_a_draw_past_the_most_that_can_be_held_is_lost_to_the_discards() -> void:
	var battle := _battle(["think", "hit", "hit", "hit"], ["king"])
	battle.draw_pile = [&"wall", &"sweep"] as Array[StringName]
	battle.play(0)
	check_eq(battle.hand.size(), 4, "three held and room for one")
	check_eq(battle.hand.back(), &"sweep")
	check_eq(battle.discard_pile, [&"wall"] as Array[StringName])


func test_nothing_is_drawn_when_there_is_nothing_left() -> void:
	var battle := _battle(["think"], ["king"])
	battle.play(0)
	check(battle.hand.is_empty())
	battle.end_turn()
	check(battle.hand.is_empty(), "the one card is out of the fight")
