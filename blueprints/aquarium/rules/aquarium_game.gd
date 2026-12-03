class_name AquariumGame
extends RefCounted
## One aquarium: tanks of creatures that get hungry, dirty their water, grow
## and draw paying visitors while they are looked after. It never ends; the
## player works through goals. The game holds no nodes and takes no time: the
## scene calls step() for each tick and catch_up() after time away. The
## contract is contracts/behavior/aquarium.md.

const MAX_FEED := 40
const NONE := -1

## A creature this hungry, or in water this dirty, starts to mind.
const HUNGRY_FROM := 0.5
const DIRTY_FROM := 0.5
## How much of its mood full hunger, filthy water and too little company
## each take away.
const HUNGER_WEIGHT := 0.7
const DIRT_WEIGHT := 0.4
const LONELY_WEIGHT := 0.25
## Below this mood a creature is miserable; at or above CONTENT_FROM it
## counts as content.
const MISERABLE_BELOW := 0.4
const CONTENT_FROM := 0.8
## Feeding skips creatures less hungry than this.
const PECKISH_FROM := 0.1
## Cleaning is refused below this much dirt.
const GRUBBY_FROM := 0.05

## Numbers an upgrade or an event can change, with the range each may take.
## All start at 1 except capacity, which is added to every tank and starts
## at 0.
const STAT_RANGES := {
	&"income": Vector2(0.0, 100.0),
	&"hunger_rate": Vector2(0.0, 10.0),
	&"dirt_rate": Vector2(0.0, 10.0),
	&"feed_cost": Vector2(0.0, 10.0),
	&"clean_cost": Vector2(0.0, 10.0),
	&"capacity": Vector2(0.0, 40.0),
}

const _MAX_CREATURES := 400
const _MAX_ID := 1000000000
const _PARTS := 1000000
## How long the suggested keeper will save up for something better.
const _PATIENCE_TICKS := 120

var definitions: AquariumDefinitions:
	get:
		return _definitions

var coins: int:
	get:
		return _coins

## Every coin visitors have ever paid, whatever was spent since.
var earned: int:
	get:
		return _earned

## How many ticks the aquarium has lived through.
var tick: int:
	get:
		return _tick

var run_seed: int:
	get:
		return _run_seed

## How many entries have been added to the feed since this object was made.
## The feed keeps only the most recent, so the scene compares this before
## and after to know how many of them are new.
var reported: int:
	get:
		return _feed.total

var _definitions: AquariumDefinitions
var _rng: SeededRng
var _run_seed := 0
var _coins := 0
var _earned := 0
var _tick := 0
## Visitor income not yet amounting to a whole coin, in millionths, so that
## money is exact and a saved aquarium continues to the coin.
var _owed := 0
var _tanks: Array[Dictionary] = []
var _creatures: Array[Dictionary] = []
var _next_id := 1
var _owned: Array[StringName] = []
var _done: Array[StringName] = []
var _modifiers := ModifierSet.new()
var _feed := EventLog.new(MAX_FEED)
var _away := false
## How many of each species live in each tank, counted when first asked
## for and forgotten whenever anyone arrives, leaves or moves.
var _company: Dictionary = {}


## Starts an aquarium with the first kind of tank, empty, and the starting
## coins.
static func create(content: AquariumDefinitions, seed_value: int) -> AquariumGame:
	var game := AquariumGame.new()
	game._definitions = content
	game._rng = SeededRng.new(seed_value)
	game._run_seed = seed_value
	game._coins = content.start_coins
	game._set_limits()
	game._tanks.append({"kind": content.tank_ids[0], "dirt": 0.0})
	return game


func tank_count() -> int:
	return _tanks.size()


## One tank as plain values: index, kind, name, color, capacity (with
## upgrades), used, dirt (0 clean to 1 filthy), creatures (ids), feed_cost
## and clean_cost as they stand now.
func tank(index: int) -> Dictionary:
	if index < 0 or index >= _tanks.size():
		return {}
	var source := _tanks[index]
	var described := _definitions.tank(source["kind"])
	var ids: Array[int] = []
	for creature_data in _creatures:
		if creature_data["tank"] == index:
			ids.append(creature_data["id"])
	return {
		"index": index,
		"kind": source["kind"],
		"name": described["name"],
		"color": described["color"],
		"capacity": _capacity(index),
		"used": _used(index),
		"dirt": source["dirt"],
		"creatures": ids,
		"feed_cost": feed_cost(index),
		"clean_cost": clean_cost(),
	}


func creature_count() -> int:
	return _creatures.size()


## Every creature's id, oldest first.
func creature_ids() -> Array[int]:
	var ids: Array[int] = []
	for creature_data in _creatures:
		ids.append(creature_data["id"])
	return ids


