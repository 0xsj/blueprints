class_name AquariumHud
extends CanvasLayer
## The on-screen controls for a wide screen: coins, income, the next goal
## and recent happenings down the left; along the bottom, the tank that was
## tapped with what can be done to it; and one sheet that lists creatures to
## buy, a tank's residents, tanks, upgrades or goals. It shows what it is
## given and reports presses through signals; it holds no game state.

signal feed_pressed
signal clean_pressed
## A species was chosen in the shop, to go in the selected tank.
signal creature_chosen(species: StringName)
signal sell_pressed(creature_id: int)
signal move_pressed(creature_id: int, tank_index: int)
## A kind of tank was chosen, for the selected spot or to rebuild the
## selected tank.
signal tank_chosen(kind: StringName)
signal upgrade_pressed(upgrade_id: StringName)
signal slot_closed
## The player asked to double what was earned while away.
signal away_bonus_pressed
## The player asked to buy the sack of coins.
signal sack_pressed
## The player asked to buy the gold sign.
signal sign_pressed
## A sheet was opened and wants filling: answer with [method show_state].
signal sheet_opened

const SHOP := &"shop"
const RESIDENTS := &"residents"
const MOVE := &"move"
const TANKS := &"tanks"
const UPGRADES := &"upgrades"
const GOALS := &"goals"
const AWAY := &"away"

const _MARGIN := 20
const _FEED_LINES := 2
const _SIDE_WIDTH := 340
const _SHEET_WIDTH := 760
const _SHEET_HEIGHT := 430
const _TITLES := {
	SHOP: "Add a creature",
	RESIDENTS: "Residents",
	MOVE: "Move to",
	TANKS: "Tanks",
	UPGRADES: "Upgrades",
	GOALS: "Goals",
	AWAY: "Welcome back",
}

## How many ticks pass in a minute of play, so income can be shown by the
## minute.
var ticks_per_minute := 60
## A sack of coins for sale, as text and what its button says, shown at the
## top of the upgrades. Empty while there is none on offer.
var sack_text := ""
var sack_label := ""
## The gold sign, bought once: its text, what its button says, and whether
## the player has it. Empty text while it is neither on offer nor owned.
var sign_text := ""
var sign_label := ""
var sign_owned := false

var _root: MarginContainer
var _coins: Label
var _income: Label
var _goal: Label
var _goal_bar: ProgressBar
var _feed: Label
var _slot_panel: PanelContainer
var _slot_title: Label
var _slot_text: Label
var _tank_rows: HBoxContainer
var _feed_button: Button
var _clean_button: Button
var _residents_button: Button
var _add_button: Button
var _goals_button: Button
var _choose_button: Button
var _overlay: UiSheet
var _sheet_text: Label
var _bonus: Button
var _sheet_scroll: ScrollContainer
var _sheet_list: VBoxContainer
var _sheet := &""
var _sheet_creature := AquariumGame.NONE
var _sheet_shown := ""
var _thumbnails := ThumbnailStudio.new()
var _pictures: Dictionary = {}


func _ready() -> void:
	add_child(_thumbnails)
	var theme := UiTheme.build()
	_root = MarginContainer.new()
	_root.theme = theme
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	SafeArea.follow(_root, _MARGIN)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 10)
	_root.add_child(column)
	# Everything at the top keeps to the left, clear of the tanks and of the
	# shell's pause button in the other corner.
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = _SIDE_WIDTH
	side.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.add_theme_constant_override("separation", 10)
	column.add_child(side)
	_build_status(side)
	_build_menu_row(side)

	_feed = UiParts.outlined_label()
	_feed.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_feed)

	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(gap)
	_build_slot_panel(column)
	_build_sheet(theme)
	_slot_panel.visible = false


