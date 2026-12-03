class_name CrisisHud
extends CanvasLayer
## The on-screen controls for a wide screen: budget, crews, season progress,
## wind, the speed buttons and recent happenings down the left; along the
## bottom, the selected region with its actions; and the upgrade list. It
## shows what it is given and reports presses through signals; it holds no
## game state.

signal speed_chosen(speed: float)
signal action_pressed(action: StringName)
signal upgrade_pressed(upgrade_id: StringName)
signal region_closed
signal upgrades_opened
## The player has said how this season's crews travel.
signal season_chosen(by_road: bool)

const ASSIGN := &"assign"
const RECALL := &"recall"
const FIREBREAK := &"firebreak"
const DROP := &"drop"

const SPEEDS: Array[float] = [0.0, 1.0, 2.0, 4.0]
const _SPEED_LABELS: Array[String] = ["II", "1×", "2×", "4×"]
const _MARGIN := 20
const _SIDE_WIDTH := 400
const _FEED_LINES := 3
## The bar along the bottom has two rows, so its buttons are a little lower
## than the standard one.
const _ACTION_HEIGHT := 76
const _HOT := Color("#d9542b")
# Arrows for HexMap.DIRECTIONS, as seen with north at the top of the map.
## The wind's six directions are a sixth of a turn apart, from due east.
const _WIND_STEP := 60.0

var _root: MarginContainer
var _budget: Label
var _crews: Label
var _season: ProgressBar
var _wind: Label
var _wind_arrow: UiArrow
var _speed_buttons: Array[Button] = []
var _upgrades_button: Button
var _feed: Label
var _region_panel: PanelContainer
var _region_title: Label
var _region_status: Label
var _actions: Dictionary = {}
var _overlay: UiSheet
var _upgrade_list: GridContainer
var _choice: UiSheet
var _choice_buttons: Array[Button] = []


func _ready() -> void:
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
	# Everything at the top keeps to the left, clear of the map and of the
	# shell's pause button in the other corner.
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = _SIDE_WIDTH
	side.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.add_theme_constant_override("separation", 10)
	column.add_child(side)
	_build_status(side)
	_build_speed_row(side)

	_feed = UiParts.outlined_label()
	_feed.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_feed)

	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(gap)
	_build_region_panel(column)
	_build_upgrades(theme)
	_build_season_choice(theme)
	hide_region()


## Updates the status bar, the speed buttons and the feed.
func show_state(game: CrisisGame, speed: float) -> void:
	_budget.text = tr("Budget %d") % game.budget
	_crews.text = tr("Crews %d of %d free") % [game.free_crews(), game.total_crews()]
	if game.crews_on_the_road() > 0:
		_crews.text += "  ·  " + tr("%d on the road") % game.crews_on_the_road()
	_season.max_value = game.definitions.season_ticks
	_season.value = mini(game.tick, game.definitions.season_ticks)
	_wind_arrow.degrees = game.wind * _WIND_STEP
	for index in _speed_buttons.size():
		_speed_buttons[index].set_pressed_no_signal(is_equal_approx(SPEEDS[index], speed))
	var recent := game.feed().slice(-TextSize.feed_lines(self, _FEED_LINES))
	var lines := PackedStringArray()
	for entry in recent:
		lines.append(feed_line(game, entry))
	_feed.text = "\n".join(lines)
	if _overlay.visible:
		_fill_upgrades(game)


## A region's name in the player's language: its terrain and its number.
func region_title(game: CrisisGame, index: int) -> String:
	var region := game.region(index)
	if region.is_empty():
		return ""
	var terrain: String = game.definitions.terrain(region["terrain"]).get("name", "")
	return "%s %d" % [tr(terrain), index + 1]


## One happening of the feed in the player's language. The rules word each
## in English; what they name is translated and the sentence made again.
func feed_line(game: CrisisGame, entry: Dictionary) -> String:
	var place := region_title(game, entry.get("region", HexMap.NONE))
	match entry.get("kind", &""):
		&"ignition":
			return tr("Fire reported in %s.") % place
		&"spread":
			return tr("Fire has spread to %s.") % place
		&"town_lost":
			return tr("%s has been lost.") % place
		&"burned":
			return tr("%s has burned out.") % place
		&"out":
			return tr("The fire in %s is out.") % place
		&"crew_arrived":
			return tr("A crew has reached %s.") % place
		&"upgrade":
			return tr("%s is now in use.") % tr(entry.get("subject", ""))
	return tr(entry.get("text", ""))


