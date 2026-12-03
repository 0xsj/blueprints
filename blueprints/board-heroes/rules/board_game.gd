class_name BoardGame
extends RefCounted
## One game on a loop of spaces. Players take turns to roll, move and buy,
## upgrade or pay rent, and each plays a hero whose standing bonus and power
## bend those rules. The game holds no nodes and takes no time: the scene
## calls one action at a time. The contract is
## contracts/behavior/board-heroes.md.

enum Phase { ROLL, DECIDE, OVER }

const PHASE_NAMES: Array[String] = ["roll", "decide", "over"]
const MIN_PLAYERS := 2
const MAX_PLAYERS := 4
const NO_ONE := -1
const MAX_FEED := 60

## Numbers a hero, a power or an event can change for one player, with the
## range each may take. All start at the value in STAT_BASES except
## lap_bonus, which starts at the rules' lap bonus.
const STAT_RANGES := {
	&"lap_bonus": Vector2(0.0, 100000.0),
	&"rent_income": Vector2(0.0, 10.0),
	&"rent_paid": Vector2(0.0, 10.0),
	&"buy_cost": Vector2(0.0, 10.0),
	&"upgrade_cost": Vector2(0.0, 10.0),
	&"move_bonus": Vector2(-12.0, 12.0),
}
const STAT_BASES := {
	&"rent_income": 1.0,
	&"rent_paid": 1.0,
	&"buy_cost": 1.0,
	&"upgrade_cost": 1.0,
	&"move_bonus": 0.0,
}

const _MAX_TURNS := 1000000
const _MAX_LAPS := 100000

var definitions: BoardDefinitions:
	get:
		return _definitions

var phase: Phase:
	get:
		return _phase

## The round being played, starting at 1.
var round_number: int:
	get:
		return _round

## The index of the player whose turn it is.
var current: int:
	get:
		return _current

var run_seed: int:
	get:
		return _run_seed

## The dice of the most recent roll; empty before the first.
var last_roll: Array[int]:
	get:
		return _last_roll.duplicate()

## How many turns have ended.
var turn: int:
	get:
		return _turns

## How many entries have been added to the feed since this object was made.
## The feed keeps only the most recent, so the scene compares this before
## and after an action to know how many of them are new.
var reported: int:
	get:
		return _feed.total

var _definitions: BoardDefinitions
var _rng: SeededRng
var _run_seed := 0
var _phase: Phase = Phase.ROLL
var _round := 1
var _turns := 0
var _current := 0
var _players: Array[Dictionary] = []
var _owners := PackedInt32Array()
var _levels := PackedInt32Array()
var _last_roll: Array[int] = []
var _feed := EventLog.new(MAX_FEED)


## Starts a game. [param seats] has one dictionary per player, in turn order,
## with hero (an id), and optionally name and bot. The rules never act on
## bot; it is kept so the scene knows which seats to play itself. Fails with
## [code]invalid_seats[/code] for a wrong number of seats or an unknown hero.
static func create(content: BoardDefinitions, seed_value: int, seats: Array) -> Outcome:
	if seats.size() < MIN_PLAYERS or seats.size() > MAX_PLAYERS:
		return Outcome.failure(
			&"invalid_seats", "A game needs %d to %d players." % [MIN_PLAYERS, MAX_PLAYERS]
		)
	var game := BoardGame.new()
	game._definitions = content
	game._rng = SeededRng.new(seed_value)
	game._run_seed = seed_value
	for index in seats.size():
		var seat: Variant = seats[index]
		var hero_id := StringName(str(seat.get("hero", ""))) if seat is Dictionary else &""
		if not content.heroes.has(hero_id):
			return Outcome.failure(&"invalid_seats", "Seat %d has no known hero." % (index + 1))
		var given: Variant = seat.get("name", "")
		var shown: String = content.heroes[hero_id]["name"]
		if given is String and not given.is_empty():
			shown = given
		var player := _new_player(hero_id, shown, seat.get("bot", false) == true)
		player["cash"] = content.start_cash
		var mods: ModifierSet = player["modifiers"]
		mods.add_all(&"hero", content.heroes[hero_id]["modifiers"])
		game._players.append(player)
	game._owners.resize(content.spaces.size())
	game._owners.fill(NO_ONE)
	game._levels.resize(content.spaces.size())
	return Outcome.success(game)