## Updates everything on show. [param selected] is the slot that was tapped,
## or AquariumGame.NONE.
func show_state(game: AquariumGame, selected: int) -> void:
	_coins.text = tr("%d coins") % game.coins
	_income.text = tr("+%s a minute") % _amount(game.income_rate() * ticks_per_minute)
	_show_goal(game)
	var lines := PackedStringArray()
	for entry in game.feed().slice(-TextSize.feed_lines(self, _FEED_LINES)):
		lines.append(feed_line(entry))
	_feed.text = "\n".join(lines)
	_show_slot(game, selected)
	if _overlay.visible and _sheet != AWAY:
		_fill_sheet(game, selected)


## One happening of the feed in the player's language. The rules word each
## in English; what they name is translated and the sentence made again. A
## creature's own name is left as it is.
func feed_line(entry: Dictionary) -> String:
	var subject: String = entry.get("subject", "")
	var line := tr(entry.get("text", ""))
	match entry.get("kind", &""):
		&"arrival":
			line = tr("%s the %s moves in.") % [subject, tr(entry.get("detail", ""))]
		&"sold":
			line = tr("%s is sold for %d.") % [subject, entry.get("amount", 0)]
		&"tank":
			if entry.get("detail", "") == "new":
				line = tr("A new %s is installed.") % tr(subject)
			else:
				line = tr("A tank is rebuilt as a %s.") % tr(subject)
		&"upgrade":
			line = tr("%s is fitted.") % tr(subject)
		&"sick":
			line = tr("%s is unwell.") % subject
		&"well":
			line = tr("%s is better.") % subject
		&"left":
			line = tr("%s has been rehomed by the vet.") % subject
		&"goal":
			line = tr("Done: %s") % tr(subject)
	return line


## Opens one of the sheets. The owner answers [signal sheet_opened] by
## calling [method show_state], which fills it.
func open_sheet(sheet: StringName, creature_id: int = AquariumGame.NONE) -> void:
	if not _TITLES.has(sheet):
		return
	_sheet = sheet
	_sheet_creature = creature_id
	_sheet_shown = ""
	_overlay.set_title(_TITLES[sheet])
	_sheet_text.visible = false
	_bonus.visible = false
	_sheet_scroll.visible = true
	_sheet_scroll.scroll_vertical = 0
	_clear_sheet()
	_overlay.visible = true
	sheet_opened.emit()


## Says what happened while the player was away. With a [param bonus] it
## also has a button saying that, which sends [signal away_bonus_pressed].
func show_away(text: String, bonus: String = "") -> void:
	_sheet = AWAY
	_overlay.set_title(_TITLES[AWAY])
	_sheet_text.text = text
	_sheet_text.visible = true
	_bonus.text = bonus
	_bonus.visible = not bonus.is_empty()
	_sheet_scroll.visible = false
	_overlay.visible = true


## What the button offering more for the time away says, or nothing while
## there is none.
func away_bonus() -> String:
	return _bonus.text if _overlay.visible and _bonus.visible else ""


func close_sheet() -> void:
	_overlay.visible = false
	_sheet = &""


func sheet_open() -> bool:
	return _overlay.visible


## The sheet that is open, or empty.
func open_sheet_name() -> StringName:
	return _sheet if _overlay.visible else &""


## The middle of something on the HUD, for pointing it out, or null while
## it is not there to press: &"add", &"feed", &"clean" or &"goals".
func spot(what: StringName) -> Variant:
	match what:
		&"add":
			return UiParts.centre_of(_add_button)
		&"feed":
			return UiParts.centre_of(_feed_button)
		&"clean":
			return UiParts.centre_of(_clean_button)
	return UiParts.centre_of(_goals_button)


## The middle of the coins label on the screen, for floating text.
func coins_position() -> Vector2:
	return _coins.global_position + _coins.size * 0.5


## What to call how a creature is doing, worst first.
static func mood_word(creature: Dictionary) -> String:
	if creature.get("sick", false):
		return "unwell"
	if creature.get("hunger", 0.0) >= AquariumGame.HUNGRY_FROM:
		return "hungry"
	if creature.get("lonely", false):
		return "lonely"
	if creature.get("mood", 1.0) < AquariumGame.CONTENT_FROM:
		return "unhappy"
	if not creature.get("adult", true):
		return "growing"
	return "content"