## Shows one region with what can be done there.
func show_region(game: CrisisGame, index: int) -> void:
	var region := game.region(index)
	if region.is_empty():
		hide_region()
		return
	_region_title.text = region_title(game, index)
	var status := tr("Worth %d") % region["value"]
	if region["burned"]:
		status = tr("Burned out")
	elif region["burning"]:
		var fuel_left := 0.0
		if region["full_fuel"] > 0.0:
			fuel_left = region["fuel"] / region["full_fuel"]
		status = (
			tr("On fire: heat %d%%, fuel %d%%")
			% [roundi(region["heat"] * 100.0), roundi(fuel_left * 100.0)]
		)
	if region["crews"] > 0:
		var crews := tr("%d crew here") if region["crews"] == 1 else tr("%d crews here")
		status += "  ·  " + crews % region["crews"]
	if region["coming"] > 0:
		var coming := tr("%d crew coming, here in %d")
		if region["coming"] > 1:
			coming = tr("%d crews coming, first in %d")
		status += "  ·  " + coming % [region["coming"], region["arrives_in"]]
	elif region["burning"] and region["travel"] > 0:
		status += "  ·  " + tr("a crew takes %d to get here") % region["travel"]
	if region["station"]:
		status += "  ·  " + tr("crew station")
	if region["firebreak"]:
		status += "  ·  " + tr("firebreak")
	_region_status.text = status
	_region_status.add_theme_color_override(
		"font_color", _HOT if region["burning"] else UiTheme.INK
	)

	var burning: bool = region["burning"]
	var playing := game.phase == CrisisGame.Phase.PLAYING
	_set_action(ASSIGN, "Send crew", playing and burning and game.free_crews() > 0)
	_set_action(RECALL, "Recall crew", playing and region["crews"] > 0)
	var firebreak_cost := ceili(game.stat(&"firebreak_cost"))
	var can_cut: bool = (
		playing
		and not burning
		and not region["burned"]
		and not region["firebreak"]
		and game.definitions.terrain(region["terrain"])["flammability"] > 0.0
		and game.budget >= firebreak_cost
	)
	_set_action(FIREBREAK, tr("Firebreak  %d") % firebreak_cost, can_cut)
	var drop_cost := ceili(game.stat(&"drop_cost"))
	var drop_text := tr("Water drop  %d") % drop_cost
	if game.drop_ready_in() > 0:
		drop_text = tr("Refilling  %d") % game.drop_ready_in()
	_set_action(
		DROP,
		drop_text,
		playing and burning and game.drop_ready_in() == 0 and game.budget >= drop_cost
	)
	_region_panel.visible = true


## The middle of something on the HUD, for pointing it out, or null while
## it is not there to press: &"assign", &"speed" or &"upgrades".
func spot(what: StringName) -> Variant:
	match what:
		&"assign":
			return UiParts.centre_of(_actions[ASSIGN])
		&"speed":
			return UiParts.centre_of(_speed_buttons[2])
	return UiParts.centre_of(_upgrades_button)


func hide_region() -> void:
	_region_panel.visible = false


func upgrades_open() -> bool:
	return _overlay.visible


func close_upgrades() -> void:
	_overlay.visible = false


func _build_status(parent: Control) -> void:
	var panel := PanelContainer.new()
	parent.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var row := HBoxContainer.new()
	box.add_child(row)
	_budget = Label.new()
	_budget.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.make_title(_budget, 36)
	row.add_child(_budget)
	_wind = Label.new()
	_wind.text = "Wind"
	row.add_child(_wind)
	# Drawn, not written: the typeface has no arrows.
	_wind_arrow = UiArrow.create(32.0)
	row.add_child(_wind_arrow)
	_crews = Label.new()
	_crews.add_theme_font_size_override("font_size", UiTheme.SMALL_FONT_SIZE)
	box.add_child(_crews)
	_season = ProgressBar.new()
	_season.show_percentage = false
	_season.custom_minimum_size = Vector2(0, 16)
	_season.tooltip_text = "Season"
	box.add_child(_season)


func _build_speed_row(parent: Control) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	for index in SPEEDS.size():
		var button := UiTheme.button(_SPEED_LABELS[index])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 72
		button.toggle_mode = true
		button.pressed.connect(speed_chosen.emit.bind(SPEEDS[index]))
		row.add_child(button)
		_speed_buttons.append(button)
	_upgrades_button = UiTheme.button("Upgrades")
	_upgrades_button.custom_minimum_size.y = 72
	_upgrades_button.pressed.connect(_open_upgrades)
	parent.add_child(_upgrades_button)