func player_count() -> int:
	return _players.size()


## One player as plain values: index, hero, name, bot, cash, position, out,
## cooldown (turns until the power can be used; 0 is ready), shield, laps,
## properties (space indexes) and worth (cash plus property).
func player(index: int) -> Dictionary:
	if index < 0 or index >= _players.size():
		return {}
	var source := _players[index]
	var held: Array[int] = []
	for space_index in _owners.size():
		if _owners[space_index] == index:
			held.append(space_index)
	return {
		"index": index,
		"hero": source["hero"],
		"name": source["name"],
		"bot": source["bot"],
		"cash": source["cash"],
		"position": source["position"],
		"out": source["out"],
		"cooldown": source["cooldown"],
		"shield": source["shield"],
		"laps": source["laps"],
		"properties": held,
		"worth": _worth(index),
	}


## One space as plain values: its definition plus index and, for a property,
## owner (NO_ONE when the bank holds it), level, rent as it stands now, and
## complete, whether its owner holds the whole district.
func space(index: int) -> Dictionary:
	if index < 0 or index >= _definitions.spaces.size():
		return {}
	var described := _definitions.spaces[index].duplicate()
	described["index"] = index
	if _is_property(index):
		var holder := _owners[index]
		described["owner"] = holder
		described["level"] = _levels[index]
		described["rent_now"] = rent(index)
		described["complete"] = (
			holder != NO_ONE and _district_complete(described["district"], holder)
		)
	return described


## What a player's number is worth now, with every bonus applied.
func stat(player_index: int, name: StringName) -> float:
	if player_index < 0 or player_index >= _players.size() or not STAT_RANGES.has(name):
		return 0.0
	var mods: ModifierSet = _players[player_index]["modifiers"]
	return mods.value_of(name, _base(name))


## What a player would pay to buy a property.
func buy_cost(player_index: int, space_index: int) -> int:
	if not _is_property(space_index):
		return 0
	var price: int = _definitions.spaces[space_index]["price"]
	return maxi(roundi(price * stat(player_index, &"buy_cost")), 0)


## What a player would pay to raise a property one level.
func upgrade_cost(player_index: int, space_index: int) -> int:
	if not _is_property(space_index):
		return 0
	var price: int = _definitions.spaces[space_index]["price"]
	var rate := _definitions.upgrade_cost_rate * stat(player_index, &"upgrade_cost")
	return maxi(roundi(price * rate), 0)


## The rent on a property: base rent, raised by its level, by a complete
## district and by its owner's bonus. With [param payer] given, that player's
## own bonus is applied too.
func rent(space_index: int, payer: int = NO_ONE) -> int:
	if not _is_property(space_index):
		return 0
	var definition := _definitions.spaces[space_index]
	var amount: float = definition["rent"]
	amount *= 1.0 + _levels[space_index] * _definitions.upgrade_rent_step
	var holder := _owners[space_index]
	if holder != NO_ONE:
		if _district_complete(definition["district"], holder):
			amount *= _definitions.district_bonus
		amount *= stat(holder, &"rent_income")
	if payer >= 0 and payer < _players.size():
		amount *= stat(payer, &"rent_paid")
	return maxi(roundi(amount), 0)


## The choice the current player is being offered, or an empty dictionary:
## kind (&"buy" or &"upgrade"), space and cost.
func pending() -> Dictionary:
	if _phase != Phase.DECIDE:
		return {}
	return _offer(_current)


## The winner's index once the game is over, otherwise NO_ONE. The winner is
## the player still in with the highest worth; the earlier seat wins a tie.
func winner() -> int:
	if _phase != Phase.OVER:
		return NO_ONE
	var order := standings()
	return order[0] if not order.is_empty() else NO_ONE


