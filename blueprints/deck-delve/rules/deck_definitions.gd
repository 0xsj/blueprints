class_name DeckDefinitions
extends RefCounted
## The game's content: the player, the cards, the enemies and what they
## do, the encounters and the stages of a run, checked on the way in. The
## contract is contracts/behavior/deck-delve.md.

## What a card can do: hurt an enemy, or all of them; give the player
## block; draw cards; give energy; and leave an enemy weak, so that it
## hurts less, or exposed, so that it is hurt more.
const CARD_EFFECTS: Array[String] = ["damage", "block", "draw", "energy", "weak", "expose"]
## What an enemy can do on its turn.
const ENEMY_MOVES: Array[String] = ["attack", "block", "weaken", "expose"]
## A card is in the deck a run begins with, or is offered after a fight,
## rare ones less often.
const RARITIES: Array[String] = ["starter", "common", "rare"]
## What a stage of a run is.
const STAGES: Array[String] = ["fight", "elite", "rest", "boss"]
const MAX_DECK := 60
const MAX_STAGES := 40
const MAX_ENEMIES := 3

var player_health: int = 70
## Energy each turn, and cards drawn at the start of one.
var player_energy: int = 3
var hand_size: int = 5
## No more cards than this are ever held; a draw past it is lost.
var most_in_hand: int = 8
## The share of the most health a rest gives back.
var rest_heal: float = 0.35
## How many cards are offered after a fight, and how often one of them is
## rare, from 0 to 1.
var reward_offers: int = 3
var rare_chance: float = 0.2
## Enemies have this much more health, and hit this much harder, for
## every stage of the run already behind.
var grow_a_stage: float = 0.05
## What a weak attacker's damage is multiplied by, and what an exposed
## target's is.
var weak_factor: float = 0.75
var exposed_factor: float = 1.5

var card_ids: Array[StringName] = []
var enemy_ids: Array[StringName] = []
## The cards a run begins with, one id for each.
var starter_deck: Array[StringName] = []
## What each stage of a run is, in order: one of STAGES.
var stages: Array[StringName] = []
## Each encounter is a dictionary with: id (StringName), tier
## (StringName: fight, elite or boss) and enemies (an Array[StringName]).
var encounters: Array[Dictionary] = []

var _cards: Dictionary = {}
var _enemies: Dictionary = {}


static func load_file(path: String) -> Outcome:
	var loaded := DefinitionReader.load_json(path)
	if loaded.is_failure():
		return loaded
	return from_dictionary(loaded.value())


## Returns the definitions, or a failure whose details list every problem found.
static func from_dictionary(data: Variant) -> Outcome:
	if not (data is Dictionary):
		return Outcome.failure(DefinitionReader.INVALID, "Definitions must be an object.")
	var definitions := DeckDefinitions.new()
	var reader := DefinitionReader.new()
	definitions._read(data, reader)
	return reader.outcome(definitions)


## The card with this id, or an empty dictionary. A card has: id
## (StringName), name and description (String), cost (int), rarity
## (StringName), attack (bool, true when it hurts anything, which is what
## needs an enemy to aim at), exhaust (bool, gone for the rest of the
## fight once played) and effects, an Array of dictionaries with do
## (StringName, one of CARD_EFFECTS), amount (int), times (int, for
## damage) and all (bool, for damage, weak and expose: every enemy).
func card(id: StringName) -> Dictionary:
	return _cards.get(id, {})


## The enemy with this id, or an empty dictionary. An enemy has: id
## (StringName), name (String), health (int), size (float), color (Color)
## and moves, an Array it goes through in order and round again, each a
## dictionary with do (StringName, one of ENEMY_MOVES), amount (int) and
## times (int, for an attack).
func enemy(id: StringName) -> Dictionary:
	return _enemies.get(id, {})


## Every card of a rarity, in file order.
func cards_of(rarity: StringName) -> Array[StringName]:
	var found: Array[StringName] = []
	for id in card_ids:
		if _cards[id]["rarity"] == rarity:
			found.append(id)
	return found


## Every encounter of a tier, in file order.
func encounters_of(tier: StringName) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for encounter in encounters:
		if encounter["tier"] == tier:
			found.append(encounter)
	return found