## A bar along the bottom: the region that was tapped on the left, what can
## be done there in one row on the right.
func _build_region_panel(parent: Control) -> void:
	_region_panel = PanelContainer.new()
	parent.add_child(_region_panel)
	# What the region is and how it stands runs the width of the bar, so
	# that it has room in any language; what can be done is the row below.
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	_region_panel.add_child(rows)
	var words := HBoxContainer.new()
	words.add_theme_constant_override("separation", 16)
	rows.add_child(words)
	_region_title = Label.new()
	UiTheme.make_title(_region_title, 30)
	words.add_child(_region_title)
	_region_status = Label.new()
	_region_status.add_theme_font_size_override("font_size", UiTheme.SMALL_FONT_SIZE)
	_region_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_region_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_region_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_child(_region_status)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	rows.add_child(bar)
	for action: StringName in [ASSIGN, RECALL, FIREBREAK, DROP]:
		var button := UiTheme.button("", 176)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = _ACTION_HEIGHT
		# A longer word in another language goes onto a second line; it is
		# never cut off.
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.add_theme_font_size_override("font_size", 23)
		button.pressed.connect(action_pressed.emit.bind(action))
		bar.add_child(button)
		_actions[action] = button
	var close := UiTheme.button("Close", 110)
	close.custom_minimum_size.y = _ACTION_HEIGHT
	close.pressed.connect(region_closed.emit)
	bar.add_child(close)


func _build_upgrades(theme: Theme) -> void:
	_overlay = UiSheet.create(theme, 1000, "Upgrades")
	add_child(_overlay)
	var box := _overlay.content
	_upgrade_list = GridContainer.new()
	_upgrade_list.columns = 2
	_upgrade_list.add_theme_constant_override("h_separation", 10)
	_upgrade_list.add_theme_constant_override("v_separation", 10)
	box.add_child(_upgrade_list)
	var close := UiTheme.button("Close")
	close.pressed.connect(close_upgrades)
	box.add_child(close)


## Asks how this season's crews travel. The answer comes as season_chosen.
func open_season_choice() -> void:
	_choice.visible = true


func close_season_choice() -> void:
	_choice.visible = false


func season_choice_open() -> bool:
	return _choice.visible


func _build_season_choice(theme: Theme) -> void:
	_choice = UiSheet.create(theme, 900, "Choose your crews")
	add_child(_choice)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_choice.content.add_child(row)
	for by_road: bool in [false, true]:
		var button := UiTheme.button("")
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(400, 170)
		button.pressed.connect(_choose_season.bind(by_road))
		row.add_child(button)
		_choice_buttons.append(button)
	_word_season_choice()
	_choice.visible = false


func _word_season_choice() -> void:
	_choice_buttons[0].text = "%s\n%s" % [tr("By air"), tr("Crews reach any fire at once.")]
	_choice_buttons[1].text = (
		"%s\n%s" % [tr("By road"), tr("Crews drive out from their station and back. Harder.")]
	)


## The choice is worded in code, so it is worded again in a new language.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and not _choice_buttons.is_empty():
		_word_season_choice()


func _choose_season(by_road: bool) -> void:
	_choice.visible = false
	season_chosen.emit(by_road)


func _open_upgrades() -> void:
	_overlay.visible = true
	# The owner answers by calling show_state, which fills the list.
	upgrades_opened.emit()


func _fill_upgrades(game: CrisisGame) -> void:
	for child in _upgrade_list.get_children():
		child.queue_free()
	for id in game.definitions.upgrade_ids:
		var upgrade := game.definitions.upgrade(id)
		var button := UiTheme.button("")
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", UiTheme.SMALL_FONT_SIZE)
		button.custom_minimum_size = Vector2(480, 100)
		var note := "%d" % upgrade["cost"]
		var available: bool = game.budget >= upgrade["cost"]
		if game.owns(id):
			note = tr("owned")
			available = false
		else:
			for needed: StringName in upgrade["requires"]:
				if not game.owns(needed):
					note = tr("needs %s") % tr(game.definitions.upgrade(needed)["name"])
					available = false
		button.text = ("%s  ·  %s\n%s" % [tr(upgrade["name"]), note, tr(upgrade["description"])])
		button.disabled = not available or game.phase != CrisisGame.Phase.PLAYING
		button.pressed.connect(upgrade_pressed.emit.bind(id))
		_upgrade_list.add_child(button)


func _set_action(action: StringName, text: String, enabled: bool) -> void:
	var button: Button = _actions[action]
	button.text = text
	button.disabled = not enabled
