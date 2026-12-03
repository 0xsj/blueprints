extends TestCase

const Gear := preload("res://addons/gear/tests/test_gear.gd")


func _open(bag: GearBag, gold: int = 40) -> GearSheet:
	var made := GearSheet.new(UiTheme.build())
	SceneHarness.add(made.sheet)
	made.open(bag, gold)
	return made


func _labels(control: Control) -> Array:
	return control.find_children("*", "Label", true, false).map(
		func(label: Label) -> String: return label.text
	)


func test_the_sheet_lists_what_is_worn_and_carried() -> void:
	var bag := GearBag.create(Gear.table(), 5)
	bag.take(Gear.thing(&"sword", {&"damage": 5}))
	bag.equip(0)
	bag.take(Gear.thing(&"sword", {&"damage": 9, &"crit": 4}, &"fine"))
	bag.take(Gear.thing(&"sword", {&"damage": 2}))
	bag.take(Gear.thing(&"ring", {&"cooldown": 6}))
	var made := _open(bag)
	check(made.is_open())
	var labels := _labels(made.sheet)
	check(labels.has("Gold: 40"), str(labels))
	check(made.worn_text().contains("Weapon: Plain Sword (+5 damage)"), made.worn_text())
	check(made.worn_text().contains("Armour: nothing"), made.worn_text())
	check(labels.has("Fine Sword"), str(labels))
	check(labels.has("+9 damage, +4% crit  ·  Better"), str(labels))
	check(labels.has("+2 damage  ·  Worse"), str(labels))
	check(labels.has("-6% cooldown  ·  Better"), str(labels))
	check(made.equip_button(2) != null and made.equip_button(3) == null)
	check_eq(made.sell_button(0).text, "Sell  ·  %d" % GearItems.worth(bag.table, bag.held[0]))
	made.close()
	check(not made.is_open())
	made.sheet.free()


func test_presses_are_reported_and_the_sheet_changes_nothing() -> void:
	var bag := GearBag.create(Gear.table(), 5)
	bag.take(Gear.thing(&"sword", {&"damage": 5}))
	bag.take(Gear.thing(&"ring", {&"crit": 5}))
	var made := _open(bag)
	var pressed: Array = []
	made.equip_pressed.connect(func(index: int) -> void: pressed.append([&"wear", index]))
	made.sell_pressed.connect(func(index: int) -> void: pressed.append([&"sell", index]))
	made.equip_button(1).pressed.emit()
	made.sell_button(0).pressed.emit()
	check_eq(pressed, [[&"wear", 1], [&"sell", 0]])
	check_eq(bag.held.size(), 2, "the owner does the wearing and selling")
	# Shown again from inside a press, as an owner does.
	made.equip_pressed.connect(
		func(index: int) -> void:
			bag.equip(index)
			made.open(bag, 0)
	)
	made.equip_button(0).pressed.emit()
	check(made.equip_button(1) == null, "one row is left, and no stale button beside it")
	bag.sell(0)
	made.open(bag, 9)
	var empty := made.sheet.find_children("*", "Label", true, false).filter(
		func(label: Label) -> bool: return label.text == "There is nothing in the bag."
	)
	check(empty.size() == 1 and (empty[0] as Label).visible)
	# The functions above hold the sheet they are connected to; let it go.
	for held: Dictionary in made.equip_pressed.get_connections():
		made.equip_pressed.disconnect(held["callable"])
	made.sheet.free()


func test_the_addon_translates_what_it_says() -> void:
	var translation := load("res://addons/gear/locale/es.po") as Translation
	check(translation != null)
	var source := TranslationCheck.source_of(["res://addons/gear"])
	check_eq(TranslationCheck.unused(translation, source), [] as Array[String])
	check_eq(TranslationCheck.broken(translation), [] as Array[String])
	for words: String in GearSheet.STAT_WORDS.values() + GearSheet.SLOT_WORDS.values():
		check(not String(translation.get_message(words)).is_empty(), "a word for '%s'" % words)