## What to call how dirty water is.
static func water_word(dirt: float) -> String:
	if dirt >= AquariumGame.DIRTY_FROM:
		return "dirty"
	if dirt >= AquariumGame.DIRTY_FROM * 0.5:
		return "cloudy"
	return "clean"


## A number of coins with one decimal place while it is small.
static func _amount(value: float) -> String:
	if value <= 0.0 or value >= 10.0:
		return str(roundi(value))
	return "%.1f" % value


func _build_status(parent: Control) -> void:
	var panel := PanelContainer.new()
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	_coins = Label.new()
	UiTheme.make_title(_coins, 36)
	box.add_child(_coins)
	_income = Label.new()
	_income.add_theme_font_size_override("font_size", UiTheme.SMALL_FONT_SIZE)
	_income.add_theme_color_override("font_color", UiTheme.GOOD)
	box.add_child(_income)
	_goal = Label.new()
	_goal.add_theme_font_size_override("font_size", UiTheme.SMALL_FONT_SIZE)
	_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_goal)
	_goal_bar = ProgressBar.new()
	_goal_bar.show_percentage = false
	_goal_bar.custom_minimum_size = Vector2(0, 16)
	box.add_child(_goal_bar)


func _build_menu_row(parent: Control) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	for sheet: StringName in [GOALS, UPGRADES]:
		var button := UiTheme.button(_TITLES[sheet])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 72
		button.pressed.connect(open_sheet.bind(sheet))
		if sheet == GOALS:
			_goals_button = button
		row.add_child(button)


## A bar along the bottom: what was tapped and how it stands across the
## top, so that it has room in any language and at any text size, and its
## buttons in one row below.
func _build_slot_panel(parent: Control) -> void:
	_slot_panel = PanelContainer.new()
	parent.add_child(_slot_panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	_slot_panel.add_child(rows)
	var words := HBoxContainer.new()
	words.add_theme_constant_override("separation", 16)
	rows.add_child(words)
	_slot_title = Label.new()
	UiTheme.make_title(_slot_title, 32)
	words.add_child(_slot_title)
	_slot_text = Label.new()
	_slot_text.add_theme_font_size_override("font_size", UiTheme.SMALL_FONT_SIZE)
	_slot_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_slot_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slot_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_child(_slot_text)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	bar.alignment = BoxContainer.ALIGNMENT_END
	rows.add_child(bar)

	_tank_rows = HBoxContainer.new()
	_tank_rows.add_theme_constant_override("separation", 10)
	bar.add_child(_tank_rows)
	_feed_button = _bar_button(_tank_rows, "", 150)
	_feed_button.pressed.connect(feed_pressed.emit)
	_clean_button = _bar_button(_tank_rows, "", 140)
	_clean_button.pressed.connect(clean_pressed.emit)
	_add_button = _bar_button(_tank_rows, "Add", 118)
	_add_button.pressed.connect(open_sheet.bind(SHOP))
	_residents_button = _bar_button(_tank_rows, "", 202)
	_residents_button.pressed.connect(open_sheet.bind(RESIDENTS))
	_bar_button(_tank_rows, "Rebuild", 140).pressed.connect(open_sheet.bind(TANKS))

	_choose_button = _bar_button(bar, "Choose a tank", 260)
	_choose_button.pressed.connect(open_sheet.bind(TANKS))
	_bar_button(bar, "Close", 110).pressed.connect(slot_closed.emit)


func _build_sheet(theme: Theme) -> void:
	_overlay = UiSheet.create(theme, _SHEET_WIDTH, " ")
	add_child(_overlay)
	var box := _overlay.content
	_sheet_text = Label.new()
	_sheet_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sheet_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_sheet_text)
	_sheet_list = _overlay.add_list(_SHEET_HEIGHT)
	_sheet_scroll = _sheet_list.get_parent()
	_bonus = UiTheme.button("")
	_bonus.visible = false
	_bonus.pressed.connect(away_bonus_pressed.emit)
	box.add_child(_bonus)
	var close := UiTheme.button("Close")
	close.pressed.connect(close_sheet)
	box.add_child(close)


