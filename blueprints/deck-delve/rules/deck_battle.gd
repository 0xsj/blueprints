class_name DeckBattle
extends RefCounted
## One fight: the player's cards against one to three enemies, turn by
## turn. Each enemy shows what it will do next, the player spends energy
## on cards from their hand, and ending the turn lets the enemies act. Its
## only chances are the shuffles, which come from the shuffler it is
## given. The contract is contracts/behavior/deck-delve.md.

var content: DeckDefinitions
var health := 0
var max_health := 0
var block := 0
var energy := 0
var turn := 0
## Turns the player stays weak, hurting less, and exposed, hurt more.
var weak := 0
var exposed := 0
## The enemy the player's aimed cards go at: its place in [member enemies].
var target := 0
var is_won := false
var is_lost := false
## Card ids: what is still to be drawn, top last; what is held; what has
## been played or dropped this time through the deck; and what is gone
## until the fight is over.
var draw_pile: Array[StringName] = []
var hand: Array[StringName] = []
var discard_pile: Array[StringName] = []
var exhausted: Array[StringName] = []
## Each enemy is a dictionary with: kind (StringName), health and full
## (int), block, weak and exposed (int), next (int, which of its moves is
## coming) and strength (float, what its hits are multiplied by).
var enemies: Array[Dictionary] = []
var events := EventLog.new(200)

var _rng: SeededRng


## A fight of this deck against these enemies. [param tougher] is what the
## enemies' health and hits are multiplied by. The first turn is begun.
static func create(
	definitions: DeckDefinitions,
	deck: Array[StringName],
	enemy_kinds: Array[StringName],
	now_health: int,
	most_health: int,
	shuffler: SeededRng,
	tougher: float = 1.0
) -> DeckBattle:
	var battle := DeckBattle.new()
	battle.content = definitions
	battle._rng = shuffler
	battle.health = now_health
	battle.max_health = most_health
	battle.draw_pile = deck.duplicate()
	shuffler.shuffle(battle.draw_pile)
	for kind in enemy_kinds:
		var full := int(round(definitions.enemy(kind)["health"] * tougher))
		(
			battle
			. enemies
			. append(
				{
					"kind": kind,
					"health": full,
					"full": full,
					"block": 0,
					"weak": 0,
					"exposed": 0,
					"next": 0,
					"strength": tougher,
				}
			)
		)
	battle._begin_turn()
	return battle


func is_over() -> bool:
	return is_won or is_lost


## What an enemy will do on its turn: do (StringName), amount (int, for
## an attack what each hit would take off the player as things stand) and
## times (int). Empty for an enemy that is no more or not there.
func intent(index: int) -> Dictionary:
	if index < 0 or index >= enemies.size() or enemies[index]["health"] <= 0:
		return {}
	var enemy := enemies[index]
	var moves: Array = content.enemy(enemy["kind"])["moves"]
	var move: Dictionary = moves[enemy["next"] % moves.size()]
	var amount: int = move["amount"]
	if move["do"] == &"attack":
		amount = _hit(amount * enemy["strength"], enemy["weak"] > 0, exposed > 0)
	return {"do": move["do"], "amount": amount, "times": move["times"]}


## How much the enemies' attacks would take off the player's health this
## turn as things stand, block counted.
func incoming() -> int:
	var total := 0
	for index in enemies.size():
		var coming := intent(index)
		if not coming.is_empty() and coming["do"] == &"attack":
			total += int(coming["amount"]) * int(coming["times"])
	return maxi(total - block, 0)


## What a card's damage would take off an enemy as things stand, a hit.
func damage_to(index: int, amount: int) -> int:
	if index < 0 or index >= enemies.size():
		return 0
	return _hit(amount, weak > 0, enemies[index]["exposed"] > 0)


## Whether the card at this place in the hand can be played now.
func can_play(hand_index: int) -> bool:
	if is_over() or hand_index < 0 or hand_index >= hand.size():
		return false
	return int(content.card(hand[hand_index])["cost"]) <= energy


## Aims at an enemy. Fails with [code]bad_target[/code] for one that is
## no more or not there.
func aim(index: int) -> Outcome:
	if index < 0 or index >= enemies.size() or enemies[index]["health"] <= 0:
		return Outcome.failure(&"bad_target", "There is nobody there to aim at.")
	target = index
	return Outcome.success()


## Plays the card at this place in the hand, at the enemy aimed at. Fails
## with [code]over[/code], [code]no_card[/code] or
## [code]cannot_afford[/code].
func play(hand_index: int) -> Outcome:
	if is_over():
		return Outcome.failure(&"over", "The fight is over.")
	if hand_index < 0 or hand_index >= hand.size():
		return Outcome.failure(&"no_card", "There is no such card in the hand.")
	var id := hand[hand_index]
	var described := content.card(id)
	if int(described["cost"]) > energy:
		return Outcome.failure(&"cannot_afford", "Not enough energy.")
	energy -= described["cost"]
	hand.remove_at(hand_index)
	events.add({"kind": &"played", "card": id, "target": target})
	for effect: Dictionary in described["effects"]:
		_apply(effect)
		if is_over():
			break
	if described["exhaust"]:
		exhausted.append(id)
	else:
		discard_pile.append(id)
	return Outcome.success(id)