## Player indexes from first place to last: players still in by worth, then
## players who are out.
func standings() -> Array[int]:
	var order: Array[int] = []
	for index in _players.size():
		order.append(index)
	order.sort_custom(
		func(a: int, b: int) -> bool:
			var a_out: bool = _players[a]["out"]
			var b_out: bool = _players[b]["out"]
			if a_out != b_out:
				return b_out
			var a_worth := _worth(a)
			var b_worth := _worth(b)
			return a_worth > b_worth if a_worth != b_worth else a < b
	)
	return order


## The most recent happenings, oldest first. Each has kind, text, player and
## space (NO_ONE when it is about no particular one), and turn.
func feed() -> Array[Dictionary]:
	return _feed.recent()


## What has been reported since [member reported] was
## [param reported_before], oldest first, as far as the feed still holds it.
func feed_since(reported_before: int) -> Array[Dictionary]:
	return _feed.since(reported_before)


## True when the current player's power could be used now.
func power_ready() -> bool:
	return _phase == Phase.ROLL and _players[_current]["cooldown"] == 0


## Uses the current player's power. It can be used once at the start of a
## turn, before rolling, and then not again until its cooldown has passed.
## A jump takes the place of the roll.
func use_power() -> Outcome:
	if _phase != Phase.ROLL:
		return Outcome.failure(&"wrong_phase", "A power is used before rolling.")
	var actor := _players[_current]
	if actor["cooldown"] > 0:
		return Outcome.failure(
			&"not_ready", "Ready in %d turns." % actor["cooldown"], {"turns": actor["cooldown"]}
		)
	var power: Dictionary = _definitions.heroes[actor["hero"]]["power"]
	var kind: String = power["kind"]
	var used := {"kind": kind}
	match kind:
		"shield":
			if actor["shield"]:
				return Outcome.failure(&"no_effect", "You are already protected.")
			actor["shield"] = true
		"collect":
			used["collected"] = _collect(power["amount"])
		"modifiers":
			var mods: ModifierSet = actor["modifiers"]
			mods.add_all(StringName("power:%d" % _turns), power["modifiers"])
		"jump":
			var target := _next_unowned(actor["position"])
			if target == NO_ONE:
				return Outcome.failure(&"no_target", "Every property is owned.")
			used["space"] = target
	actor["cooldown"] = power["cooldown"]
	_report(
		&"power",
		"%s uses %s." % [actor["name"], power["name"]],
		_current,
		NO_ONE,
		{"subject": power["name"]}
	)
	if kind == "jump":
		var count := _definitions.spaces.size()
		_move(_current, posmod(int(used["space"]) - int(actor["position"]), count))
		_after_move()
	return Outcome.success(used)


## Rolls the dice for the current player, moves them and deals with where
## they land. The turn then ends, unless they are offered a choice. Pass
## [param forced] above zero to move that many spaces instead of rolling, for
## tests and scripted play. Succeeds with dice, steps, from and to.
func roll(forced: int = 0) -> Outcome:
	if _phase != Phase.ROLL:
		return Outcome.failure(&"wrong_phase", "It is not time to roll.")
	_last_roll.clear()
	var steps := forced
	if forced <= 0:
		steps = 0
		for die in _definitions.dice:
			var face := _rng.range_int(1, _definitions.die_sides)
			_last_roll.append(face)
			steps += face
		steps = maxi(steps + roundi(stat(_current, &"move_bonus")), 1)
	var from: int = _players[_current]["position"]
	_move(_current, steps)
	var to: int = _players[_current]["position"]
	var result := {"dice": _last_roll.duplicate(), "steps": steps, "from": from, "to": to}
	_after_move()
	return Outcome.success(result)


## Takes the offer in [method pending]: buys the property or upgrades it.
func accept() -> Outcome:
	var offer := pending()
	if offer.is_empty():
		return Outcome.failure(&"wrong_phase", "There is nothing to accept.")
	var actor := _players[_current]
	var at: int = offer["space"]
	actor["cash"] -= offer["cost"]
	var title: String = _definitions.spaces[at]["name"]
	if offer["kind"] == &"buy":
		_owners[at] = _current
		_report(&"buy", "%s buys %s." % [actor["name"], title], _current, at)
	else:
		_levels[at] += 1
		_report(&"upgrade", "%s upgrades %s." % [actor["name"], title], _current, at)
	_end_turn()
	return Outcome.success(offer)