func _bar_button(parent: Control, text: String, width: int) -> Button:
	var button := UiTheme.button(text, width)
	# A longer word in another language goes onto a second line; it is never
	# cut off.
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.add_theme_font_size_override("font_size", 23)
	parent.add_child(button)
	return button


## The first goal not yet met, with how far along it is.
func _show_goal(game: AquariumGame) -> void:
	for goal in game.goals():
		if goal["done"]:
			continue
		_goal.text = tr("Goal: %s  ·  reward %d") % [tr(goal["text"]), goal["reward"]]
		_goal_bar.max_value = goal["target"]
		_goal_bar.value = goal["progress"]
		_goal_bar.visible = true
		return
	_goal.text = "Every goal is met."
	_goal_bar.visible = false


func _show_slot(game: AquariumGame, selected: int) -> void:
	if selected == AquariumGame.NONE:
		_slot_panel.visible = false
		return
	_slot_panel.visible = true
	var tank := game.tank(selected)
	_tank_rows.visible = not tank.is_empty()
	_choose_button.visible = tank.is_empty()
	if tank.is_empty():
		_slot_title.text = "Empty spot"
		_slot_text.text = "There is room here for another tank."
		return
	_slot_title.text = tr(tank["name"])
	var hungry := 0
	var sick := 0
	var residents: Array = tank["creatures"]
	for id: int in residents:
		var creature := game.creature(id)
		if creature["sick"]:
			sick += 1
		if creature["hunger"] >= AquariumGame.HUNGRY_FROM:
			hungry += 1
	var notes := PackedStringArray(
		[
			tr("Room %d of %d") % [tank["used"], tank["capacity"]],
			tr("water %s") % tr(water_word(tank["dirt"])),
		]
	)
	if hungry > 0:
		notes.append(tr("%d hungry") % hungry)
	if sick > 0:
		notes.append(tr("%d unwell") % sick)
	_slot_text.text = "  ·  ".join(notes)
	if residents.is_empty():
		_slot_text.text = "Nobody lives here yet. Press Add to welcome a creature."

	var feed_cost: int = tank["feed_cost"]
	_feed_button.text = tr("Feed  %d") % feed_cost if feed_cost > 0 else tr("All fed")
	_feed_button.disabled = feed_cost <= 0 or game.coins < feed_cost
	var clean_cost: int = tank["clean_cost"]
	var grubby: bool = tank["dirt"] >= AquariumGame.GRUBBY_FROM
	_clean_button.text = tr("Clean  %d") % clean_cost if grubby else tr("Clean")
	_clean_button.disabled = not grubby or game.coins < clean_cost
	_residents_button.text = tr("Residents  %d") % residents.size()
	_residents_button.disabled = residents.is_empty()


## Rebuilds the open sheet's rows, but only when what they say has changed,
## so a button is never replaced under a finger.
func _fill_sheet(game: AquariumGame, selected: int) -> void:
	var rows: Array[Dictionary] = []
	match _sheet:
		SHOP:
			rows = _shop_rows(game, selected)
		RESIDENTS:
			rows = _resident_rows(game, selected)
		MOVE:
			rows = _move_rows(game)
		TANKS:
			rows = _tank_rows_for(game, selected)
		UPGRADES:
			rows = _upgrade_rows(game)
		GOALS:
			rows = _goal_rows(game)
	if (_sheet == RESIDENTS or _sheet == MOVE) and rows.is_empty():
		close_sheet()
		return
	var shown := _signature(rows)
	if shown == _sheet_shown:
		return
	_sheet_shown = shown
	_clear_sheet()
	for row in rows:
		_add_row(row)


