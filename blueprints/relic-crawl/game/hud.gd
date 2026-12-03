class_name CrawlHud
extends CanvasLayer
## The on-screen parts for a wide screen: the floor, the hero's life, xp,
## level and gold at the top left; a stick under the left thumb; round
## pads under the right for a blow, the two skills, a potion and the bag;
## and the boss's life along the bottom while it is awake. A sheet shows
## the bag, and another says how a floor went. The scene reads the
## touches and asks the pads what they cover. It shows what it is given
## and reports presses through signals; it holds no game state.

signal equip_pressed(index: int)
signal sell_pressed(index: int)
## The player pressed the one button that goes on from the sheet at the
## end of a floor, or asked for the bag from there.
signal go_on_pressed
signal bag_pressed
## A sheet opened or closed. While one is open it covers the game, and
## the shell's pause button is put away.
signal sheet_shown(open: bool)

const ATTACK := &"attack"
const POTION := &"potion"
const BAG := &"bag"
const _MARGIN := 20
const _SIDE_WIDTH := 330
const _WORD_SECONDS := 1.2
const _LIFE := Color("#c8402f")
const _XP := Color("#3a86d9")
## How each stat of a thing is written, in English, to be translated.
const _STAT_WORDS := {
	&"damage": "+%d damage",
	&"life": "+%d life",
	&"armour": "+%d armour",
	&"crit": "+%d%% crit",
	&"haste": "+%d%% haste",
	&"leech": "+%d life a hit",
	&"speed": "+%d%% speed",
	&"cooldown": "-%d%% cooldown",
}
const _SLOT_WORDS := {&"weapon": "Weapon", &"armour": "Armour", &"charm": "Charm"}

var stick: ThumbStick

var _root: MarginContainer
var _layer: Control
var _floor: Label
var _life: ProgressBar
var _life_text: Label
var _xp: ProgressBar
var _facts: Label
var _word: Label
var _word_left := 0.0
var _boss: VBoxContainer
var _boss_name: Label
var _boss_life: ProgressBar
var _pads: Array[CrawlPad] = []
var _bag: UiSheet
var _bag_gold: Label
var _bag_worn: Label
var _bag_list: VBoxContainer
var _bag_empty: Label
var _equip_buttons: Array[Button] = []
var _sell_buttons: Array[Button] = []
var _end: UiSheet
var _end_body: Label
var _end_go: Button
var _overlay: UiSheet
var _overlay_body: Label


func _ready() -> void:
	var theme := UiTheme.build()
	stick = ThumbStick.new()
	add_child(stick)
	_root = MarginContainer.new()
	_root.theme = theme
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_layer = Control.new()
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_layer)
	_build_status()
	_build_boss()
	_word = UiParts.outlined_label(48)
	_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(_word)
	_build_bag(theme)
	_end = UiSheet.create(theme, 640)
	add_child(_end)
	_end_body = Label.new()
	_end_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_end.content.add_child(_end_body)
	_end_go = UiTheme.button("")
	_end_go.pressed.connect(go_on_pressed.emit)
	_end.content.add_child(_end_go)
	var bag := UiTheme.button("Bag")
	bag.pressed.connect(bag_pressed.emit)
	_end.content.add_child(bag)
	_overlay = UiSheet.create(theme, 720)
	add_child(_overlay)
	_overlay_body = Label.new()
	_overlay_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_body.custom_minimum_size = Vector2(520, 0)
	_overlay_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overlay.content.add_child(_overlay_body)
	SafeArea.follow(_root, _MARGIN)
	_layer.resized.connect(_place)
	_place()


## Makes the pads: one for a blow, one for each skill, one for a potion
## and one for the bag.
func build_pads(content: CrawlDefinitions) -> void:
	for pad in _pads:
		pad.free()
	_pads.clear()
	_add_pad(ATTACK, "Attack", 78.0)
	for index in content.skills.size():
		_add_pad(skill_id(index), content.skills[index]["name"], 52.0)
	_add_pad(POTION, "", 48.0)
	_add_pad(BAG, "", 48.0)
	_place()


## The id of the pad for the skill at this place.
static func skill_id(index: int) -> StringName:
	return StringName("skill_%d" % index)