## One creature as plain values: id, species, name, tank, hunger (0 fed to 1
## starving), mood (0 to 1), age, adult, sick, lonely and income (coins a
## tick it brings in now).
func creature(id: int) -> Dictionary:
	var at := _find(id)
	if at == NONE:
		return {}
	var source := _creatures[at]
	return {
		"id": id,
		"species": source["species"],
		"name": source["name"],
		"tank": source["tank"],
		"hunger": source["hunger"],
		"mood": _mood(source),
		"age": source["age"],
		"adult": _adult(source),
		"sick": source["sick"],
		"lonely": _lonely(source),
		"income": _income_of(source),
	}


## What a number upgrades and events can change is worth now.
func stat(name: StringName) -> float:
	if not STAT_RANGES.has(name):
		return 0.0
	return _modifiers.value_of(name, 0.0 if name == &"capacity" else 1.0)


## Coins a tick the whole aquarium brings in as things stand.
func income_rate() -> float:
	var total := 0.0
	for creature_data in _creatures:
		total += _income_of(creature_data)
	return total


## What feeding a tank would cost now: the food of every creature in it that
## is at least peckish. Zero when none is.
func feed_cost(tank_index: int) -> int:
	var total := 0.0
	for creature_data in _creatures:
		if creature_data["tank"] == tank_index and creature_data["hunger"] >= PECKISH_FROM:
			total += _definitions.kind(creature_data["species"])["food_cost"]
	return ceili(total * stat(&"feed_cost") - 0.0001)


func clean_cost() -> int:
	return roundi(_definitions.clean_cost * stat(&"clean_cost"))


## True when a species can be bought: it needs no goal, or its goal is done.
func unlocked(species_id: StringName) -> bool:
	var entry := _definitions.kind(species_id)
	if entry.is_empty():
		return false
	return entry["requires"] == &"" or _done.has(entry["requires"])


func owns(upgrade_id: StringName) -> bool:
	return _owned.has(upgrade_id)


## Every goal in content order: id, text, kind, target, reward, progress
## (how far along, never more than target) and done.
func goals() -> Array[Dictionary]:
	var listed: Array[Dictionary] = []
	for id in _definitions.goal_ids:
		var described: Dictionary = _definitions.goal(id).duplicate()
		described["done"] = _done.has(id)
		described["progress"] = (
			described["target"]
			if described["done"]
			else mini(_measure(described["kind"]), described["target"])
		)
		listed.append(described)
	return listed


## The most recent happenings, oldest first. Each has kind, text, tick, and
## creature and tank (NONE when it is about no particular one).
func feed() -> Array[Dictionary]:
	return _feed.recent()


## What has been reported since [member reported] was
## [param reported_before], oldest first, as far as the feed still holds it.
func feed_since(reported_before: int) -> Array[Dictionary]:
	return _feed.since(reported_before)


## Buys a creature and puts it in a tank. Succeeds with its id.
func buy_creature(species_id: StringName, tank_index: int) -> Outcome:
	var entry := _definitions.kind(species_id)
	if entry.is_empty():
		return Outcome.failure(&"unknown_species", "There is no such species.")
	if tank_index < 0 or tank_index >= _tanks.size():
		return Outcome.failure(&"unknown_tank", "There is no such tank.")
	if not unlocked(species_id):
		var needed: String = _definitions.goal(entry["requires"])["text"]
		return Outcome.failure(&"locked", "First: %s" % needed)
	if _used(tank_index) + entry["size"] > _capacity(tank_index):
		return Outcome.failure(&"no_room", "That tank has no room for it.")
	if _creatures.size() >= _MAX_CREATURES:
		return Outcome.failure(&"no_room", "The aquarium is full.")
	if _coins < entry["price"]:
		return Outcome.failure(&"cannot_afford", "Not enough coins.", {"cost": entry["price"]})
	_coins -= entry["price"]
	var id := _next_id
	_next_id = mini(_next_id + 1, _MAX_ID)
	var given: String = entry["name"]
	if not _definitions.names.is_empty():
		given = _rng.pick(_definitions.names)
	(
		_creatures
		. append(
			{
				"id": id,
				"species": species_id,
				"name": given,
				"tank": tank_index,
				"hunger": 0.0,
				"age": 0,
				"misery": 0,
				"sick": false,
			}
		)
	)
	_company.clear()
	var arrived := {"subject": given, "detail": entry["name"]}
	_report(&"arrival", "%s the %s moves in." % [given, entry["name"]], id, tank_index, arrived)
	_check_goals()
	return Outcome.success(id)