## Turns down the offer in [method pending].
func decline() -> Outcome:
	if pending().is_empty():
		return Outcome.failure(&"wrong_phase", "There is nothing to decline.")
	_end_turn()
	return Outcome.success()


## What a simple computer player would do now: &"power", &"roll", &"accept"
## or &"decline"; empty when the game is over. It buys while that leaves it
## enough to pay the board's dearest base rent, and upgrades while that
## leaves it twice as much.
func suggest() -> StringName:
	match _phase:
		Phase.OVER:
			return &""
		Phase.DECIDE:
			var offer := pending()
			var left: int = _players[_current]["cash"] - offer["cost"]
			var needed := _reserve() / 2 if offer["kind"] == &"buy" else _reserve()
			return &"accept" if left >= needed else &"decline"
	return &"power" if _power_worth_using() else &"roll"


## Does what [method suggest] says.
func play_suggested() -> Outcome:
	match suggest():
		&"power":
			return use_power()
		&"roll":
			return roll()
		&"accept":
			return accept()
		&"decline":
			return decline()
	return Outcome.failure(&"wrong_phase", "The game is over.")


## The game as JSON values, for saving.
func to_dictionary() -> Dictionary:
	var saved_players := []
	for source in _players:
		var mods: ModifierSet = source["modifiers"]
		(
			saved_players
			. append(
				{
					"hero": String(source["hero"]),
					"name": source["name"],
					"bot": source["bot"],
					"cash": source["cash"],
					"position": source["position"],
					"out": source["out"],
					"cooldown": source["cooldown"],
					"shield": source["shield"],
					"laps": source["laps"],
					"modifiers": mods.to_array(),
				}
			)
		)
	return {
		"seed": str(_run_seed),
		"rng": _rng.snapshot(),
		"phase": PHASE_NAMES[_phase],
		"round": _round,
		"turns": _turns,
		"current": _current,
		"players": saved_players,
		"owners": Array(_owners),
		"levels": Array(_levels),
		"last_roll": _last_roll.duplicate(),
	}


## Rebuilds a game from [method to_dictionary] output. Anything that does not
## fit the given content is refused with [code]save_incompatible[/code] and
## every problem listed; nothing is repaired or guessed.
static func restore(content: BoardDefinitions, data: Dictionary) -> Outcome:
	var reader := DefinitionReader.new()
	var game := BoardGame.new()
	game._definitions = content
	game._read_save(data, reader)
	if reader.has_problems():
		return Outcome.failure(
			&"save_incompatible",
			"The saved game cannot be continued.",
			{"problems": Array(reader.problems())}
		)
	return Outcome.success(game)


static func _new_player(hero_id: StringName, shown: String, bot: bool) -> Dictionary:
	var mods := ModifierSet.new()
	for name: StringName in STAT_RANGES:
		var limits: Vector2 = STAT_RANGES[name]
		mods.set_limit(name, limits.x, limits.y)
	return {
		"hero": hero_id,
		"name": shown,
		"bot": bot,
		"cash": 0,
		"position": 0,
		"out": false,
		"cooldown": 0,
		"shield": false,
		"laps": 0,
		"modifiers": mods,
	}


func _base(name: StringName) -> float:
	if name == &"lap_bonus":
		return _definitions.lap_bonus
	return STAT_BASES.get(name, 0.0)


func _is_property(index: int) -> bool:
	if index < 0 or index >= _definitions.spaces.size():
		return false
	return _definitions.spaces[index]["kind"] == "property"


func _district_complete(district_id: StringName, holder: int) -> bool:
	for index in _definitions.district_spaces(district_id):
		if _owners[index] != holder:
			return false
	return true


## What a property counts for: its price plus what its levels cost at the
## standard rate.
func _property_worth(index: int) -> int:
	var price: int = _definitions.spaces[index]["price"]
	return price + roundi(price * _definitions.upgrade_cost_rate * _levels[index])


func _worth(player_index: int) -> int:
	var total: int = _players[player_index]["cash"]
	for index in _owners.size():
		if _owners[index] == player_index:
			total += _property_worth(index)
	return total