## Shows the floor and the hero as they are now.
func show_state(run: CrawlRun) -> void:
	var hero := run.hero
	_floor.text = tr("Floor %d  ·  %s") % [hero.floors_down(), tr(run.described["name"])]
	_life.max_value = hero.max_life()
	_life.value = run.life
	_life_text.text = "%d / %d" % [ceili(run.life), int(hero.max_life())]
	_xp.value = hero.xp_share()
	_facts.text = tr("Level %d  ·  Gold: %d") % [hero.level, hero.gold]
	for pad in _pads:
		if pad.id == POTION:
			pad.set_text(tr("Potion: %d") % run.potions)
			pad.share = 1.0 if run.potions <= 0 else 0.0
		elif pad.id == BAG:
			pad.set_text(tr("Bag: %d") % hero.bag.size())
	for index in run.content.skills.size():
		var pad := pad_of(skill_id(index))
		if pad != null:
			pad.share = run.skill_wait(index)
	var boss := run.boss()
	_boss.visible = not boss.is_empty() and boss["state"] != &"asleep"
	if _boss.visible:
		_boss_name.text = run.content.enemy(boss["kind"])["name"]
		_boss_life.max_value = boss["full"]
		_boss_life.value = boss["life"]


## Says something large for a moment: English, translated as it is shown,
## or text already put together when [param made] is true.
func say(text: String, made: bool = false) -> void:
	_word.auto_translate_mode = (
		Node.AUTO_TRANSLATE_MODE_DISABLED if made else Node.AUTO_TRANSLATE_MODE_INHERIT
	)
	_word.text = text
	_word_left = _WORD_SECONDS


func word() -> String:
	return _word.text


## The pad with this id, or null.
func pad_of(id: StringName) -> CrawlPad:
	for pad in _pads:
		if pad.id == id:
			return pad
	return null


## The id of the pad a point of the screen is on, or nothing.
func pad_at(point: Vector2) -> StringName:
	for pad in _pads:
		if pad.covers(point):
			return pad.id
	return &""


## Whether a point of the screen is the stick's to take: the left of it,
## and on no pad.
func is_stick_side(point: Vector2) -> bool:
	return point.x < get_viewport().get_visible_rect().size.x * 0.5 and pad_at(point) == &""


## Shows a pad as held or let go.
func hold(id: StringName, held: bool) -> void:
	var pad := pad_of(id)
	if pad != null:
		pad.held = held


func boss_shown() -> bool:
	return _boss.visible


## Opens the bag, or shows it again after something in it changed.
func open_bag(hero: CrawlHero) -> void:
	_bag_gold.text = tr("Gold: %d") % hero.gold
	var wearing := PackedStringArray()
	for slot in CrawlDefinitions.SLOTS:
		var held: Dictionary = hero.worn.get(slot, {})
		var what := tr("nothing") if held.is_empty() else describe(hero.content, held)
		wearing.append("%s: %s" % [tr(_SLOT_WORDS[slot]), what])
	_bag_worn.text = "\n".join(wearing)
	UiParts.clear(_bag_list)
	_equip_buttons.clear()
	_sell_buttons.clear()
	for index in hero.bag.size():
		_add_row(hero, index)
	_bag_empty.visible = hero.bag.is_empty()
	var was_open := sheet_open()
	_end.visible = false
	_bag.open()
	if not was_open:
		sheet_shown.emit(true)


## Says how a floor went, with one button to go on by. [param title] and
## [param go] are English, translated as they are shown.
func open_end(title: String, body: String, go: String) -> void:
	var was_open := sheet_open()
	_bag.visible = false
	_end.set_title(title)
	_end_body.text = body
	_end_go.text = go
	_end.open()
	if not was_open:
		sheet_shown.emit(true)


func close_sheets() -> void:
	var was_open := sheet_open()
	_bag.visible = false
	_end.visible = false
	if was_open:
		sheet_shown.emit(false)


func sheet_open() -> bool:
	return _bag.visible or _end.visible


func bag_open() -> bool:
	return _bag.visible


func end_open() -> bool:
	return _end.visible


func end_title() -> String:
	return _end.title()


func end_text() -> String:
	return _end_body.text


func go_button() -> Button:
	return _end_go


func equip_button(index: int) -> Button:
	return _equip_buttons[index] if index >= 0 and index < _equip_buttons.size() else null


func sell_button(index: int) -> Button:
	return _sell_buttons[index] if index >= 0 and index < _sell_buttons.size() else null


func worn_text() -> String:
	return _bag_worn.text


## A thing's name and what it adds, as one line.
func describe(content: CrawlDefinitions, item: Dictionary) -> String:
	return "%s (%s)" % [item_name(content, item), stats_text(item)]


func item_name(content: CrawlDefinitions, item: Dictionary) -> String:
	var rarity := content.rarity(item["rarity"])
	# Named, not numbered, so a language that puts the kind first can.
	var named := {"rarity": tr(rarity["name"]), "base": tr(content.base(item["base"])["name"])}
	return tr("{rarity} {base}").format(named)


