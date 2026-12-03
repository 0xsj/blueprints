extends TestCase

const Small := preload("res://tests/test_crawl_definitions.gd")


func _thing(base: StringName, stats: Dictionary, rarity: StringName = &"plain") -> Dictionary:
	var content := Small.content()
	return {
		"base": base,
		"slot": content.gear.base(base)["slot"],
		"rarity": rarity,
		"level": 1,
		"stats": stats,
	}


func test_a_thing_is_made_from_a_base_and_its_rarity() -> void:
	var content := Small.content()
	var rng := SeededRng.new(5)
	var plain := GearItems.roll(content.gear, rng, 1, &"weapon", &"")
	check_eq(plain["slot"], &"weapon")
	check_eq(plain["base"], &"sword")
	check_eq(plain["stats"][&"damage"], 5)
	var fine := GearItems.roll(content.gear, rng, 3, &"armour", &"fine")
	check_eq(fine["rarity"], &"fine", "at least as good as asked")
	check_eq(fine["level"], 3)
	check_eq(fine["stats"][&"armour"], 100)
	check_eq(fine["stats"][&"haste"], 100, "both the affixes there are, each once")
	check(fine["stats"][&"life"] >= 20 and fine["stats"][&"life"] <= 30, "and grown by its level")
	check(GearItems.score(fine) > GearItems.score(plain))
	check(GearItems.worth(content.gear, fine) > GearItems.worth(content.gear, plain) * 2)
	var slots := {}
	var rare := 0
	for count in 200:
		var made := GearItems.roll(content.gear, rng, 1)
		slots[made["slot"]] = true
		rare += 1 if made["rarity"] == &"fine" else 0
	check_eq(slots.size(), 3, "left to chance, every slot turns up")
	check(rare > 25 and rare < 80, "about one in four is fine: %d" % rare)
	var again := SeededRng.new(5)
	check_eq(
		GearItems.roll(content.gear, again, 1, &"weapon", &""),
		plain,
		"the same seed makes the same"
	)


func test_what_is_worn_adds_to_the_hero() -> void:
	var hero := CrawlHero.create(Small.content())
	check_near(hero.stat(&"damage"), 10.0)
	check_near(hero.max_life(), 100.0)
	check_near(hero.armour_share(), 1.0)
	check(hero.take(_thing(&"sword", {&"damage": 5})))
	check(hero.take(_thing(&"coat", {&"armour": 100, &"life": 20})))
	check_near(hero.compare(0), 20.0, 1e-6, "five damage, by the rule of thumb")
	check_near(hero.compare(9), 0.0)
	check(hero.equip(0).is_ok())
	check(hero.equip(0).is_ok())
	check(hero.bag.is_empty())
	check_near(hero.stat(&"damage"), 15.0)
	check_near(hero.max_life(), 120.0)
	check_near(hero.armour_share(), 0.5, 1e-9, "a hundred armour halves a blow")
	check_eq(hero.equip(0).code(), &"no_item")
	hero.take(_thing(&"sword", {&"damage": 9}))
	check_near(hero.compare(0), 16.0, 1e-6, "against the one worn")
	hero.equip(0)
	check_eq(hero.bag.size(), 1, "the old one goes in the bag")
	check_eq(hero.bag[0]["stats"][&"damage"], 5)
	check_near(hero.stat(&"damage"), 19.0)
	var paid: int = hero.sell(0).value()
	check(paid >= 1)
	check_eq(hero.gold, paid)
	check_eq(hero.sell(0).code(), &"no_item")


func test_the_bag_holds_only_so_much() -> void:
	var hero := CrawlHero.create(Small.content())
	for count in 3:
		check(hero.take(_thing(&"ring", {&"crit": 5})))
	check(hero.bag_is_full())
	check(not hero.take(_thing(&"ring", {&"crit": 5})))
	check_eq(hero.bag.size(), 3)