func _active_count() -> int:
	var count := 0
	for source in _players:
		if not source["out"]:
			count += 1
	return count


## The first property ahead of a position that nobody owns, or NO_ONE.
func _next_unowned(position: int) -> int:
	var count := _definitions.spaces.size()
	for step in range(1, count):
		var index := (position + step) % count
		if _is_property(index) and _owners[index] == NO_ONE:
			return index
	return NO_ONE


func _offer(player_index: int) -> Dictionary:
	var source := _players[player_index]
	var at: int = source["position"]
	if source["out"] or not _is_property(at):
		return {}
	var holder := _owners[at]
	var cost := -1
	var kind := &""
	if holder == NO_ONE:
		kind = &"buy"
		cost = buy_cost(player_index, at)
	elif holder == player_index and _levels[at] < _definitions.max_level:
		kind = &"upgrade"
		cost = upgrade_cost(player_index, at)
	if cost < 0 or source["cash"] < cost:
		return {}
	return {"kind": kind, "space": at, "cost": cost}


## Moves a player by a number of spaces, which may be negative. Passing or
## landing on the start while moving forward pays the lap bonus.
func _move(player_index: int, steps: int) -> void:
	var source := _players[player_index]
	var count := _definitions.spaces.size()
	var reached: int = source["position"] + steps
	source["position"] = posmod(reached, count)
	if steps > 0 and reached >= count:
		source["laps"] = mini(source["laps"] + 1, _MAX_LAPS)
		var bonus := roundi(stat(player_index, &"lap_bonus"))
		source["cash"] = mini(source["cash"] + bonus, BoardDefinitions.MAX_CASH)
		_report(
			&"lap", "%s collects %d." % [source["name"], bonus], player_index, 0, {"amount": bonus}
		)


## Deals with the space the current player has reached, then ends the turn
## unless they have a choice to make.
func _after_move() -> void:
	_land(_current, true)
	if _offer(_current).is_empty():
		_end_turn()
	else:
		_phase = Phase.DECIDE


func _land(player_index: int, allow_event: bool) -> void:
	var source := _players[player_index]
	var at: int = source["position"]
	var definition := _definitions.spaces[at]
	match definition["kind"]:
		"property":
			var holder := _owners[at]
			if holder == NO_ONE:
				if source["cash"] < buy_cost(player_index, at):
					_report(
						&"pass",
						"%s cannot afford %s." % [source["name"], definition["name"]],
						player_index,
						at
					)
			elif holder != player_index:
				_pay_rent(player_index, at)
		"tax":
			var paid := _charge(player_index, definition["amount"], NO_ONE)
			_report(
				&"tax",
				"%s pays %d at %s." % [source["name"], paid, definition["name"]],
				player_index,
				at,
				{"amount": paid}
			)
		"event":
			if allow_event:
				_draw_event(player_index)


func _pay_rent(player_index: int, at: int) -> void:
	var source := _players[player_index]
	var holder := _owners[at]
	var title: String = _definitions.spaces[at]["name"]
	if source["shield"]:
		source["shield"] = false
		_report(&"shield", "%s pays no rent at %s." % [source["name"], title], player_index, at)
		return
	var paid := _charge(player_index, rent(at, player_index), holder)
	_report(
		&"rent",
		"%s pays %s %d for %s." % [source["name"], _players[holder]["name"], paid, title],
		player_index,
		at,
		{"amount": paid, "other": holder}
	)


func _draw_event(player_index: int) -> void:
	if _definitions.events.is_empty():
		return
	var total := 0
	for event in _definitions.events:
		total += event["weight"]
	var pick := _rng.range_int(1, total)
	for event in _definitions.events:
		pick -= event["weight"]
		if pick > 0:
			continue
		var source := _players[player_index]
		_report(&"event", event["text"], player_index, source["position"])
		var cash: int = event["cash"]
		if cash > 0:
			source["cash"] = mini(source["cash"] + cash, BoardDefinitions.MAX_CASH)
		elif cash < 0:
			_charge(player_index, -cash, NO_ONE)
		var mods: ModifierSet = source["modifiers"]
		mods.add_all(StringName("event:%s:%d" % [event["id"], _turns]), event["modifiers"])
		if event["move"] != 0 and not source["out"]:
			_move(player_index, event["move"])
			# One event a turn: an event space reached this way does nothing.
			_land(player_index, false)
		return