## Adds coins that come from outside the aquarium: a reward, a purchase.
## They are not takings, so they count towards no goal. Succeeds with the
## coins added, which is fewer when the purse is nearly full.
func receive(amount: int, text: String = "") -> Outcome:
	if amount <= 0:
		return Outcome.failure(&"nothing_to_give", "There is nothing to give.")
	var before := _coins
	_coins = mini(_coins + amount, AquariumDefinitions.MAX_COINS)
	if not text.is_empty():
		_report(&"gift", text, NONE, NONE)
	return Outcome.success(_coins - before)


## Gives or takes away a lasting advantage that comes from outside the
## aquarium, such as something bought once: [param modifiers] are described
## as an upgrade's are. Asking for what is already so changes nothing and
## succeeds with false; a change succeeds with true. [param text] is
## reported when the advantage is given.
func set_perk(id: StringName, modifiers: Array, held: bool, text: String = "") -> Outcome:
	if id == &"":
		return Outcome.failure(&"unknown_perk", "There is no such advantage.")
	var source := StringName("perk:%s" % id)
	if _modifiers.has_source(source) == held:
		return Outcome.success(false)
	if not held:
		_modifiers.remove_source(source)
		return Outcome.success(true)
	var added := _modifiers.add_all(source, modifiers)
	if added.is_failure():
		_modifiers.remove_source(source)
		return added
	if not text.is_empty():
		_report(&"gift", text, NONE, NONE)
	return Outcome.success(true)


## Whether an advantage given by [method set_perk] is held.
func has_perk(id: StringName) -> bool:
	return _modifiers.has_source(StringName("perk:%s" % id))


## Sells a creature for a share of its price. Succeeds with the coins paid.
func sell_creature(id: int) -> Outcome:
	var at := _find(id)
	if at == NONE:
		return Outcome.failure(&"unknown_creature", "There is no such creature.")
	var source := _creatures[at]
	var entry := _definitions.kind(source["species"])
	var paid := roundi(entry["price"] * _definitions.sell_rate)
	_coins = mini(_coins + paid, AquariumDefinitions.MAX_COINS)
	_creatures.remove_at(at)
	_company.clear()
	var sold := {"subject": source["name"], "amount": paid}
	_report(&"sold", "%s is sold for %d." % [source["name"], paid], NONE, source["tank"], sold)
	return Outcome.success(paid)


## Moves a creature to another tank.
func move_creature(id: int, tank_index: int) -> Outcome:
	var at := _find(id)
	if at == NONE:
		return Outcome.failure(&"unknown_creature", "There is no such creature.")
	if tank_index < 0 or tank_index >= _tanks.size():
		return Outcome.failure(&"unknown_tank", "There is no such tank.")
	var source := _creatures[at]
	if source["tank"] == tank_index:
		return Outcome.failure(&"same_tank", "It already lives there.")
	var size: int = _definitions.kind(source["species"])["size"]
	if _used(tank_index) + size > _capacity(tank_index):
		return Outcome.failure(&"no_room", "That tank has no room for it.")
	source["tank"] = tank_index
	_company.clear()
	return Outcome.success()


## Feeds every creature in a tank that is at least peckish. Succeeds with
## fed (how many) and cost.
func feed_tank(tank_index: int) -> Outcome:
	if tank_index < 0 or tank_index >= _tanks.size():
		return Outcome.failure(&"unknown_tank", "There is no such tank.")
	var hungry: Array[Dictionary] = []
	for creature_data in _creatures:
		if creature_data["tank"] == tank_index and creature_data["hunger"] >= PECKISH_FROM:
			hungry.append(creature_data)
	if hungry.is_empty():
		return Outcome.failure(&"nothing_to_feed", "Nobody here is hungry.")
	var cost := feed_cost(tank_index)
	if _coins < cost:
		return Outcome.failure(&"cannot_afford", "Not enough coins.", {"cost": cost})
	_coins -= cost
	for creature_data in hungry:
		creature_data["hunger"] = 0.0
	return Outcome.success({"fed": hungry.size(), "cost": cost})


## Cleans a tank. Succeeds with the cost.
func clean_tank(tank_index: int) -> Outcome:
	if tank_index < 0 or tank_index >= _tanks.size():
		return Outcome.failure(&"unknown_tank", "There is no such tank.")
	if _tanks[tank_index]["dirt"] < GRUBBY_FROM:
		return Outcome.failure(&"already_clean", "The water is clean.")
	var cost := clean_cost()
	if _coins < cost:
		return Outcome.failure(&"cannot_afford", "Not enough coins.", {"cost": cost})
	_coins -= cost
	_tanks[tank_index]["dirt"] = 0.0
	return Outcome.success(cost)


