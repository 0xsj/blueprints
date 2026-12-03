class_name DeckRun
extends RefCounted
## One run: the deck, the health carried from fight to fight, and the
## stages still ahead. A stage is a fight, a harder fight, a rest, or the
## last fight of all. Everything it leaves to chance comes from its seed,
## so the same seed played the same way goes the same way. The contract
## is contracts/behavior/deck-delve.md.

## What the run is waiting for: the fight to be played, a card to be
## taken after one, a rest to be used, or nothing, being over.
enum State { BATTLE, REWARD, REST, WON, LOST }

## A deck is never cut below this by forgetting cards.
const LEAST_DECK := 5

var content: DeckDefinitions
var run_seed := 0
## Which stage the run is at, counted from 0.
var stage := 0
var health := 0
var max_health := 0
var deck: Array[StringName] = []
var state := State.BATTLE
var fights_won := 0
## The fight in progress, while there is one.
var battle: DeckBattle
## The cards on offer after a fight won.
var offers: Array[StringName] = []
var events := EventLog.new()

var _rng: SeededRng
## The run as it stood on coming to the stage it is at, for saving.
var _checkpoint: Dictionary = {}


## A run from this seed, at its first stage.
static func create(definitions: DeckDefinitions, seed_value: int) -> DeckRun:
	var run := DeckRun.new()
	run.content = definitions
	run.run_seed = seed_value
	run._rng = SeededRng.new(seed_value)
	run.max_health = definitions.player_health
	run.health = run.max_health
	run.deck = definitions.starter_deck.duplicate()
	run._enter()
	return run


func is_over() -> bool:
	return state == State.WON or state == State.LOST


func stage_count() -> int:
	return content.stages.size()


## What the stage the run is at is: fight, elite, rest or boss.
func stage_kind() -> StringName:
	return content.stages[mini(stage, content.stages.size() - 1)]


## Takes in a fight that has ended: lost, the run is over; won, the
## health left is kept, and either cards are put on offer or, after the
## last stage, the run is won. Does nothing while the fight goes on.
func settle() -> void:
	if state != State.BATTLE or battle == null or not battle.is_over():
		return
	health = battle.health
	if battle.is_lost:
		state = State.LOST
		events.add({"kind": &"run_lost", "stage": stage})
		return
	fights_won += 1
	if stage >= content.stages.size() - 1:
		state = State.WON
		events.add({"kind": &"run_won", "health": health})
		return
	offers = _pick_offers()
	state = State.REWARD
	events.add({"kind": &"offered", "cards": offers.duplicate()})


## Takes one of the cards on offer into the deck, or none of them for an
## index of -1, and goes on to the next stage. Fails with
## [code]no_offer[/code] when nothing is on offer and
## [code]bad_choice[/code] for any other index.
func take(index: int) -> Outcome:
	if state != State.REWARD:
		return Outcome.failure(&"no_offer", "There is nothing on offer.")
	if index < -1 or index >= offers.size():
		return Outcome.failure(&"bad_choice", "That is not on offer.")
	if index >= 0:
		deck.append(offers[index])
		events.add({"kind": &"card_taken", "card": offers[index]})
	offers = []
	_advance()
	return Outcome.success()


## How much health a rest would give back now.
func rest_amount() -> int:
	return mini(int(round(max_health * content.rest_heal)), max_health - health)


## Uses a rest stage to get health back, and goes on. Fails with
## [code]not_resting[/code] anywhere else.
func rest() -> Outcome:
	if state != State.REST:
		return Outcome.failure(&"not_resting", "This is not a place to rest.")
	var back := rest_amount()
	health += back
	events.add({"kind": &"rested", "health": back})
	_advance()
	return Outcome.success(back)


## Whether a rest could be used to forget a card: not from a deck already
## at its smallest.
func can_forget() -> bool:
	return state == State.REST and deck.size() > LEAST_DECK