## Takes money from a player for the bank or another player and returns how
## much was paid. A player who is short sells property to the bank, cheapest
## first, and is out of the game if that is still not enough.
func _charge(player_index: int, amount: int, creditor: int) -> int:
	if amount <= 0:
		return 0
	var source := _players[player_index]
	while source["cash"] < amount:
		var cheapest := NO_ONE
		for index in _owners.size():
			if _owners[index] != player_index:
				continue
			if cheapest == NO_ONE or _property_worth(index) < _property_worth(cheapest):
				cheapest = index
		if cheapest == NO_ONE:
			break
		var raised := roundi(_property_worth(cheapest) * _definitions.sell_rate)
		source["cash"] += raised
		_owners[cheapest] = NO_ONE
		_levels[cheapest] = 0
		_report(
			&"sale",
			"%s sells %s for %d." % [source["name"], _definitions.spaces[cheapest]["name"], raised],
			player_index,
			cheapest,
			{"amount": raised}
		)
	var paid := mini(source["cash"], amount)
	source["cash"] -= paid
	if creditor != NO_ONE:
		var receiver := _players[creditor]
		receiver["cash"] = mini(receiver["cash"] + paid, BoardDefinitions.MAX_CASH)
	if paid < amount:
		source["out"] = true
		_report(&"out", "%s is out of the game." % source["name"], player_index, NO_ONE)
	return paid


## Takes up to an amount from every other player still in, without forcing
## anyone to sell, and returns the total.
func _collect(amount: int) -> int:
	var total := 0
	for index in _players.size():
		var other := _players[index]
		if index == _current or other["out"]:
			continue
		var taken := mini(other["cash"], amount)
		other["cash"] -= taken
		total += taken
	var actor := _players[_current]
	actor["cash"] = mini(actor["cash"] + total, BoardDefinitions.MAX_CASH)
	return total


func _end_turn() -> void:
	var actor := _players[_current]
	var mods: ModifierSet = actor["modifiers"]
	mods.advance(1)
	if actor["cooldown"] > 0:
		actor["cooldown"] -= 1
	_turns = mini(_turns + 1, _MAX_TURNS)
	_phase = Phase.ROLL
	if _active_count() <= 1:
		_finish()
		return
	while true:
		_current += 1
		if _current >= _players.size():
			_current = 0
			_round += 1
		if not _players[_current]["out"]:
			break
	if _round > _definitions.max_rounds:
		_finish()


func _finish() -> void:
	_phase = Phase.OVER
	var first := standings()[0]
	_report(&"over", "%s wins." % _players[first]["name"], first, NO_ONE)


## [param more] is whatever else the text says that is not the player or the
## space, so that whoever shows the entry can word it again in another
## language: an amount, the other player, or a subject such as a power's
## name.
func _report(
	kind: StringName, text: String, player_index: int, space_index: int, more: Dictionary = {}
) -> void:
	var entry := {
		"kind": kind, "text": text, "player": player_index, "space": space_index, "turn": _turns
	}
	entry["amount"] = more.get("amount", 0)
	entry["other"] = more.get("other", NO_ONE)
	entry["subject"] = more.get("subject", "")
	_feed.add(entry)


## Enough to pay two of the dearest base rents on the board.
func _reserve() -> int:
	var highest := 0
	for definition in _definitions.spaces:
		if definition["kind"] == "property":
			highest = maxi(highest, definition["rent"])
	return highest * 2


func _power_worth_using() -> bool:
	var actor := _players[_current]
	if actor["cooldown"] > 0:
		return false
	var power: Dictionary = _definitions.heroes[actor["hero"]]["power"]
	match power["kind"]:
		"shield":
			return not actor["shield"]
		"jump":
			var target := _next_unowned(actor["position"])
			if target == NO_ONE:
				return false
			return actor["cash"] - buy_cost(_current, target) >= _reserve() / 2
		"collect":
			for index in _players.size():
				if index != _current and not _players[index]["out"] and _players[index]["cash"] > 0:
					return true
			return false
	return true