## Buys another tank of a kind. Succeeds with its index.
func buy_tank(kind_id: StringName) -> Outcome:
	var described := _definitions.tank(kind_id)
	if described.is_empty():
		return Outcome.failure(&"unknown_tank", "There is no such tank.")
	if _tanks.size() >= _definitions.max_tanks:
		return Outcome.failure(&"no_room", "There is no room for another tank.")
	if _coins < described["price"]:
		return Outcome.failure(&"cannot_afford", "Not enough coins.", {"cost": described["price"]})
	_coins -= described["price"]
	_tanks.append({"kind": kind_id, "dirt": 0.0})
	var index := _tanks.size() - 1
	var installed := {"subject": described["name"], "detail": "new"}
	_report(&"tank", "A new %s is installed." % described["name"], NONE, index, installed)
	_check_goals()
	return Outcome.success(index)


## What swapping a tank for another kind would cost: the new one's price
## less what the old one sells for, and never less than nothing.
func replace_cost(tank_index: int, kind_id: StringName) -> int:
	var described := _definitions.tank(kind_id)
	if described.is_empty() or tank_index < 0 or tank_index >= _tanks.size():
		return 0
	var old_price: int = _definitions.tank(_tanks[tank_index]["kind"])["price"]
	return maxi(described["price"] - roundi(old_price * _definitions.sell_rate), 0)


## Swaps a tank for one of another kind, keeping its creatures and its
## water. Succeeds with the cost.
func replace_tank(tank_index: int, kind_id: StringName) -> Outcome:
	var described := _definitions.tank(kind_id)
	if described.is_empty() or tank_index < 0 or tank_index >= _tanks.size():
		return Outcome.failure(&"unknown_tank", "There is no such tank.")
	if _tanks[tank_index]["kind"] == kind_id:
		return Outcome.failure(&"same_kind", "It is already that kind of tank.")
	var room: int = described["capacity"] + roundi(stat(&"capacity"))
	if _used(tank_index) > room:
		return Outcome.failure(&"no_room", "Its creatures would not fit.")
	var cost := replace_cost(tank_index, kind_id)
	if _coins < cost:
		return Outcome.failure(&"cannot_afford", "Not enough coins.", {"cost": cost})
	_coins -= cost
	_tanks[tank_index]["kind"] = kind_id
	var rebuilt := {"subject": described["name"], "detail": "rebuilt"}
	_report(&"tank", "A tank is rebuilt as a %s." % described["name"], NONE, tank_index, rebuilt)
	return Outcome.success(cost)


## Buys an upgrade, applying its modifiers from now on.
func buy_upgrade(upgrade_id: StringName) -> Outcome:
	var described := _definitions.upgrade(upgrade_id)
	if described.is_empty():
		return Outcome.failure(&"unknown_upgrade", "There is no such upgrade.")
	if _owned.has(upgrade_id):
		return Outcome.failure(&"already_owned", "You already have it.")
	for needed: StringName in described["requires"]:
		if not _owned.has(needed):
			return Outcome.failure(
				&"locked", "Needs %s first." % _definitions.upgrade(needed)["name"]
			)
	if _coins < described["cost"]:
		return Outcome.failure(&"cannot_afford", "Not enough coins.", {"cost": described["cost"]})
	_coins -= described["cost"]
	_owned.append(upgrade_id)
	_modifiers.add_all(_upgrade_source(upgrade_id), described["modifiers"])
	_report(
		&"upgrade", "%s is fitted." % described["name"], NONE, NONE, {"subject": described["name"]}
	)
	return Outcome.success()


## Moves the aquarium on by one tick.
func step() -> void:
	# While the player is away somebody minds the place, but only just:
	# hunger and dirt stop where they would begin to be minded.
	var hunger_rate := stat(&"hunger_rate")
	for creature_data in _creatures:
		var appetite: float = _definitions.kind(creature_data["species"])["appetite"]
		var hunger: float = creature_data["hunger"]
		var most := maxf(hunger, HUNGRY_FROM) if _away else 1.0
		creature_data["hunger"] = minf(hunger + appetite * hunger_rate, most)
		creature_data["age"] = mini(creature_data["age"] + 1, AquariumDefinitions.MAX_TICKS)
	var dirt_rate := stat(&"dirt_rate") * _definitions.dirt_per_size
	for index in _tanks.size():
		var dirt: float = _tanks[index]["dirt"]
		var most := maxf(dirt, DIRTY_FROM) if _away else 1.0
		_tanks[index]["dirt"] = minf(dirt + _used(index) * dirt_rate, most)
	# Every creature's mood is worked out once a tick and used for both its
	# health and what it earns; only somebody leaving changes it in between.
	var moods := _moods()
	if _update_health(moods):
		moods = _moods()
	var takings := 0.0
	var income := stat(&"income")
	for index in _creatures.size():
		var source := _creatures[index]
		if source["sick"]:
			continue
		var entry := _definitions.kind(source["species"])
		var grown := 1.0 if _adult(source) else _definitions.young_share
		takings += entry["appeal"] * grown * moods[index] * income

	var share := _definitions.away_share if _away else 1.0
	_owed += roundi(takings * share * _PARTS)
	var whole := _owed / _PARTS
	if whole > 0:
		_owed -= whole * _PARTS
		_coins = mini(_coins + whole, AquariumDefinitions.MAX_COINS)
		_earned = mini(_earned + whole, AquariumDefinitions.MAX_COINS)

	_tick = mini(_tick + 1, AquariumDefinitions.MAX_COINS)
	if not _away and _definitions.event_every > 0 and _tick % _definitions.event_every == 0:
		_maybe_event()
	_modifiers.advance(1)
	_check_goals()


