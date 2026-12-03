class_name RealmHero
extends RefCounted
## What a hero keeps: their level, their gold, what they wear and carry,
## their quests, the places they have found, what they have gathered, and
## where on the island they stand. It has no chance in it.

var content: RealmDefinitions
var level := 1
var xp := 0
var gold := 0
var gear: GearBag
var journal: RealmJournal
var at := Vector2.ZERO
var potions := 0
## Place id to true, for those found; material id to how many are held.
var found: Dictionary = {}
var materials: Dictionary = {}
var kills := 0
var deaths := 0


static func create(definitions: RealmDefinitions) -> RealmHero:
	var hero := RealmHero.new()
	hero.content = definitions
	hero.gear = GearBag.create(definitions.gear, definitions.hero["bag"])
	hero.journal = RealmJournal.create(definitions)
	hero.at = definitions.place(definitions.start)["at"]
	hero.potions = definitions.hero["potions"]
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


func armour_share() -> float:
	return 100.0 / (100.0 + maxf(stat(&"armour"), 0.0))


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


## Sells a thing from the bag for gold. Fails with [code]no_item[/code].
func sell(index: int) -> Outcome:
	var sold := gear.sell(index)
	if sold.is_ok():
		gold += sold.value()
	return sold


## The hero as JSON values, for saving.
func to_dictionary() -> Dictionary:
	var saved := gear.to_dictionary()
	saved.merge(journal.to_dictionary())
	var held := {}
	for id: StringName in materials:
		held[String(id)] = int(materials[id])
	saved.merge(
		{
			"level": level,
			"xp": xp,
			"gold": gold,
			"at": [at.x, at.y],
			"potions": potions,
			"found": found.keys().map(func(id: StringName) -> String: return String(id)),
			"materials": held,
			"kills": kills,
			"deaths": deaths,
		}
	)
	return saved


## Rebuilds a hero from [method to_dictionary] output. Anything that does
## not fit the game is refused with [code]save_incompatible[/code] and
## every problem listed. A hero saved where there is now sea wakes at the
## start.
static func restore(definitions: RealmDefinitions, data: Dictionary) -> Outcome:
	var reader := DefinitionReader.new()
	var hero := RealmHero.create(definitions)
	hero.level = reader.whole(data, "level", "save", 1, definitions.hero["most_level"], 1)
	hero.xp = reader.whole(data, "xp", "save", 0, 1000000000, 0)
	hero.gold = reader.whole(data, "gold", "save", 0, 1000000000, 0)
	hero.potions = reader.whole(data, "potions", "save", 0, definitions.hero["potions"], 0)
	hero.kills = reader.whole(data, "kills", "save", 0, 1000000000, 0, false)
	hero.deaths = reader.whole(data, "deaths", "save", 0, 1000000000, 0, false)
	var where: Variant = data.get("at")
	var is_place: bool = where is Array and (where as Array).size() == 2
	if (
		is_place
		and (where[0] is float or where[0] is int)
		and (where[1] is float or where[1] is int)
	):
		var point := Vector2(where[0], where[1])
		if is_finite(point.x) and is_finite(point.y) and definitions.world.is_open(point, 0.5):
			hero.at = point
	else:
		reader.problem("save", "at must be two numbers")
	for named: Variant in reader.list(data, "found", "save", true, true):
		if named is String and definitions.places.has(StringName(named)):
			hero.found[StringName(named)] = true
	var held := reader.object(data, "materials", "save", false)
	for key: Variant in held:
		if definitions.materials.has(StringName(str(key))):
			hero.materials[StringName(str(key))] = reader.whole(
				held, str(key), "save", 0, 1000000, 0
			)
	hero.gear.restore(data, reader)
	hero.journal.restore(data, reader)
	if reader.has_problems():
		return Outcome.failure(
			&"save_incompatible",
			"The saved hero cannot be continued.",
			{"problems": Array(reader.problems())}
		)
	return Outcome.success(hero)