func _read_save(data: Dictionary, reader: DefinitionReader) -> void:
	var where := "save"
	var seed_text := reader.text(data, "seed", where)
	if seed_text.is_valid_int() and seed_text.length() <= 18:
		_run_seed = seed_text.to_int()
	else:
		reader.problem(where, "seed must be a whole number")
	_rng = SeededRng.new()
	if not _rng.restore(reader.object(data, "rng", where)):
		reader.problem(where, "rng cannot be used")
	_phase = PHASE_NAMES.find(reader.choice(data, "phase", where, PHASE_NAMES, "roll")) as Phase
	_round = reader.whole(data, "round", where, 1, _definitions.max_rounds + 1, 1)
	_turns = reader.whole(data, "turns", where, 0, _MAX_TURNS, 0)

	var listed := reader.list(data, "players", where)
	if listed.size() < MIN_PLAYERS or listed.size() > MAX_PLAYERS:
		reader.problem(where, "players must have %d to %d entries" % [MIN_PLAYERS, MAX_PLAYERS])
		return
	for index in listed.size():
		var at := "%s.players[%d]" % [where, index]
		_players.append(_read_player(reader.entry(listed[index], at), at, reader))
	_current = reader.whole(data, "current", where, 0, _players.size() - 1, 0)
	if _phase != Phase.OVER and _players[_current]["out"]:
		reader.problem(where, "the current player is out of the game")

	var count := _definitions.spaces.size()
	var owners := reader.list(data, "owners", where)
	var levels := reader.list(data, "levels", where)
	if owners.size() != count or levels.size() != count:
		reader.problem(where, "owners and levels must have one entry for each space")
		return
	_owners.resize(count)
	_levels.resize(count)
	for index in count:
		var at := "%s.spaces[%d]" % [where, index]
		var holder := reader.whole(
			{"owner": owners[index]}, "owner", at, NO_ONE, _players.size() - 1, NO_ONE
		)
		var level := reader.whole(
			{"level": levels[index]}, "level", at, 0, _definitions.max_level, 0
		)
		if holder != NO_ONE and (not _is_property(index) or _players[holder]["out"]):
			reader.problem(at, "cannot be owned by that player")
		if level > 0 and holder == NO_ONE:
			reader.problem(at, "has levels but no owner")
		_owners[index] = holder
		_levels[index] = level

	for face: Variant in reader.list(data, "last_roll", where, false, true):
		var value := reader.whole(
			{"die": face}, "die", where + ".last_roll", 1, _definitions.die_sides, 1
		)
		if _last_roll.size() < _definitions.dice:
			_last_roll.append(value)
	if _phase == Phase.DECIDE and not reader.has_problems() and _offer(_current).is_empty():
		reader.problem(where, "is waiting for a choice that is not on offer")


func _read_player(source: Dictionary, where: String, reader: DefinitionReader) -> Dictionary:
	var hero_id := StringName(reader.text(source, "hero", where))
	if not _definitions.heroes.has(hero_id):
		reader.problem(where, "unknown hero '%s'" % hero_id)
	var restored := _new_player(
		hero_id, reader.text(source, "name", where), reader.flag(source, "bot", where, false)
	)
	restored["cash"] = reader.whole(source, "cash", where, 0, BoardDefinitions.MAX_CASH, 0)
	restored["position"] = reader.whole(
		source, "position", where, 0, _definitions.spaces.size() - 1, 0
	)
	restored["out"] = reader.flag(source, "out", where, false)
	restored["cooldown"] = reader.whole(
		source, "cooldown", where, 0, BoardDefinitions.MAX_COOLDOWN, 0
	)
	restored["shield"] = reader.flag(source, "shield", where, false)
	restored["laps"] = reader.whole(source, "laps", where, 0, _MAX_LAPS, 0)
	var mods: ModifierSet = restored["modifiers"]
	if not mods.restore(reader.list(source, "modifiers", where, true, true)):
		reader.problem(where, "modifiers cannot be used")
	return restored