## Makes up for time away: runs up to the catch-up limit of ticks, during
## which visitors pay only the away share, nothing happens by chance, nobody
## leaves, and hunger and dirt rise no further than where they begin to be
## minded. So the player comes back to creatures that want feeding and water
## that wants cleaning, not to a disaster. A creature that was already
## miserable comes back no worse than newly sick. Returns asked, ticks (how
## many were run) and earned.
func catch_up(ticks: int) -> Dictionary:
	var run := clampi(ticks, 0, _definitions.catch_up_limit)
	var before := _earned
	_away = true
	for index in run:
		step()
	_away = false
	for creature_data in _creatures:
		creature_data["misery"] = mini(creature_data["misery"], _definitions.sick_after)
	return {"asked": maxi(ticks, 0), "ticks": run, "earned": _earned - before}


## What a simple keeper would do next, as a dictionary with do (&"feed",
## &"clean", &"buy_creature", &"buy_tank", &"replace_tank" or
## &"buy_upgrade") and what it
## needs, or empty when there is nothing worth doing. It looks after what it
## has before buying more, and keeps enough coins back to feed everyone.
func suggest() -> Dictionary:
	for index in _tanks.size():
		var cost := feed_cost(index)
		if cost > 0 and cost <= _coins and _hungriest(index) >= HUNGRY_FROM * 0.8:
			return {"do": &"feed", "tank": index}
	for index in _tanks.size():
		if _tanks[index]["dirt"] >= DIRTY_FROM * 0.8 and clean_cost() <= _coins:
			return {"do": &"clean", "tank": index}
	var reserve := clean_cost() * _tanks.size()
	for index in _tanks.size():
		reserve += feed_cost(index)
	var spare := _coins - reserve
	var best := _best_purchase(spare)
	if not best.is_empty():
		return best
	for id in _definitions.upgrade_ids:
		var described := _definitions.upgrade(id)
		if not _owned.has(id) and described["cost"] <= spare and _has_all(described["requires"]):
			return {"do": &"buy_upgrade", "upgrade": id}
	if _room_for_more():
		return {}
	if _tanks.size() < _definitions.max_tanks:
		var chosen := _roomiest_within(spare)
		if chosen != &"":
			return {"do": &"buy_tank", "kind": chosen}
		return {}
	# No room for another tank: rebuild the smallest as something roomier.
	var smallest := 0
	for index in _tanks.size():
		if _capacity(index) < _capacity(smallest):
			smallest = index
	var old_price: int = _definitions.tank(_tanks[smallest]["kind"])["price"]
	var better := _roomiest_within(spare + roundi(old_price * _definitions.sell_rate))
	if better != &"" and _definitions.tank(better)["capacity"] > _capacity(smallest):
		return {"do": &"replace_tank", "tank": smallest, "kind": better}
	return {}


## Does what [method suggest] says. Fails with [code]nothing_to_do[/code]
## when it says nothing.
func play_suggested() -> Outcome:
	var action := suggest()
	match action.get("do", &""):
		&"feed":
			return feed_tank(action["tank"])
		&"clean":
			return clean_tank(action["tank"])
		&"buy_creature":
			return buy_creature(action["species"], action["tank"])
		&"buy_tank":
			return buy_tank(action["kind"])
		&"replace_tank":
			return replace_tank(action["tank"], action["kind"])
		&"buy_upgrade":
			return buy_upgrade(action["upgrade"])
	return Outcome.failure(&"nothing_to_do", "There is nothing worth doing now.")