## Uses a rest stage to take the card at this place out of the deck for
## good, and goes on. Fails with [code]not_resting[/code],
## [code]deck_too_small[/code] or [code]no_card[/code].
func forget(deck_index: int) -> Outcome:
	if state != State.REST:
		return Outcome.failure(&"not_resting", "This is not a place to rest.")
	if deck.size() <= LEAST_DECK:
		return Outcome.failure(&"deck_too_small", "The deck cannot get any smaller.")
	if deck_index < 0 or deck_index >= deck.size():
		return Outcome.failure(&"no_card", "There is no such card in the deck.")
	var gone := deck[deck_index]
	deck.remove_at(deck_index)
	events.add({"kind": &"card_forgotten", "card": gone})
	_advance()
	return Outcome.success(gone)


## The run as JSON values, for saving: as it stood on coming to the stage
## it is at, so that a run taken up again begins that stage afresh.
func to_dictionary() -> Dictionary:
	return _checkpoint.duplicate(true)


## Rebuilds a run from [method to_dictionary] output, at the start of the
## stage it was saved at. Anything that does not fit the given content is
## refused with [code]save_incompatible[/code] and every problem listed.
static func restore(definitions: DeckDefinitions, data: Dictionary) -> Outcome:
	var reader := DefinitionReader.new()
	var run := DeckRun.new()
	run.content = definitions
	run.run_seed = reader.whole(data, "seed", "save", -2147483648, 2147483647, 0)
	run.stage = reader.whole(data, "stage", "save", 0, maxi(definitions.stages.size() - 1, 0), 0)
	run.max_health = reader.whole(data, "max_health", "save", 1, 99999, 1)
	run.health = reader.whole(data, "health", "save", 1, run.max_health, 1)
	run.fights_won = reader.whole(data, "fights_won", "save", 0, DeckDefinitions.MAX_STAGES, 0)
	var cards := reader.list(data, "deck", "save")
	if cards.size() > DeckDefinitions.MAX_DECK + DeckDefinitions.MAX_STAGES:
		reader.problem("save", "the deck is too big")
		cards = []
	for named: Variant in cards:
		if not (named is String) or definitions.card(StringName(named)).is_empty():
			reader.problem("save.deck", "unknown card '%s'" % str(named))
			continue
		run.deck.append(StringName(named))
	run._rng = SeededRng.new(run.run_seed)
	var chances := reader.object(data, "rng", "save")
	if not reader.has_problems() and not run._rng.restore(chances):
		reader.problem("save", "rng is not a state this game made")
	if reader.has_problems():
		return Outcome.failure(
			&"save_incompatible",
			"The saved run cannot be continued.",
			{"problems": Array(reader.problems())}
		)
	run._enter()
	return Outcome.success(run)


func _advance() -> void:
	stage += 1
	_enter()


## Comes to the stage the run is at: notes how things stand, for saving,
## and begins its fight or its rest.
func _enter() -> void:
	var cards: Array = []
	for id in deck:
		cards.append(String(id))
	_checkpoint = {
		"seed": run_seed,
		"stage": stage,
		"health": health,
		"max_health": max_health,
		"fights_won": fights_won,
		"deck": cards,
		"rng": _rng.snapshot(),
	}
	battle = null
	var kind := stage_kind()
	events.add({"kind": &"stage_entered", "stage": stage, "what": kind})
	if kind == &"rest":
		state = State.REST
		return
	var choices := content.encounters_of(kind)
	var encounter: Dictionary = choices[_rng.range_int(0, choices.size() - 1)]
	var tougher := 1.0 + content.grow_a_stage * stage
	battle = DeckBattle.create(
		content, deck, encounter["enemies"], health, max_health, _rng, tougher
	)
	state = State.BATTLE


## Up to the content's number of different cards, each rare as often as
## the content says and otherwise common.
func _pick_offers() -> Array[StringName]:
	var common := content.cards_of(&"common")
	var rare := content.cards_of(&"rare")
	var picked: Array[StringName] = []
	for attempt in 40:
		if picked.size() >= content.reward_offers:
			break
		var pool := common
		if not rare.is_empty() and _rng.chance(content.rare_chance):
			pool = rare
		var id := pool[_rng.range_int(0, pool.size() - 1)]
		if not picked.has(id):
			picked.append(id)
	return picked
