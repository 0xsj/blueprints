class_name RealmHud
extends CanvasLayer
## The on-screen parts for a wide screen: life, xp, level and gold at the
## top left, and under them the quest in hand, what it asks next and how
## far off that is; a stick under the left thumb; round pads under the
## right for a blow, two skills and a potion, one that appears when there
## is someone to speak to or something to gather, and the bag and the
## journal under the pause button. Sheets show what a person says, the
## journal, the bag, and what became of a fallen hero. The scene reads
## the touches and asks the pads what they cover. It shows what it is
## given and reports presses through signals; it holds no game state.

signal equip_pressed(index: int)
signal sell_pressed(index: int)
## The player pressed the button on the sheet a fallen hero is shown.
signal wake_pressed
## A sheet opened or closed. While one is open it covers the game.
signal sheet_shown(open: bool)

const ATTACK := &"attack"
const POTION := &"potion"
const BAG := &"bag"
const JOURNAL := &"journal"
const ACT := &"act"
const _MARGIN := 20
const _SIDE_WIDTH := 340
const _WORD_SECONDS := 1.6
const _LIFE := Color("#c8402f")
const _XP := Color("#3a86d9")

var stick: ThumbStick

var _root: MarginContainer
var _layer: Control
var _life: ProgressBar
var _life_text: Label
var _xp: ProgressBar
var _facts: Label
var _tracker: PanelContainer
var _quest: Label
var _step: Label
var _word: Label
var _word_left := 0.0
var _pads: Array[ThumbPad] = []
var _bag: GearSheet
var _talk: UiSheet
var _talk_body: Label
var _talk_name: Label
var _journal: UiSheet
var _journal_body: Label
var _fallen: UiSheet
var _fallen_body: Label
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
	_word = UiParts.outlined_label(44)
	_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_layer.add_child(_word)
	_bag = GearSheet.new(theme)
	add_child(_bag.sheet)
	_bag.equip_pressed.connect(equip_pressed.emit)
	_bag.sell_pressed.connect(sell_pressed.emit)
	_talk = UiSheet.create(theme, 700)
	add_child(_talk)
	_talk_name = Label.new()
	_talk_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiTheme.make_title(_talk_name, 34)
	_talk.content.add_child(_talk_name)
	_talk_body = _add_body(_talk)
	_talk.add_close_button("OK")
	_journal = UiSheet.create(theme, 760, "Journal")
	add_child(_journal)
	_journal_body = _add_body(_journal)
	_journal_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_journal.add_close_button("Close")
	_fallen = UiSheet.create(theme, 640, "You fell")
	add_child(_fallen)
	_fallen_body = Label.new()
	_fallen_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fallen_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fallen.content.add_child(_fallen_body)
	var wake := UiTheme.button("Wake")
	wake.pressed.connect(wake_pressed.emit)
	_fallen.content.add_child(wake)
	for sheet: UiSheet in [_bag.sheet, _talk, _journal]:
		sheet.closed.connect(sheet_shown.emit.bind(false))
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


## Makes the pads: a blow, each skill, a potion, the bag, the journal,
## and the one for whoever or whatever is near.
func build_pads(content: RealmDefinitions) -> void:
	for pad in _pads:
		pad.free()
	_pads.clear()
	_add_pad(ATTACK, "Attack", 78.0)
	for index in content.skills.size():
		_add_pad(skill_id(index), content.skills[index]["name"], 52.0)
	_add_pad(POTION, "", 48.0)
	_add_pad(ACT, "", 56.0)
	_add_pad(BAG, "", 46.0)
	_add_pad(JOURNAL, "Journal", 46.0)
	pad_of(ACT).visible = false
	_place()


static func skill_id(index: int) -> StringName:
	return StringName("skill_%d" % index)


