extends TestCase


static func data() -> Dictionary:
	return {
		"bases":
		[
			{"id": "sword", "slot": "weapon", "name": "Sword", "stat": "damage", "value": 5},
			{"id": "coat", "slot": "armour", "name": "Coat", "stat": "armour", "value": 100},
			{"id": "ring", "slot": "charm", "name": "Ring", "stat": "crit", "value": 5},
		],
		"affixes":
		[
			{"id": "hale", "stat": "life", "low": 10, "high": 20, "per_level": 5},
			{"id": "quick", "stat": "haste", "low": 100, "high": 100},
		],
		"rarities":
		[
			{"id": "plain", "name": "Plain", "affixes": 0, "weight": 3, "worth": 1},
			{"id": "fine", "name": "Fine", "affixes": 2, "weight": 1, "worth": 3},
		],
	}


static func table() -> GearTable:
	return GearTable.read(data(), DefinitionReader.new())


static func thing(base: StringName, stats: Dictionary, rarity: StringName = &"plain") -> Dictionary:
	return {
		"base": base,
		"slot": table().base(base)["slot"],
		"rarity": rarity,
		"level": 1,
		"stats": stats,
	}


func test_a_table_is_read_and_looked_up() -> void:
	var reader := DefinitionReader.new()
	var read := GearTable.read(data(), reader)
	check(not reader.has_problems(), str(reader.problems()))
	check_eq(read.base(&"coat")["slot"], &"armour")
	check(read.base(&"none").is_empty())
	check_eq(read.rarity_rank(&"fine"), 1)
	check_eq(read.rarity_rank(&"none"), -1)
	check_eq(read.affix(&"hale")["stat"], &"life")
	check_eq(read.rarity(&"fine")["affixes"], 2)


func test_a_bad_table_says_what_is_wrong_and_where() -> void:
	var bad := data()
	bad["bases"][0]["slot"] = "hat"
	bad["bases"].remove_at(1)
	bad["affixes"][0]["stat"] = "luck"
	bad["rarities"].append(bad["rarities"][0].duplicate())
	var reader := DefinitionReader.new()
	GearTable.read(bad, reader)
	var problems := "\n".join(reader.problems())
	check(problems.contains("bases[0]: slot"), problems)
	check(problems.contains("affixes[0]: stat"), problems)
	check(problems.contains("rarities[2]: duplicate id 'plain'"), problems)
	check(problems.contains("bases: there must be something for the armour slot"), problems)


func test_a_thing_is_made_from_a_base_and_its_rarity() -> void:
	var gear := table()
	var rng := SeededRng.new(5)
	var plain := GearItems.roll(gear, rng, 1, &"weapon", &"")
	check_eq(plain["slot"], &"weapon")
	check_eq(plain["stats"][&"damage"], 5)
	var fine := GearItems.roll(gear, rng, 3, &"armour", &"fine")
	check_eq(fine["rarity"], &"fine", "at least as good as asked")
	check_eq(fine["level"], 3)
	check_eq(fine["stats"][&"haste"], 100, "both the affixes there are, each once")
	check(fine["stats"][&"life"] >= 20 and fine["stats"][&"life"] <= 30, "grown by its level")
	check(GearItems.score(fine) > GearItems.score(plain))
	check(GearItems.worth(gear, fine) > GearItems.worth(gear, plain) * 2)
	var slots := {}
	var fines := 0
	for count in 200:
		var made := GearItems.roll(gear, rng, 1)
		slots[made["slot"]] = true
		fines += 1 if made["rarity"] == &"fine" else 0
	check_eq(slots.size(), 3, "left to chance, every slot turns up")
	check(fines > 25 and fines < 80, "about one in four is fine: %d" % fines)
	check_eq(GearItems.roll(gear, SeededRng.new(5), 1, &"weapon", &""), plain, "the same seed")


func test_a_bag_wears_compares_and_sells() -> void:
	var bag := GearBag.create(table(), 3)
	check_near(bag.total(&"damage"), 0.0)
	check(bag.take(thing(&"sword", {&"damage": 5})))
	check(bag.take(thing(&"coat", {&"armour": 100, &"life": 20})))
	check_near(bag.compare(0), 20.0, 1e-6, "five damage, by the rule of thumb")
	check_near(bag.compare(9), 0.0)
	check(bag.equip(0).is_ok())
	check(bag.equip(0).is_ok())
	check(bag.held.is_empty())
	check_near(bag.total(&"damage"), 5.0)
	check_near(bag.total(&"life"), 20.0)
	check_eq(bag.equip(0).code(), &"no_item")
	bag.take(thing(&"sword", {&"damage": 9}))
	check_near(bag.compare(0), 16.0, 1e-6, "against the one worn")
	bag.equip(0)
	check_eq(bag.held[0]["stats"][&"damage"], 5, "the old one goes in the bag")
	check_near(bag.total(&"damage"), 9.0)
	var paid: int = bag.sell(0).value()
	check(paid >= 1 and bag.held.is_empty())
	check_eq(bag.sell(0).code(), &"no_item")
	for count in 3:
		check(bag.take(thing(&"ring", {&"crit": 5})))
	check(bag.is_full())
	check(not bag.take(thing(&"ring", {&"crit": 5})))


func test_a_bag_is_saved_and_restored_and_a_bad_one_refused() -> void:
	var bag := GearBag.create(table(), 3)
	bag.take(thing(&"sword", {&"damage": 7, &"haste": 100}, &"fine"))
	bag.take(thing(&"ring", {&"crit": 5}))
	bag.equip(0)
	var saved: Variant = JSON.parse_string(JSON.stringify(bag.to_dictionary()))
	var back := GearBag.create(table(), 3)
	var reader := DefinitionReader.new()
	back.restore(saved, reader)
	check(not reader.has_problems(), str(reader.problems()))
	check_eq(back.to_dictionary(), bag.to_dictionary())
	check_eq(back.worn[&"weapon"]["rarity"], &"fine")
	var bad: Dictionary = saved.duplicate(true)
	bad["worn"] = {
		"charm": saved["worn"]["weapon"], "weapon": {"base": "cannon", "rarity": "plain"}
	}
	bad["bag"] = [{"base": "ring", "rarity": "plain", "level": 1, "stats": {"luck": 3}}, 5]
	bad["bag"].append_array([saved["bag"][0], saved["bag"][0]])
	reader = DefinitionReader.new()
	back.restore(bad, reader, "save")
	var problems := "\n".join(reader.problems())
	check(problems.contains("save.worn.charm: is worn in the wrong place"), problems)
	check(problems.contains("save.worn.weapon: is not a thing this game has"), problems)
	check(problems.contains("save.bag[0]: 'luck' is not a stat"), problems)
	check(problems.contains("save.bag[1]"), problems)
	check(problems.contains("save.bag: holds more than the bag can"), problems)
