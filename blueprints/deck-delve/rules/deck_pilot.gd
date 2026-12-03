class_name DeckPilot
extends RefCounted
## Plays a run by a plain plan, for tests, captures and `make balance`: in
## a fight it finishes an enemy when it can, blocks what is coming when it
## cannot, and otherwise hurts whoever is weakest; after a fight it takes
## the rarest card on offer; at a rest it heals when hurt and otherwise
## forgets a starter card. It is no expert; it shows a run can be won, and
## how often.

## Below this share of its health it rests rather than forget a card.
const _REST_BELOW := 0.65
## It stops adding cards once the deck is this big.
const _DECK_ENOUGH := 22


## Plays [param run] until it is over or [param most_actions] have been
## taken, which a run needs a few hundred of.
func play(run: DeckRun, most_actions: int = 4000) -> void:
	for action in most_actions:
		if run.is_over():
			return
		act(run)


## Does one thing: plays a card, ends a turn, or uses what a stage offers.
func act(run: DeckRun) -> void:
	match run.state:
		DeckRun.State.BATTLE:
			if run.battle.is_over():
				run.settle()
			else:
				_fight(run.battle)
		DeckRun.State.REWARD:
			run.take(pick(run))
		DeckRun.State.REST:
			var spare := _spare(run)
			if run.health < run.max_health * _REST_BELOW or spare < 0:
				run.rest()
			else:
				run.forget(spare)


## Which card on offer it takes: a rare one if there is one, else the
## first, and none once the deck is big enough.
func pick(run: DeckRun) -> int:
	if run.deck.size() >= _DECK_ENOUGH:
		return -1
	for index in run.offers.size():
		if run.content.card(run.offers[index])["rarity"] == &"rare":
			return index
	return 0 if not run.offers.is_empty() else -1


## Which card in hand it would play now, or -1 to end the turn.
func choose(battle: DeckBattle) -> int:
	var best := -1
	var best_score := 0.0
	for index in battle.hand.size():
		if not battle.can_play(index):
			continue
		var score := _worth(battle, battle.content.card(battle.hand[index]))
		if score > best_score:
			best_score = score
			best = index
	return best


func _fight(battle: DeckBattle) -> void:
	battle.aim(_target(battle))
	var card := choose(battle)
	if card < 0:
		battle.end_turn()
	else:
		battle.play(card)


## The enemy it goes for: the one with least health left.
func _target(battle: DeckBattle) -> int:
	var best := battle.target
	var least := 1 << 30
	for index in battle.enemies.size():
		var left: int = battle.enemies[index]["health"] + battle.enemies[index]["block"]
		if battle.enemies[index]["health"] > 0 and left < least:
			least = left
			best = index
	return best


## What playing a card now is worth to it.
func _worth(battle: DeckBattle, card: Dictionary) -> float:
	var target := battle.enemies[battle.target]
	var need := battle.incoming()
	var score := 0.0
	for effect: Dictionary in card["effects"]:
		var amount: int = effect["amount"]
		match effect["do"]:
			&"damage":
				var landed := battle.damage_to(battle.target, amount) * int(effect["times"])
				var standing := 0
				for enemy in battle.enemies:
					standing += 1 if enemy["health"] > 0 else 0
				score += landed * (standing if effect["all"] else 1)
				if landed >= int(target["health"]) + int(target["block"]):
					score += 30.0
			&"block":
				score += minf(amount, need) * 1.6
			&"draw":
				score += amount * 4.0
			&"energy":
				score += amount * 6.0
			&"weak":
				score += amount * (3.0 if need > 0 else 1.0)
			&"expose":
				score += amount * 2.5
	return score - float(card["cost"]) * 0.5


## A starter card it could do without, as a place in the deck, or -1.
func _spare(run: DeckRun) -> int:
	if not run.can_forget() or run.deck.size() <= 8:
		return -1
	for index in run.deck.size():
		if run.content.card(run.deck[index])["rarity"] == &"starter":
			return index
	return -1
