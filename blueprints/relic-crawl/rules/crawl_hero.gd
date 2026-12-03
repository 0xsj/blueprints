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
## What they wear and carry. [member worn] and [member bag] are its.
var gear: GearBag
var worn: Dictionary:
	get:
		return gear.worn
var bag: Array[Dictionary]:
	get:
		return gear.held
var kills := 0
var deaths := 0


static func create(definitions: CrawlDefinitions) -> CrawlHero:
	var hero := CrawlHero.new()
	hero.content = definitions
	hero.gear = GearBag.create(definitions.gear, definitions.hero["bag"])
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
	return total + gear.total(id)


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
	return gear.is_full()


## Puts a thing in the bag. Returns false when there is no room.
func take(item: Dictionary) -> bool:
	return gear.take(item)


## How much better or worse a thing in the bag is than what is worn in
## its slot.
func compare(index: int) -> float:
	return gear.compare(index)


## Wears a thing from the bag. Fails with [code]no_item[/code].
func equip(index: int) -> Outcome:
	return gear.equip(index)


## Sells a thing from the bag for gold. Fails with [code]no_item[/code].
func sell(index: int) -> Outcome:
	var sold := gear.sell(index)
	if sold.is_ok():
		gold += sold.value()
	return sold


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
	var saved := gear.to_dictionary()
	(
		saved
		. merge(
			{
				"level": level,
				"xp": xp,
				"gold": gold,
				"floor": floor_index,
				"depth": depth,
				"kills": kills,
				"deaths": deaths,
			}
		)
	)
	return saved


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
	hero.gear.restore(data, reader)
	if reader.has_problems():
		return Outcome.failure(
			&"save_incompatible",
			"The saved hero cannot be continued.",
			{"problems": Array(reader.problems())}
		)
	return Outcome.success(hero)