## Shows the hero, their quest and what is near as they are now.
func show_state(run: RealmRun) -> void:
	var hero := run.hero
	_life.max_value = hero.max_life()
	_life.value = run.life
	_life_text.text = "%d / %d" % [ceili(run.life), int(hero.max_life())]
	_xp.value = hero.xp_share()
	_facts.text = tr("Level %d  ·  Gold: %d") % [hero.level, hero.gold]
	pad_of(POTION).set_text(tr("Potion: %d") % hero.potions)
	pad_of(POTION).share = 1.0 if hero.potions <= 0 else 0.0
	pad_of(BAG).set_text(tr("Bag: %d") % hero.gear.held.size())
	for index in run.content.skills.size():
		var pad := pad_of(skill_id(index))
		if pad != null:
			pad.share = run.skill_wait(index)
	var near := run.nearby()
	var act := pad_of(ACT)
	act.visible = not near.is_empty() and not run.is_dead
	if act.visible:
		act.set_text("Talk" if near["kind"] == &"npc" else "Gather")
	_show_tracker(run)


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


func pad_of(id: StringName) -> ThumbPad:
	for pad in _pads:
		if pad.id == id:
			return pad
	return null


func pad_at(point: Vector2) -> StringName:
	for pad in _pads:
		if pad.covers(point):
			return pad.id
	return &""


## Whether a point of the screen is the stick's to take: the left of it,
## and on no pad.
func is_stick_side(point: Vector2) -> bool:
	return point.x < get_viewport().get_visible_rect().size.x * 0.45 and pad_at(point) == &""


func hold(id: StringName, held: bool) -> void:
	var pad := pad_of(id)
	if pad != null:
		pad.held = held


## The quest in hand and what it asks next, as the tracker has them.
func quest_text() -> String:
	return _quest.text if _tracker.visible else ""


func step_text() -> String:
	return _step.text if _tracker.visible else ""


func open_bag(hero: RealmHero) -> void:
	_open(_bag.sheet)
	_bag.open(hero.gear, hero.gold)


## Shows what a person said, under their name, and what came of it.
func open_talk(who: String, said: String) -> void:
	_open(_talk)
	_talk_name.text = who
	_talk_body.text = said
	_talk.open()


## Shows the journal: each quest in hand with how far each step has got,
## and how much of the island has been found and done.
func open_journal(run: RealmRun) -> void:
	_open(_journal)
	var content := run.content
	var journal := run.hero.journal
	var lines := PackedStringArray()
	for id in journal.active_ids():
		var quest := content.quest(id)
		lines.append(tr(quest["name"]))
		for index in (quest["steps"] as Array).size():
			var step: Dictionary = (quest["steps"][index] as Dictionary).duplicate()
			step["have"] = journal.progress(id, index)
			lines.append("    " + step_line(content, step))
		if journal.is_complete(id):
			lines.append("    " + tr("Return to %s") % tr(content.npc(quest["giver"])["name"]))
	if journal.active.is_empty():
		lines.append(tr("No quest in hand."))
	lines.append("")
	lines.append(tr("Quests done: %d of %d") % [journal.done.size(), content.quest_ids.size()])
	lines.append(tr("Places found: %d of %d") % [run.hero.found.size(), content.place_ids.size()])
	_journal_body.text = "\n".join(lines)
	_journal.open()


## Says that the hero fell, and where they will wake.
func open_fallen(where: String) -> void:
	_open(_fallen)
	_fallen_body.text = tr("You will wake in %s, with everything you carry.") % tr(where)
	_fallen.open()


func close_sheets() -> void:
	var was_open := sheet_open()
	for sheet: UiSheet in [_bag.sheet, _talk, _journal, _fallen]:
		sheet.visible = false
	if was_open:
		sheet_shown.emit(false)


func sheet_open() -> bool:
	return _bag.is_open() or _talk.visible or _journal.visible or _fallen.visible


func bag_open() -> bool:
	return _bag.is_open()


func talk_open() -> bool:
	return _talk.visible


func talk_title() -> String:
	return _talk_name.text


## What the person is shown to say: nothing if the words are not on show.
func talk_text() -> String:
	return _talk_body.text if _talk_body.is_visible_in_tree() else ""


func journal_open() -> bool:
	return _journal.visible


func journal_text() -> String:
	return _journal_body.text if _journal_body.is_visible_in_tree() else ""


func fallen_open() -> bool:
	return _fallen.visible