## The aquarium as JSON values, for saving.
func to_dictionary() -> Dictionary:
	var saved_tanks := []
	for source in _tanks:
		saved_tanks.append({"kind": String(source["kind"]), "dirt": source["dirt"]})
	var saved_creatures := []
	for source in _creatures:
		var saved := source.duplicate()
		saved["species"] = String(source["species"])
		saved_creatures.append(saved)
	return {
		"seed": str(_run_seed),
		"rng": _rng.snapshot(),
		"coins": _coins,
		"earned": _earned,
		"tick": _tick,
		"owed": _owed,
		"tanks": saved_tanks,
		"creatures": saved_creatures,
		"next_id": _next_id,
		"upgrades": _owned.map(func(id: StringName) -> String: return String(id)),
		"goals": _done.map(func(id: StringName) -> String: return String(id)),
		"modifiers": _modifiers.to_array(),
	}


## Rebuilds an aquarium from [method to_dictionary] output. Anything that
## does not fit the given content is refused with
## [code]save_incompatible[/code] and every problem listed; nothing is
## repaired or guessed.
static func restore(content: AquariumDefinitions, data: Dictionary) -> Outcome:
	var reader := DefinitionReader.new()
	var game := AquariumGame.new()
	game._definitions = content
	game._set_limits()
	game._read_save(data, reader)
	if reader.has_problems():
		return Outcome.failure(
			&"save_incompatible",
			"The saved aquarium cannot be continued.",
			{"problems": Array(reader.problems())}
		)
	return Outcome.success(game)


static func _upgrade_source(upgrade_id: StringName) -> StringName:
	return StringName("upgrade:%s" % upgrade_id)


func _set_limits() -> void:
	for name: StringName in STAT_RANGES:
		var limits: Vector2 = STAT_RANGES[name]
		_modifiers.set_limit(name, limits.x, limits.y)


func _find(id: int) -> int:
	for index in _creatures.size():
		if _creatures[index]["id"] == id:
			return index
	return NONE


func _capacity(tank_index: int) -> int:
	var base: int = _definitions.tank(_tanks[tank_index]["kind"])["capacity"]
	return base + roundi(stat(&"capacity"))


func _used(tank_index: int) -> int:
	var total := 0
	for creature_data in _creatures:
		if creature_data["tank"] == tank_index:
			total += _definitions.kind(creature_data["species"])["size"]
	return total


func _adult(source: Dictionary) -> bool:
	return source["age"] >= _definitions.kind(source["species"])["grow_ticks"]


## True when fewer of a creature's kind share its tank than it wants.
func _lonely(source: Dictionary) -> bool:
	var wanted: int = _definitions.kind(source["species"])["school"]
	if wanted <= 1:
		return false
	if _company.is_empty():
		for other in _creatures:
			var there: Dictionary = _company.get_or_add(other["tank"], {})
			there[other["species"]] = there.get(other["species"], 0) + 1
	var here: Dictionary = _company.get(source["tank"], {})
	return here.get(source["species"], 0) < wanted


func _mood(source: Dictionary) -> float:
	var dirt: float = _tanks[source["tank"]]["dirt"]
	var hunger: float = source["hunger"]
	var lost := clampf(inverse_lerp(HUNGRY_FROM, 1.0, hunger), 0.0, 1.0) * HUNGER_WEIGHT
	lost += clampf(inverse_lerp(DIRTY_FROM, 1.0, dirt), 0.0, 1.0) * DIRT_WEIGHT
	if _lonely(source):
		lost += LONELY_WEIGHT
	return clampf(1.0 - lost, 0.0, 1.0)


func _income_of(source: Dictionary) -> float:
	if source["sick"]:
		return 0.0
	var entry := _definitions.kind(source["species"])
	var share := 1.0 if _adult(source) else _definitions.young_share
	return entry["appeal"] * share * _mood(source) * stat(&"income")


func _moods() -> PackedFloat64Array:
	var moods := PackedFloat64Array()
	moods.resize(_creatures.size())
	for index in _creatures.size():
		moods[index] = _mood(_creatures[index])
	return moods


## Misery builds while a creature is miserable and eases twice as fast when
## it is not. Enough of it makes the creature sick, and more makes it leave.
## Returns true when anybody left.
func _update_health(moods: PackedFloat64Array) -> bool:
	var leaving: Array[int] = []
	for index in _creatures.size():
		var creature_data := _creatures[index]
		if moods[index] < MISERABLE_BELOW:
			creature_data["misery"] = mini(creature_data["misery"] + 1, _definitions.leave_after)
		else:
			creature_data["misery"] = maxi(creature_data["misery"] - 2, 0)
		var id: int = creature_data["id"]
		var who := {"subject": creature_data["name"]}
		if not creature_data["sick"] and creature_data["misery"] >= _definitions.sick_after:
			creature_data["sick"] = true
			_report(&"sick", "%s is unwell." % who["subject"], id, creature_data["tank"], who)
		elif creature_data["sick"] and creature_data["misery"] == 0:
			creature_data["sick"] = false
			_report(&"well", "%s is better." % who["subject"], id, creature_data["tank"], who)
		if creature_data["misery"] >= _definitions.leave_after and not _away:
			leaving.append(id)
	for id in leaving:
		var at := _find(id)
		var source := _creatures[at]
		_creatures.remove_at(at)
		_company.clear()
		_report(
			&"left",
			"%s has been rehomed by the vet." % source["name"],
			NONE,
			source["tank"],
			{"subject": source["name"]}
		)
	return not leaving.is_empty()