## Ends the player's turn: what is left of the hand is dropped, every
## enemy does what it showed, and a new turn begins. Fails with
## [code]over[/code].
func end_turn() -> Outcome:
	if is_over():
		return Outcome.failure(&"over", "The fight is over.")
	discard_pile.append_array(hand)
	hand.clear()
	for index in enemies.size():
		if enemies[index]["health"] > 0:
			_act(index)
		if is_lost:
			return Outcome.success()
	weak = maxi(weak - 1, 0)
	exposed = maxi(exposed - 1, 0)
	for enemy in enemies:
		enemy["weak"] = maxi(enemy["weak"] - 1, 0)
		enemy["exposed"] = maxi(enemy["exposed"] - 1, 0)
	_begin_turn()
	return Outcome.success()


func _begin_turn() -> void:
	turn += 1
	block = 0
	energy = content.player_energy
	_draw(content.hand_size)
	events.add({"kind": &"turn_started", "turn": turn})


func _draw(count: int) -> void:
	for index in count:
		if draw_pile.is_empty():
			if discard_pile.is_empty():
				return
			draw_pile = discard_pile
			discard_pile = []
			_rng.shuffle(draw_pile)
		var drawn: StringName = draw_pile.pop_back()
		if hand.size() < content.most_in_hand:
			hand.append(drawn)
		else:
			discard_pile.append(drawn)


## A hit as it lands: less from a weak attacker, more on an exposed
## target, rounded down.
func _hit(amount: float, attacker_weak: bool, target_exposed: bool) -> int:
	var landed := amount
	if attacker_weak:
		landed *= content.weak_factor
	if target_exposed:
		landed *= content.exposed_factor
	return int(floor(landed + 0.0001))


func _apply(effect: Dictionary) -> void:
	var amount: int = effect["amount"]
	match effect["do"]:
		&"block":
			block += amount
			events.add({"kind": &"blocked", "amount": amount})
		&"draw":
			_draw(amount)
		&"energy":
			energy += amount
		&"damage":
			for time in int(effect["times"]):
				for index in _aimed(effect["all"]):
					_hurt_enemy(index, damage_to(index, amount))
		&"weak":
			for index in _aimed(effect["all"]):
				enemies[index]["weak"] += amount
		&"expose":
			for index in _aimed(effect["all"]):
				enemies[index]["exposed"] += amount


## The enemies an effect lands on: all that stand, or the one aimed at.
func _aimed(everyone: bool) -> Array[int]:
	var found: Array[int] = []
	if not everyone:
		if target >= 0 and target < enemies.size() and enemies[target]["health"] > 0:
			found.append(target)
		return found
	for index in enemies.size():
		if enemies[index]["health"] > 0:
			found.append(index)
	return found


func _hurt_enemy(index: int, amount: int) -> void:
	var enemy := enemies[index]
	if enemy["health"] <= 0:
		return
	var stopped := mini(enemy["block"], amount)
	enemy["block"] -= stopped
	enemy["health"] = maxi(enemy["health"] - (amount - stopped), 0)
	events.add({"kind": &"enemy_hurt", "enemy": index, "amount": amount - stopped})
	if enemy["health"] > 0:
		return
	events.add({"kind": &"enemy_fell", "enemy": index})
	# Aim moves on to whoever still stands.
	for other in enemies.size():
		if enemies[other]["health"] > 0:
			target = other
			return
	is_won = true
	events.add({"kind": &"won", "turn": turn})


## One enemy's turn: its block from last time is gone, it does what it
## showed, and its next move comes up.
func _act(index: int) -> void:
	var enemy := enemies[index]
	var coming := intent(index)
	enemy["block"] = 0
	enemy["next"] += 1
	events.add({"kind": &"enemy_acted", "enemy": index, "do": coming["do"]})
	match coming["do"]:
		&"block":
			enemy["block"] = coming["amount"]
		&"weaken":
			weak += coming["amount"]
		&"expose":
			exposed += coming["amount"]
		&"attack":
			for time in int(coming["times"]):
				var amount: int = coming["amount"]
				var stopped := mini(block, amount)
				block -= stopped
				health = maxi(health - (amount - stopped), 0)
				events.add({"kind": &"hurt", "amount": amount - stopped, "enemy": index})
				if health <= 0:
					is_lost = true
					events.add({"kind": &"lost", "turn": turn})
					return