## Everything a player can see of some rows, to tell when they change.
func _signature(rows: Array[Dictionary]) -> String:
	var parts := PackedStringArray()
	for row in rows:
		parts.append("%s|%s" % [row["text"], row.get("disabled", false)])
		for entry: Dictionary in row.get("buttons", []):
			parts.append("%s|%s" % [entry["text"], entry.get("disabled", false)])
	return "\n".join(parts)


func _clear_sheet() -> void:
	for child in _sheet_list.get_children():
		_sheet_list.remove_child(child)
		child.queue_free()


## One row of a sheet. With "press" it is a single large button; otherwise
## it is text with a small button for each entry of "buttons".
func _add_row(row: Dictionary) -> void:
	if row.has("press"):
		var button := UiTheme.button(row["text"])
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.add_theme_font_size_override("font_size", UiTheme.SMALL_FONT_SIZE)
		button.custom_minimum_size.y = 124
		button.disabled = row.get("disabled", false)
		if row.has("icon"):
			button.icon = row["icon"]
			button.add_theme_constant_override("icon_max_width", 96)
			button.add_theme_constant_override("h_separation", 12)
		button.pressed.connect(row["press"])
		_sheet_list.add_child(button)
		return
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.CONTROL, 14, 12))
	_sheet_list.add_child(panel)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	panel.add_child(line)
	var label := Label.new()
	label.text = row["text"]
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", UiTheme.SMALL_FONT_SIZE)
	if row.get("faded", false):
		label.modulate.a = 0.55
	line.add_child(label)
	for entry: Dictionary in row.get("buttons", []):
		var button := UiTheme.button(entry["text"], 132)
		button.custom_minimum_size.y = 72
		button.add_theme_font_size_override("font_size", UiTheme.SMALL_FONT_SIZE)
		button.disabled = entry.get("disabled", false)
		button.pressed.connect(entry["press"])
		line.add_child(button)


func _shop_rows(game: AquariumGame, selected: int) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var tank := game.tank(selected)
	if tank.is_empty():
		return rows
	var free: int = tank["capacity"] - tank["used"]
	for id in game.definitions.species_ids:
		var kind := game.definitions.kind(id)
		var each := tr("%s a minute grown") % _amount(kind["appeal"] * ticks_per_minute)
		var text := (
			tr("%s  ·  %d coins\n%s\nRoom %d  ·  %s")
			% [tr(kind["name"]), kind["price"], tr(kind["description"]), kind["size"], each]
		)
		var blocked := false
		if not game.unlocked(id):
			var needed: String = game.definitions.goal(kind["requires"]).get("text", "")
			text = tr("%s  ·  locked\nFirst: %s") % [tr(kind["name"]), tr(needed)]
			blocked = true
		elif kind["size"] > free:
			text += "  ·  " + tr("no room")
			blocked = true
		(
			rows
			. append(
				{
					"text": text,
					"disabled": blocked or game.coins < kind["price"],
					"icon": _picture(id, kind["color"]),
					"press": creature_chosen.emit.bind(id),
				}
			)
		)
	return rows


func _resident_rows(game: AquariumGame, selected: int) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var tank := game.tank(selected)
	if tank.is_empty():
		return rows
	var residents: Array = tank["creatures"]
	for id: int in residents:
		var creature := game.creature(id)
		var kind := game.definitions.kind(creature["species"])
		var back := roundi(kind["price"] * game.definitions.sell_rate)
		var text := (
			tr("%s the %s\n%s  ·  %s a minute")
			% [
				creature["name"],
				tr(kind["name"]),
				tr(mood_word(creature)),
				_amount(creature["income"] * ticks_per_minute),
			]
		)
		(
			rows
			. append(
				{
					"text": text,
					"buttons":
					[
						{
							"text": tr("Move"),
							"disabled": game.tank_count() < 2,
							"press": open_sheet.bind(MOVE, id),
						},
						{"text": tr("Sell  %d") % back, "press": sell_pressed.emit.bind(id)},
					],
				}
			)
		)
	return rows