func _maybe_event() -> void:
	if _definitions.events.is_empty() or _rng.next_float() >= _definitions.event_chance:
		return
	var total := 0
	for event in _definitions.events:
		total += event["weight"]
	var pick := _rng.range_int(1, total)
	for event in _definitions.events:
		pick -= event["weight"]
		if pick > 0:
			continue
		_coins = mini(_coins + event["coins"], AquariumDefinitions.MAX_COINS)
		_modifiers.add_all(StringName("event:%s:%d" % [event["id"], _tick]), event["modifiers"])
		_report(&"event", event["text"], NONE, NONE)
		return


## How far along a kind of goal the aquarium is.
func _measure(kind: String) -> int:
	match kind:
		"creatures":
			return _creatures.size()
		"tanks":
			return _tanks.size()
		"earned":
			return _earned
		"species":
			var seen := {}
			for creature_data in _creatures:
				seen[creature_data["species"]] = true
			return seen.size()
	var count := 0
	for creature_data in _creatures:
		if kind == "adults" and _adult(creature_data):
			count += 1
		elif (
			kind == "content" and _mood(creature_data) >= CONTENT_FROM and not creature_data["sick"]
		):
			count += 1
	return count


func _check_goals() -> void:
	for id in _definitions.goal_ids:
		if _done.has(id):
			continue
		var described := _definitions.goal(id)
		if _measure(described["kind"]) < described["target"]:
			continue
		_done.append(id)
		_coins = mini(_coins + described["reward"], AquariumDefinitions.MAX_COINS)
		_report(&"goal", "Done: %s" % described["text"], NONE, NONE, {"subject": described["text"]})


## [param more] is whatever the text names, so that whoever shows the entry
## can word it again in another language: a subject, a detail of it, an
## amount.
func _report(
	kind: StringName, text: String, creature_id: int, tank_index: int, more: Dictionary = {}
) -> void:
	var entry := {
		"kind": kind, "text": text, "creature": creature_id, "tank": tank_index, "tick": _tick
	}
	entry["subject"] = more.get("subject", "")
	entry["detail"] = more.get("detail", "")
	entry["amount"] = more.get("amount", 0)
	_feed.add(entry)


func _hungriest(tank_index: int) -> float:
	var most := 0.0
	for creature_data in _creatures:
		if creature_data["tank"] == tank_index:
			most = maxf(most, creature_data["hunger"])
	return most


## The roomiest kind of tank whose price is within a budget, or empty.
func _roomiest_within(budget: int) -> StringName:
	var chosen := &""
	for id in _definitions.tank_ids:
		var described := _definitions.tank(id)
		if described["price"] > budget:
			continue
		if chosen == &"" or described["capacity"] > _definitions.tank(chosen)["capacity"]:
			chosen = id
	return chosen


func _has_all(needed: Array) -> bool:
	for id: StringName in needed:
		if not _owned.has(id):
			return false
	return true


## True while something the keeper would buy still fits somewhere: one
## more for a school already there, or a whole new school.
func _room_for_more() -> bool:
	for id in _definitions.species_ids:
		if not unlocked(id):
			continue
		var entry := _definitions.kind(id)
		for index in _tanks.size():
			var wanted := maxi(entry["school"] - _count_of(id, index), 1)
			if _used(index) + entry["size"] * wanted <= _capacity(index):
				return true
	return false


