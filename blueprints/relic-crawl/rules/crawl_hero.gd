class_name CrawlHero
extends RefCounted
## What a hero keeps from floor to floor and from day to day: their level,
## their gold, what they wear, what is in the bag, and how far down they
## have got. It has no chance in it.

var content: CrawlDefinitions
var level := 1
var xp := 0
var gold := 0
## The floor they are on, counted from 0, and how many times the whole
## dungeon has been cleared.
var floor_index := 0
var depth := 0
## Slot to the thing worn there; a slot with nothing has no entry.
var worn: Dictionary = {}
var bag: Array[Dictionary] = []
var kills := 0
var deaths := 0


static func create(definitions: CrawlDefinitions) -> CrawlHero:
	var hero := CrawlHero.new()
	hero.content = definitions
	return hero


## A stat with everything worn counted in. Damage and life also grow with
## the hero's level.
func stat(id: StringName) -> float:
	var total := 0.0
	match id:
		&"damage":
			total = content.hero["damage"] + content.hero["damage_per_level"] * (level - 1)
		&"life":
			total = content.hero["life"] + content.hero["life_per_level"] * (level - 1)
	for slot: StringName in worn:
		total += float((worn[slot]["stats"] as Dictionary).get(id, 0))
	return total


func max_life() -> float:
	return maxf(stat(&"life"), 1.0)


## What a blow taken is multiplied by, for the armour worn: a hundred
## armour halves it.
func armour_share() -> float:
	return 100.0 / (100.0 + maxf(stat(&"armour"), 0.0))


## The xp still needed for the next level, and the share of it gained.
func xp_needed() -> int:
	return content.xp_for(level)


func xp_share() -> float:
	return clampf(float(xp) / maxf(xp_needed(), 1.0), 0.0, 1.0)


## Adds xp, and returns how many levels it gained.
func gain_xp(amount: int) -> int:
	var gained := 0
	xp += maxi(amount, 0)
	while level < int(content.hero["most_level"]) and xp >= xp_needed():
		xp -= xp_needed()
		level += 1
		gained += 1
	if level >= int(content.hero["most_level"]):
		xp = 0
	return gained


func bag_is_full() -> bool:
	return bag.size() >= int(content.hero["bag"])


## Puts a thing in the bag. Returns false when there is no room.
func take(item: Dictionary) -> bool:
	if bag_is_full():
		return false
	bag.append(item)
	return true


## How much better or worse a thing in the bag is than what is worn in
## its slot, by CrawlItems.score.
func compare(index: int) -> float:
	if index < 0 or index >= bag.size():
		return 0.0
	var item := bag[index]
	var held: Dictionary = worn.get(item["slot"], {})
	return CrawlItems.score(item) - (CrawlItems.score(held) if not held.is_empty() else 0.0)


## Wears a thing from the bag; what was worn there goes into the bag in
## its place. Fails with [code]no_item[/code].
func equip(index: int) -> Outcome:
	if index < 0 or index >= bag.size():
		return Outcome.failure(&"no_item", "There is nothing there.")
	var item := bag[index]
	var slot: StringName = item["slot"]
	if worn.has(slot):
		bag[index] = worn[slot]
	else:
		bag.remove_at(index)
	worn[slot] = item
	return Outcome.success(item)


## Sells a thing from the bag for gold. Fails with [code]no_item[/code].
func sell(index: int) -> Outcome:
	if index < 0 or index >= bag.size():
		return Outcome.failure(&"no_item", "There is nothing there.")
	var paid := CrawlItems.worth(content, bag[index])
	bag.remove_at(index)
	gold += paid
	return Outcome.success(paid)


## Goes on to the next floor. Returns true when that was the last, and
## the dungeon begins again, deeper.
func descend() -> bool:
	floor_index += 1
	if floor_index < content.floors.size():
		return false
	floor_index = 0
	depth += 1
	return true


## How dangerous the floor they are on is: what its enemies and its finds
## are scaled by.
func danger() -> int:
	return int(content.floors[floor_index]["danger"]) + depth * content.deeper


## How many floors down they are in all, counted from 1.
func floors_down() -> int:
	return depth * content.floors.size() + floor_index + 1


## The hero as JSON values, for saving.
func to_dictionary() -> Dictionary:
	var wearing := {}
	for slot: StringName in worn:
		wearing[String(slot)] = CrawlItems.to_saved(worn[slot])
	return {
		"level": level,
		"xp": xp,
		"gold": gold,
		"floor": floor_index,
		"depth": depth,
		"kills": kills,
		"deaths": deaths,
		"worn": wearing,
		"bag": bag.map(CrawlItems.to_saved),
	}


## Rebuilds a hero from [method to_dictionary] output. Anything that does
## not fit the game is refused with [code]save_incompatible[/code] and
## every problem listed.
static func restore(definitions: CrawlDefinitions, data: Dictionary) -> Outcome:
	var reader := DefinitionReader.new()
	var hero := CrawlHero.create(definitions)
	var most: int = definitions.hero["most_level"]
	hero.level = reader.whole(data, "level", "save", 1, most, 1)
	hero.xp = reader.whole(data, "xp", "save", 0, 1000000000, 0)
	hero.gold = reader.whole(data, "gold", "save", 0, 1000000000, 0)
	hero.floor_index = reader.whole(data, "floor", "save", 0, definitions.floors.size() - 1, 0)
	hero.depth = reader.whole(data, "depth", "save", 0, 100000, 0)
	hero.kills = reader.whole(data, "kills", "save", 0, 1000000000, 0, false)
	hero.deaths = reader.whole(data, "deaths", "save", 0, 1000000000, 0, false)
	var wearing := reader.object(data, "worn", "save")
	for key: Variant in wearing:
		var slot := StringName(str(key))
		var item := CrawlItems.from_saved(definitions, wearing[key], "save.worn.%s" % key, reader)
		if item.is_empty():
			continue
		if item["slot"] != slot:
			reader.problem("save.worn.%s" % key, "is worn in the wrong place")
			continue
		hero.worn[slot] = item
	var held := reader.list(data, "bag", "save", true, true)
	if held.size() > int(definitions.hero["bag"]):
		reader.problem("save.bag", "holds more than the bag can")
	for index in held.size():
		var item := CrawlItems.from_saved(definitions, held[index], "save.bag[%d]" % index, reader)
		if not item.is_empty():
			hero.bag.append(item)
	if reader.has_problems():
		return Outcome.failure(
			&"save_incompatible",
			"The saved hero cannot be continued.",
			{"problems": Array(reader.problems())}
		)
	return Outcome.success(hero)