func _move_rows(game: AquariumGame) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var creature := game.creature(_sheet_creature)
	if creature.is_empty():
		return rows
	var size: int = game.definitions.kind(creature["species"])["size"]
	for index in game.tank_count():
		if index == creature["tank"]:
			continue
		var tank := game.tank(index)
		var free: int = tank["capacity"] - tank["used"]
		(
			rows
			. append(
				{
					"text":
					(
						tr("%s  ·  tank %d\nRoom %d of %d, water %s")
						% [
							tr(tank["name"]),
							index + 1,
							tank["used"],
							tank["capacity"],
							tr(water_word(tank["dirt"]))
						]
					),
					"disabled": free < size,
					"press": move_pressed.emit.bind(_sheet_creature, index),
				}
			)
		)
	return rows


## Kinds of tank: to buy for an empty spot, or to rebuild the selected tank
## as.
func _tank_rows_for(game: AquariumGame, selected: int) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var current := game.tank(selected)
	for id in game.definitions.tank_ids:
		var kind := game.definitions.tank(id)
		var holds: int = kind["capacity"] + roundi(game.stat(&"capacity"))
		var cost: int = kind["price"]
		var blocked := false
		var note := tr("Holds %d") % holds
		if not current.is_empty():
			cost = game.replace_cost(selected, id)
			if current["kind"] == id:
				note = tr("This is what stands here")
				blocked = true
			elif current["used"] > holds:
				note += "  ·  " + tr("too small for who lives here")
				blocked = true
		(
			rows
			. append(
				{
					"text": tr("%s  ·  %d coins\n%s") % [tr(kind["name"]), cost, note],
					"disabled": blocked or game.coins < cost,
					"press": tank_chosen.emit.bind(id),
				}
			)
		)
	return rows


func _upgrade_rows(game: AquariumGame) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if not sack_text.is_empty():
		rows.append(
			{"text": sack_text, "buttons": [{"text": sack_label, "press": sack_pressed.emit}]}
		)
	if not sign_text.is_empty():
		var button := {
			"text": tr("Yours") if sign_owned else sign_label, "press": sign_pressed.emit
		}
		button["disabled"] = sign_owned
		rows.append({"text": sign_text, "buttons": [button]})
	for id in game.definitions.upgrade_ids:
		var upgrade := game.definitions.upgrade(id)
		var note := tr("%d coins") % upgrade["cost"]
		var available: bool = game.coins >= upgrade["cost"]
		if game.owns(id):
			note = tr("fitted")
			available = false
		else:
			for needed: StringName in upgrade["requires"]:
				if not game.owns(needed):
					note = tr("needs %s") % tr(game.definitions.upgrade(needed)["name"])
					available = false
		(
			rows
			. append(
				{
					"text":
					"%s  ·  %s\n%s" % [tr(upgrade["name"]), note, tr(upgrade["description"])],
					"disabled": not available,
					"press": upgrade_pressed.emit.bind(id),
				}
			)
		)
	return rows


func _goal_rows(game: AquariumGame) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for goal in game.goals():
		var opens := PackedStringArray()
		for id in game.definitions.species_ids:
			var kind := game.definitions.kind(id)
			if kind["requires"] == goal["id"]:
				opens.append(tr(kind["name"]))
		var text := tr(goal["text"])
		if goal["done"]:
			text += "  ·  " + tr("done")
		else:
			text += (
				"\n"
				+ tr("%d of %d  ·  reward %d") % [goal["progress"], goal["target"], goal["reward"]]
			)
			if not opens.is_empty():
				text += "  ·  " + tr("unlocks %s") % ", ".join(opens)
		rows.append({"text": text, "faded": goal["done"]})
	return rows


## A picture of a species, facing the viewer.
func _picture(species: StringName, color: Color) -> Texture2D:
	if _pictures.has(species):
		return _pictures[species]
	var stand := Node3D.new()
	var model := AquariumView.creature_model(species, color)
	model.rotation.y = deg_to_rad(120.0)
	stand.add_child(model)
	_pictures[species] = _thumbnails.picture(species, stand)
	return _pictures[species]