func test_xp_raises_the_level_up_to_the_most() -> void:
	var hero := CrawlHero.create(Small.content())
	check_eq(hero.xp_needed(), 10)
	check_eq(hero.gain_xp(9), 0)
	check_near(hero.xp_share(), 0.9)
	check_eq(hero.gain_xp(1), 1)
	check_eq(hero.level, 2)
	check_eq(hero.xp, 0)
	check_near(hero.stat(&"damage"), 12.0)
	check_near(hero.max_life(), 110.0)
	check_eq(hero.gain_xp(60), 2, "twenty and forty: two levels at once")
	check_eq(hero.level, 4)
	check_eq(hero.gain_xp(1000), 0, "and no further than the most")
	check_eq(hero.xp, 0)
	check_eq(hero.gain_xp(-5), 0)


func test_the_way_down_goes_round_and_gets_more_dangerous() -> void:
	var hero := CrawlHero.create(Small.content())
	check_eq(hero.danger(), 1)
	check_eq(hero.floors_down(), 1)
	check(not hero.descend())
	check_eq(hero.floor_index, 1)
	check_eq(hero.danger(), 3)
	check(hero.descend(), "that was the last floor")
	check_eq([hero.floor_index, hero.depth], [0, 1])
	check_eq(hero.danger(), 3, "the first floor again, two more dangerous")
	check_eq(hero.floors_down(), 3)


func test_a_hero_is_saved_and_restored() -> void:
	var content := Small.content()
	var hero := CrawlHero.create(content)
	hero.gain_xp(15)
	hero.gold = 77
	hero.descend()
	hero.kills = 9
	hero.deaths = 2
	hero.take(_thing(&"sword", {&"damage": 7, &"haste": 100}, &"fine"))
	hero.take(_thing(&"ring", {&"crit": 5}))
	hero.equip(0)
	var saved: Variant = JSON.parse_string(JSON.stringify(hero.to_dictionary()))
	var back: CrawlHero = CrawlHero.restore(content, saved).value()
	check_eq(back.to_dictionary(), hero.to_dictionary())
	check_eq([back.level, back.xp, back.gold, back.floor_index, back.kills], [2, 5, 77, 1, 9])
	check_near(back.stat(&"damage"), hero.stat(&"damage"))
	check_eq(back.worn[&"weapon"]["rarity"], &"fine")
	check_eq(back.bag[0]["slot"], &"charm")


func test_a_save_that_does_not_fit_is_refused() -> void:
	var content := Small.content()
	var hero := CrawlHero.create(content)
	hero.take(_thing(&"sword", {&"damage": 7}))
	hero.equip(0)
	var good := hero.to_dictionary()
	var bad := good.duplicate(true)
	bad["level"] = 99
	bad["floor"] = 7
	bad["worn"]["weapon"]["base"] = "cannon"
	bad["bag"] = [{"base": "ring", "rarity": "plain", "level": 1, "stats": {"luck": 3}}, 5]
	var refused := CrawlHero.restore(content, bad)
	check_eq(refused.code(), &"save_incompatible")
	var problems := "\n".join(refused.details()["problems"])
	check(problems.contains("save: level"), problems)
	check(problems.contains("save: floor"), problems)
	check(problems.contains("save.worn.weapon: is not a thing this game has"), problems)
	check(problems.contains("save.bag[0]: 'luck' is not a stat"), problems)
	check(problems.contains("save.bag[1]"), problems)
	bad = good.duplicate(true)
	bad["worn"] = {"charm": bad["worn"]["weapon"]}
	problems = "\n".join(CrawlHero.restore(content, bad).details()["problems"])
	check(problems.contains("save.worn.charm: is worn in the wrong place"), problems)
	bad = good.duplicate(true)
	bad["bag"] = [good["worn"]["weapon"], good["worn"]["weapon"], good["worn"]["weapon"]]
	bad["bag"].append(good["worn"]["weapon"])
	problems = "\n".join(CrawlHero.restore(content, bad).details()["problems"])
	check(problems.contains("save.bag: holds more than the bag can"), problems)
