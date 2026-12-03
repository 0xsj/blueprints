class_name GearSheet
extends RefCounted
## The bag as a sheet: the gold, what is worn in each slot, and each thing
## carried with what it adds, whether it is better or worse than what is
## worn in its slot, and Wear and Sell. Add [member sheet] to the HUD and
## keep this object. It shows what it is given and reports presses; it
## changes nothing itself. The contract is contracts/behavior/gear.md.

signal equip_pressed(index: int)
signal sell_pressed(index: int)

const WIDTH := 940
const _LIST_HEIGHT := 300
## How each stat of a thing is written, in English, to be translated.
const STAT_WORDS := {
	&"damage": "+%d damage",
	&"life": "+%d life",
	&"armour": "+%d armour",
	&"crit": "+%d%% crit",
	&"haste": "+%d%% haste",
	&"leech": "+%d life a hit",
	&"speed": "+%d%% speed",
	&"cooldown": "-%d%% cooldown",
}
const SLOT_WORDS := {&"weapon": "Weapon", &"armour": "Armour", &"charm": "Charm"}

var sheet: UiSheet

var _gold: Label
var _worn: Label
var _list: VBoxContainer
var _empty: Label
var _equip_buttons: Array[Button] = []
var _sell_buttons: Array[Button] = []


func _init(theme: Theme) -> void:
	sheet = UiSheet.create(theme, WIDTH, "Bag")
	_gold = UiParts.small_label()
	_gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sheet.content.add_child(_gold)
	_worn = UiParts.small_label()
	_worn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_worn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	sheet.content.add_child(_worn)
	_list = sheet.add_snug_list(_LIST_HEIGHT)
	_empty = UiParts.small_label("There is nothing in the bag.")
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sheet.content.add_child(_empty)
	sheet.add_close_button("Close")


## Opens the sheet, or shows it again after something in the bag changed.
func open(bag: GearBag, gold: int) -> void:
	_gold.text = sheet.tr("Gold: %d") % gold
	var wearing := PackedStringArray()
	for slot in GearTable.SLOTS:
		var on: Dictionary = bag.worn.get(slot, {})
		var what := sheet.tr("nothing") if on.is_empty() else describe(bag.table, on)
		wearing.append("%s: %s" % [sheet.tr(SLOT_WORDS[slot]), what])
	_worn.text = "\n".join(wearing)
	UiParts.clear(_list)
	_equip_buttons.clear()
	_sell_buttons.clear()
	for index in bag.held.size():
		_add_row(bag, index)
	_empty.visible = bag.held.is_empty()
	sheet.open()


func close() -> void:
	sheet.close()


func is_open() -> bool:
	return sheet.visible


func equip_button(index: int) -> Button:
	return _equip_buttons[index] if index >= 0 and index < _equip_buttons.size() else null


func sell_button(index: int) -> Button:
	return _sell_buttons[index] if index >= 0 and index < _sell_buttons.size() else null


## What the sheet says is worn, a line to a slot, for a test to read.
func worn_text() -> String:
	return _worn.text


## A thing's name and what it adds, as one line.
func describe(table: GearTable, item: Dictionary) -> String:
	return "%s (%s)" % [item_name(table, item), stats_text(item)]


func item_name(table: GearTable, item: Dictionary) -> String:
	# Named, not numbered, so a language that puts the kind first can.
	var named := {
		"rarity": sheet.tr(table.rarity(item["rarity"])["name"]),
		"base": sheet.tr(table.base(item["base"])["name"]),
	}
	return sheet.tr("{rarity} {base}").format(named)


func stats_text(item: Dictionary) -> String:
	var parts := PackedStringArray()
	for stat in GearTable.STATS:
		if (item["stats"] as Dictionary).has(stat):
			parts.append(sheet.tr(STAT_WORDS[stat]) % int(item["stats"][stat]))
	return ", ".join(parts)


func _add_row(bag: GearBag, index: int) -> void:
	var item := bag.held[index]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_list.add_child(row)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	var heading := UiParts.small_label(item_name(bag.table, item))
	heading.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var tint: Color = bag.table.rarity(item["rarity"])["color"]
	heading.add_theme_color_override("font_color", tint.darkened(0.45))
	words.add_child(heading)
	var better := bag.compare(index)
	var mark := "Better" if better > 0.0 else ("Worse" if better < 0.0 else "The same")
	var about := UiParts.small_label("%s  ·  %s" % [stats_text(item), sheet.tr(mark)])
	about.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	about.add_theme_font_size_override("font_size", 20)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(about)
	var equip := UiTheme.button("Wear", 150)
	equip.custom_minimum_size.y = 72
	equip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	equip.pressed.connect(equip_pressed.emit.bind(index))
	row.add_child(equip)
	_equip_buttons.append(equip)
	var price := GearItems.worth(bag.table, item)
	var sell := UiTheme.button(sheet.tr("Sell  ·  %d") % price, 190)
	sell.custom_minimum_size.y = 72
	sell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sell.pressed.connect(sell_pressed.emit.bind(index))
	row.add_child(sell)
	_sell_buttons.append(sell)