func stats_text(item: Dictionary) -> String:
	var parts := PackedStringArray()
	for stat in CrawlDefinitions.STATS:
		if (item["stats"] as Dictionary).has(stat):
			parts.append(tr(_STAT_WORDS[stat]) % int(item["stats"][stat]))
	return ", ".join(parts)


## Says that the game could not start, in place of everything else.
func show_error(message: String) -> void:
	_overlay.set_title("Something went wrong")
	_overlay_body.text = message
	_overlay.visible = true


## True while an error is up.
func overlay_open() -> bool:
	return _overlay.visible


func _process(delta: float) -> void:
	if _word_left > 0.0:
		_word_left -= delta
		if _word_left <= 0.0:
			_word.text = ""


func _add_pad(id: StringName, text: String, radius: float) -> void:
	var pad := CrawlPad.new(id, text, radius)
	_layer.add_child(pad)
	_pads.append(pad)


## Puts the pads in an arc under the right thumb, the bag under the pause
## button, and the boss's life along the bottom.
func _place() -> void:
	if _layer == null:
		return
	var room := _layer.size
	var corner := room - Vector2(98.0, 98.0)
	var spots := {ATTACK: corner, BAG: Vector2(room.x - 48.0, 170.0)}
	spots[skill_id(0)] = corner + Vector2(-152.0, 34.0)
	spots[skill_id(1)] = corner + Vector2(-112.0, -112.0)
	spots[POTION] = corner + Vector2(26.0, -158.0)
	for pad in _pads:
		if spots.has(pad.id):
			pad.centre_at(spots[pad.id])
	_boss.position = Vector2((room.x - _boss.size.x) / 2.0 - 60.0, room.y - _boss.size.y - 6.0)
	_word.position = Vector2(0.0, room.y * 0.2)
	_word.size = Vector2(room.x, 70.0)


func _build_status() -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = _SIDE_WIDTH
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	_floor = UiParts.small_label()
	box.add_child(_floor)
	_life = UiParts.meter(22)
	_life.add_theme_stylebox_override("fill", UiTheme.box(_LIFE, 8, 0))
	box.add_child(_life)
	_life_text = UiParts.small_label()
	_life_text.add_theme_font_size_override("font_size", 16)
	_life_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_life_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	_life_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_life.add_child(_life_text)
	_xp = UiParts.meter(8)
	_xp.max_value = 1.0
	_xp.add_theme_stylebox_override("fill", UiTheme.box(_XP, 4, 0))
	box.add_child(_xp)
	_facts = UiParts.small_label()
	box.add_child(_facts)


func _build_boss() -> void:
	_boss = VBoxContainer.new()
	_boss.custom_minimum_size.x = 340
	_boss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss.add_theme_constant_override("separation", 2)
	_boss.visible = false
	_layer.add_child(_boss)
	_boss_name = UiParts.outlined_label(22)
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss.add_child(_boss_name)
	_boss_life = UiParts.meter(16)
	_boss_life.add_theme_stylebox_override("fill", UiTheme.box(_LIFE, 6, 0))
	_boss.add_child(_boss_life)
	_boss.resized.connect(_place)


func _build_bag(theme: Theme) -> void:
	_bag = UiSheet.create(theme, 940, "Bag")
	add_child(_bag)
	_bag_gold = UiParts.small_label()
	_bag_gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bag.content.add_child(_bag_gold)
	_bag_worn = UiParts.small_label()
	_bag_worn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bag_worn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_bag.content.add_child(_bag_worn)
	_bag_list = _bag.add_snug_list(300)
	_bag_empty = UiParts.small_label("There is nothing in the bag.")
	_bag_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bag.content.add_child(_bag_empty)
	var close := _bag.add_close_button("Close")
	close.pressed.connect(func() -> void: sheet_shown.emit(false))


func _add_row(hero: CrawlHero, index: int) -> void:
	var item := hero.bag[index]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_bag_list.add_child(row)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	var better := hero.compare(index)
	var heading := UiParts.small_label(item_name(hero.content, item))
	heading.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	heading.add_theme_color_override(
		"font_color", (hero.content.rarity(item["rarity"])["color"] as Color).darkened(0.45)
	)
	words.add_child(heading)
	var mark := tr("Better") if better > 0.0 else (tr("Worse") if better < 0.0 else tr("The same"))
	var about := UiParts.small_label("%s  ·  %s" % [stats_text(item), mark])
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
	var sell := UiTheme.button(tr("Sell  ·  %d") % CrawlItems.worth(hero.content, item), 190)
	sell.custom_minimum_size.y = 72
	sell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sell.pressed.connect(sell_pressed.emit.bind(index))
	row.add_child(sell)
	_sell_buttons.append(sell)
