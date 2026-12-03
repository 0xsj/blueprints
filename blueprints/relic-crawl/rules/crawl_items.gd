class_name CrawlItems
extends RefCounted
## Making the things a hero finds, and saying what they are worth. A thing
## is a dictionary with base (StringName), slot (StringName), rarity
## (StringName), level (int) and stats (a Dictionary of stat to whole
## number). Chance comes only from the generator handed in.

## What a point of each stat counts for when two things are compared. It
## is a rule of thumb for the automatic player and for the arrow the bag
## shows, not a law.
const WEIGHTS := {
	&"damage": 4.0,
	&"life": 0.5,
	&"armour": 1.0,
	&"crit": 2.0,
	&"haste": 1.6,
	&"leech": 3.0,
	&"speed": 1.0,
	&"cooldown": 1.0,
}


## Makes a thing for [param level]. [param slot] and [param least] (a
## rarity it is at least as good as) are left to chance when empty.
static func roll(
	content: CrawlDefinitions,
	rng: SeededRng,
	level: int,
	slot: StringName = &"",
	least: StringName = &""
) -> Dictionary:
	var fitting: Array = content.bases.filter(
		func(described: Dictionary) -> bool: return slot == &"" or described["slot"] == slot
	)
	if fitting.is_empty():
		fitting = content.bases
	var base: Dictionary = rng.pick(fitting)
	var rarity := _rarity(content, rng, least)
	var stats := {}
	stats[base["stat"]] = _amount(base["value"], base["value"], base["per_level"], level, 0.0)
	var spare: Array = content.affixes.duplicate()
	for count: int in rarity["affixes"]:
		if spare.is_empty():
			break
		var affix: Dictionary = spare.pop_at(rng.range_int(0, spare.size() - 1))
		var added := _amount(
			affix["low"], affix["high"], affix["per_level"], level, rng.next_float()
		)
		stats[affix["stat"]] = int(stats.get(affix["stat"], 0)) + added
	return {
		"base": base["id"],
		"slot": base["slot"],
		"rarity": rarity["id"],
		"level": maxi(level, 1),
		"stats": stats,
	}


## What a thing is good for, as one number: more is better.
static func score(item: Dictionary) -> float:
	var total := 0.0
	var stats: Dictionary = item.get("stats", {})
	for stat: StringName in stats:
		total += float(stats[stat]) * float(WEIGHTS.get(stat, 1.0))
	return total


## The gold a thing sells for.
static func worth(content: CrawlDefinitions, item: Dictionary) -> int:
	var rarity := content.rarity(item.get("rarity", &""))
	return maxi(int(round((4.0 + score(item) * 0.25) * float(rarity.get("worth", 1.0)))), 1)


## A thing as JSON values, for saving.
static func to_saved(item: Dictionary) -> Dictionary:
	var stats := {}
	for stat: StringName in item["stats"]:
		stats[String(stat)] = int(item["stats"][stat])
	return {
		"base": String(item["base"]),
		"rarity": String(item["rarity"]),
		"level": int(item["level"]),
		"stats": stats,
	}


## A saved thing back again, or an empty dictionary and a problem noted
## when it does not fit the game: a base or rarity there is not, a stat
## that is not one, or an amount that is not a whole number in range.
static func from_saved(
	content: CrawlDefinitions, data: Variant, where: String, reader: DefinitionReader
) -> Dictionary:
	var source := reader.entry(data, where)
	if source.is_empty():
		return {}
	var base := content.base(StringName(reader.text(source, "base", where)))
	var rarity := content.rarity(StringName(reader.text(source, "rarity", where)))
	if base.is_empty() or rarity.is_empty():
		reader.problem(where, "is not a thing this game has")
		return {}
	var stats := {}
	var saved := reader.object(source, "stats", where)
	for key: Variant in saved:
		var stat := StringName(str(key))
		if not CrawlDefinitions.STATS.has(stat):
			reader.problem(where, "'%s' is not a stat" % key)
			return {}
		stats[stat] = reader.whole(saved, str(key), where, 0, 1000000, 0)
	return {
		"base": base["id"],
		"slot": base["slot"],
		"rarity": rarity["id"],
		"level": reader.whole(source, "level", where, 1, 100000, 1),
		"stats": stats,
	}


static func _rarity(content: CrawlDefinitions, rng: SeededRng, least: StringName) -> Dictionary:
	var from := maxi(content.rarity_rank(least), 0)
	var total := 0.0
	for index in range(from, content.rarities.size()):
		total += float(content.rarities[index]["weight"])
	var drawn := rng.next_float() * total
	for index in range(from, content.rarities.size()):
		drawn -= float(content.rarities[index]["weight"])
		if drawn < 0.0:
			return content.rarities[index]
	return content.rarities[from]


static func _amount(low: float, high: float, per_level: float, level: int, share: float) -> int:
	return maxi(int(round(lerpf(low, high, share) + per_level * (maxi(level, 1) - 1))), 1)