func _read(data: Dictionary, reader: DefinitionReader) -> void:
	var player := reader.object(data, "player", "definitions", false)
	player_health = reader.whole(player, "health", "player", 1, 9999, player_health, false)
	player_energy = reader.whole(player, "energy", "player", 1, 20, player_energy, false)
	hand_size = reader.whole(player, "hand", "player", 1, 12, hand_size, false)
	most_in_hand = reader.whole(player, "most_in_hand", "player", 1, 12, most_in_hand, false)
	if most_in_hand < hand_size:
		reader.problem("player", "most_in_hand must not be less than hand")
	var run := reader.object(data, "run", "definitions", false)
	rest_heal = reader.number(run, "rest_heal", "run", 0.0, 1.0, rest_heal, false)
	reward_offers = reader.whole(run, "reward_offers", "run", 1, 4, reward_offers, false)
	rare_chance = reader.number(run, "rare_chance", "run", 0.0, 1.0, rare_chance, false)
	grow_a_stage = reader.number(run, "grow_a_stage", "run", 0.0, 2.0, grow_a_stage, false)
	weak_factor = reader.number(run, "weak_factor", "run", 0.0, 1.0, weak_factor, false)
	exposed_factor = reader.number(run, "exposed_factor", "run", 1.0, 5.0, exposed_factor, false)

	var listed := reader.list(data, "cards", "definitions")
	for index in listed.size():
		var where := "cards[%d]" % index
		_read_card(reader.entry(listed[index], where), where, reader)
	listed = reader.list(data, "enemies", "definitions")
	for index in listed.size():
		var where := "enemies[%d]" % index
		_read_enemy(reader.entry(listed[index], where), where, reader)
	listed = reader.list(data, "encounters", "definitions")
	for index in listed.size():
		var where := "encounters[%d]" % index
		_read_encounter(reader.entry(listed[index], where), where, reader)

	listed = reader.list(data, "starter_deck", "definitions")
	if listed.size() > MAX_DECK:
		reader.problem("definitions", "starter_deck must hold at most %d" % MAX_DECK)
		listed = []
	for named: Variant in listed:
		if not (named is String) or not _cards.has(StringName(named)):
			reader.problem("starter_deck", "unknown card '%s'" % str(named))
			continue
		starter_deck.append(StringName(named))
	listed = reader.list(data, "stages", "definitions")
	if listed.size() > MAX_STAGES:
		reader.problem("definitions", "stages must hold at most %d" % MAX_STAGES)
		listed = []
	for named: Variant in listed:
		if not (named is String) or not STAGES.has(named):
			reader.problem("stages", "unknown stage '%s'" % str(named))
			continue
		stages.append(StringName(named))
		if named != "rest" and encounters_of(StringName(named)).is_empty():
			reader.problem("stages", "there is no encounter for a '%s' stage" % named)
	if cards_of(&"common").is_empty():
		reader.problem("cards", "at least one card must be common, to be offered after a fight")


func _read_card(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if _cards.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var effects: Array[Dictionary] = []
	var attack := false
	var listed := reader.list(source, "effects", where)
	for index in listed.size():
		var spot := "%s.effects[%d]" % [where, index]
		var effect := reader.entry(listed[index], spot)
		if effect.is_empty():
			continue
		var does := StringName(reader.choice(effect, "do", spot, CARD_EFFECTS, CARD_EFFECTS[0]))
		attack = attack or does == &"damage" or does == &"weak" or does == &"expose"
		(
			effects
			. append(
				{
					"do": does,
					"amount": reader.whole(effect, "amount", spot, 1, 999, 1),
					"times": reader.whole(effect, "times", spot, 1, 20, 1, false),
					"all": reader.flag(effect, "all", spot, false),
				}
			)
		)
	_cards[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"description": reader.text(source, "description", where),
		"cost": reader.whole(source, "cost", where, 0, 9, 1),
		"rarity": StringName(reader.choice(source, "rarity", where, RARITIES, "common", false)),
		"attack": attack,
		"exhaust": reader.flag(source, "exhaust", where, false),
		"effects": effects,
	}
	card_ids.append(id)


func _read_enemy(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var id := StringName(reader.text(source, "id", where))
	if _enemies.has(id):
		reader.problem(where, "duplicate id '%s'" % id)
		return
	var moves: Array[Dictionary] = []
	var listed := reader.list(source, "moves", where)
	for index in listed.size():
		var spot := "%s.moves[%d]" % [where, index]
		var move := reader.entry(listed[index], spot)
		if move.is_empty():
			continue
		(
			moves
			. append(
				{
					"do": StringName(reader.choice(move, "do", spot, ENEMY_MOVES, ENEMY_MOVES[0])),
					"amount": reader.whole(move, "amount", spot, 1, 999, 1),
					"times": reader.whole(move, "times", spot, 1, 20, 1, false),
				}
			)
		)
	_enemies[id] = {
		"id": id,
		"name": reader.text(source, "name", where),
		"health": reader.whole(source, "health", where, 1, 99999, 10),
		"size": reader.number(source, "size", where, 0.2, 3.0, 1.0, false),
		"color": reader.color(source, "color", where, Color.WHITE),
		"moves": moves,
	}
	enemy_ids.append(id)


func _read_encounter(source: Dictionary, where: String, reader: DefinitionReader) -> void:
	if source.is_empty():
		return
	var enemies: Array[StringName] = []
	var listed := reader.list(source, "enemies", where)
	if listed.size() > MAX_ENEMIES:
		reader.problem(where, "an encounter holds at most %d enemies" % MAX_ENEMIES)
		return
	for named: Variant in listed:
		if not (named is String) or not _enemies.has(StringName(named)):
			reader.problem(where, "unknown enemy '%s'" % str(named))
			continue
		enemies.append(StringName(named))
	var tiers: Array[String] = ["fight", "elite", "boss"]
	(
		encounters
		. append(
			{
				"id": StringName(reader.text(source, "id", where)),
				"tier": StringName(reader.choice(source, "tier", where, tiers, "fight", false)),
				"enemies": enemies,
			}
		)
	)