func equip_button(index: int) -> Button:
	return _bag.equip_button(index)


func sell_button(index: int) -> Button:
	return _bag.sell_button(index)


## What a step of a quest asks, with how far it has got, as one line.
func step_line(content: RealmDefinitions, step: Dictionary) -> String:
	var target: StringName = step["target"]
	match step["kind"]:
		&"kill":
			var named := tr(content.enemy(target)["name"])
			return tr("%s: %d of %d") % [named, step["have"], step["count"]]
		&"gather":
			var named := tr(content.materials[target]["name"])
			return tr("%s: %d of %d") % [named, step["have"], step["count"]]
		&"talk":
			return tr("Speak to %s") % tr(content.npc(target)["name"])
	return tr("Find %s") % tr(content.place(target)["name"])


func show_error(message: String) -> void:
	_overlay.set_title("Something went wrong")
	_overlay_body.text = message
	_overlay.visible = true


func overlay_open() -> bool:
	return _overlay.visible


func _process(delta: float) -> void:
	if _word_left > 0.0:
		_word_left -= delta
		if _word_left <= 0.0:
			_word.text = ""


## Puts away whatever other sheet is up, and says a sheet is open.
func _open(sheet: UiSheet) -> void:
	var was_open := sheet_open()
	for other: UiSheet in [_bag.sheet, _talk, _journal, _fallen]:
		if other != sheet:
			other.visible = false
	if not was_open:
		sheet_shown.emit(true)


func _show_tracker(run: RealmRun) -> void:
	var goal := run.objective()
	_tracker.visible = not goal.is_empty()
	if goal.is_empty():
		return
	var content := run.content
	var far := int(round((goal["at"] as Vector2).distance_to(run.at)))
	var asked := ""
	if goal["quest"] == &"":
		_quest.text = tr("Someone has work for you")
		asked = tr("Speak to %s") % tr(content.npc(goal["npc"])["name"])
	else:
		_quest.text = tr(goal["text"])
		if (goal["step"] as Dictionary).is_empty():
			asked = tr("Return to %s") % tr(content.npc(goal["npc"])["name"])
		else:
			asked = step_line(content, goal["step"])
	_step.text = "%s  ·  %s" % [asked, tr("%d m") % far]


## Adds the words of a sheet to it: a label that wraps, already put
## together and so not translated again.
func _add_body(sheet: UiSheet) -> Label:
	var body := Label.new()
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	sheet.content.add_child(body)
	return body


func _add_pad(id: StringName, text: String, radius: float) -> void:
	var pad := ThumbPad.new(id, text, radius)
	_layer.add_child(pad)
	_pads.append(pad)


## Puts the pads in an arc under the right thumb, with the bag and the
## journal under the pause button.
func _place() -> void:
	if _layer == null:
		return
	var room := _layer.size
	var corner := room - Vector2(98.0, 98.0)
	var spots := {
		ATTACK: corner,
		BAG: Vector2(room.x - 48.0, 168.0),
		JOURNAL: Vector2(room.x - 150.0, 62.0),
		POTION: corner + Vector2(26.0, -158.0),
		ACT: corner + Vector2(-236.0, -86.0),
	}
	spots[skill_id(0)] = corner + Vector2(-152.0, 34.0)
	spots[skill_id(1)] = corner + Vector2(-112.0, -112.0)
	for pad in _pads:
		if spots.has(pad.id):
			pad.centre_at(spots[pad.id])
	_word.position = Vector2(0.0, room.y * 0.22)
	_word.size = Vector2(room.x, 70.0)


func _build_status() -> void:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 8)
	_layer.add_child(column)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = _SIDE_WIDTH
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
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
	_tracker = PanelContainer.new()
	_tracker.custom_minimum_size.x = _SIDE_WIDTH
	_tracker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_tracker)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 0)
	_tracker.add_child(lines)
	_quest = UiParts.small_label()
	_quest.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_quest.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(_quest)
	_step = UiParts.small_label()
	_step.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_step.add_theme_font_size_override("font_size", 20)
	_step.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(_step)