## The creature that adds most income for the room it takes among what can
## be afforded and housed, completing a school before starting another.
func _best_purchase(spare: int) -> Dictionary:
	for creature_data in _creatures:
		if not _lonely(creature_data):
			continue
		var entry := _definitions.kind(creature_data["species"])
		var home: int = creature_data["tank"]
		if entry["price"] <= spare and _used(home) + entry["size"] <= _capacity(home):
			return {"do": &"buy_creature", "species": entry["id"], "tank": home}
	# Best first. Something it could afford within a couple of minutes is
	# worth waiting for; anything dearer is passed over for the next best.
	var order: Array[StringName] = []
	for id in _definitions.species_ids:
		if unlocked(id):
			order.append(id)
	order.sort_custom(func(a: StringName, b: StringName) -> bool: return _worth(a) > _worth(b))
	var soon := spare + roundi(income_rate() * _PATIENCE_TICKS)
	for id in order:
		var entry := _definitions.kind(id)
		for index in _tanks.size():
			# A school is only worth starting when all of it can be paid for
			# and housed; one more for a school already there is one more.
			var wanted := maxi(entry["school"] - _count_of(id, index), 1)
			if _used(index) + entry["size"] * wanted > _capacity(index):
				continue
			if entry["price"] * wanted <= spare:
				return {"do": &"buy_creature", "species": id, "tank": index}
			if entry["price"] * wanted <= soon:
				return {}
	return {}


## Room runs out before coins do, so a species is judged by its appeal for
## the room it takes.
func _worth(species_id: StringName) -> float:
	var entry := _definitions.kind(species_id)
	return entry["appeal"] / entry["size"]


func _count_of(species_id: StringName, tank_index: int) -> int:
	var count := 0
	for creature_data in _creatures:
		if creature_data["tank"] == tank_index and creature_data["species"] == species_id:
			count += 1
	return count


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
	var most := AquariumDefinitions.MAX_COINS
	_coins = reader.whole(data, "coins", where, 0, most, 0)
	_earned = reader.whole(data, "earned", where, 0, most, 0)
	_tick = reader.whole(data, "tick", where, 0, most, 0)
	_owed = reader.whole(data, "owed", where, 0, _PARTS - 1, 0)
	_next_id = reader.whole(data, "next_id", where, 1, _MAX_ID, 1)

	var listed_tanks := reader.list(data, "tanks", where)
	if listed_tanks.size() > _definitions.max_tanks:
		reader.problem(where, "has more tanks than the aquarium allows")
		return
	for index in listed_tanks.size():
		var at := "%s.tanks[%d]" % [where, index]
		var source := reader.entry(listed_tanks[index], at)
		var kind_id := StringName(reader.text(source, "kind", at))
		if not _definitions.tanks.has(kind_id):
			reader.problem(at, "unknown tank '%s'" % kind_id)
			return
		_tanks.append({"kind": kind_id, "dirt": reader.number(source, "dirt", at, 0.0, 1.0, 0.0)})

	for given: Variant in reader.list(data, "upgrades", where, true, true):
		var id := StringName(str(given))
		if not _definitions.upgrades.has(id) or _owned.has(id):
			reader.problem(where, "unknown or repeated upgrade '%s'" % id)
		else:
			_owned.append(id)
	for given: Variant in reader.list(data, "goals", where, true, true):
		var id := StringName(str(given))
		if not _definitions.goals.has(id) or _done.has(id):
			reader.problem(where, "unknown or repeated goal '%s'" % id)
		else:
			_done.append(id)
	if not _modifiers.restore(reader.list(data, "modifiers", where, true, true)):
		reader.problem(where, "modifiers cannot be used")

	var listed := reader.list(data, "creatures", where, true, true)
	if listed.size() > _MAX_CREATURES:
		reader.problem(where, "has too many creatures")
		return
	var seen := {}
	for index in listed.size():
		var at := "%s.creatures[%d]" % [where, index]
		var restored := _read_creature(reader.entry(listed[index], at), at, reader)
		if restored.is_empty():
			continue
		if seen.has(restored["id"]) or restored["id"] >= _next_id:
			reader.problem(at, "its id is repeated or out of range")
		seen[restored["id"]] = true
		_creatures.append(restored)
		_company.clear()
	if reader.has_problems():
		return
	for index in _tanks.size():
		if _used(index) > _capacity(index):
			reader.problem("%s.tanks[%d]" % [where, index], "holds more than it has room for")


func _read_creature(source: Dictionary, where: String, reader: DefinitionReader) -> Dictionary:
	var species_id := StringName(reader.text(source, "species", where))
	if not _definitions.species.has(species_id):
		reader.problem(where, "unknown species '%s'" % species_id)
		return {}
	return {
		"id": reader.whole(source, "id", where, 1, _MAX_ID, 1),
		"species": species_id,
		"name": reader.text(source, "name", where),
		"tank": reader.whole(source, "tank", where, 0, maxi(_tanks.size() - 1, 0), 0),
		"hunger": reader.number(source, "hunger", where, 0.0, 1.0, 0.0),
		"age": reader.whole(source, "age", where, 0, AquariumDefinitions.MAX_TICKS, 0),
		"misery": reader.whole(source, "misery", where, 0, _definitions.leave_after, 0),
		"sick": reader.flag(source, "sick", where, false),
	}
