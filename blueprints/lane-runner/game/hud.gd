class_name RunnerHud
extends CanvasLayer
## The on-screen parts for a wide screen: the score, the distance and the
## coins at the top left, and under them a bar for each of the shield and
## the magnet while it lasts. The run itself is played with swipes anywhere
## on the screen, so there are no buttons there. Between runs a sheet shows
## the coins in the bank and the upgrades they buy, with Run to start. It
## shows what it is given and reports presses through signals; it holds no
## game state.

## The player pressed Run on the sheet between runs.
signal run_pressed
signal upgrade_pressed(upgrade_id: StringName)
## The sheet between runs opened or closed. While it is open it covers the
## corner where the pause button is, and has one of its own.
signal ready_shown(open: bool)
signal pause_pressed

const _MARGIN := 20
const _SIDE_WIDTH := 360
const _SHIELD := Color("#2f8fc4")
const _MAGNET := Color("#d6336c")
const _SHEET_WIDTH := 880
const _UPGRADES_HEIGHT := 400
## Lower than a button usually is, so that four upgrades show without
## scrolling; still a thumb's height.
const _BUY_HEIGHT := 78

var _root: MarginContainer
var _score: Label
var _distance: Label
var _coins: Label
var _pickups: VBoxContainer
var _shield: Dictionary
var _magnet: Dictionary
var _ready_sheet: UiSheet
var _bank: Label
var _upgrades: VBoxContainer
var _run_button: Button
var _buy_buttons: Dictionary = {}
var _overlay: UiSheet
var _overlay_body: Label


func _ready() -> void:
	var theme := UiTheme.build()
	_root = MarginContainer.new()
	_root.theme = theme
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 12)
	_root.add_child(column)
	_build_status(column)

	_pickups = VBoxContainer.new()
	_pickups.custom_minimum_size.x = _SIDE_WIDTH
	_pickups.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_pickups.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pickups.add_theme_constant_override("separation", 8)
	column.add_child(_pickups)
	_shield = _build_pickup("Shield", _SHIELD)
	_magnet = _build_pickup("Magnet", _MAGNET)

	_build_ready(theme)
	_overlay = UiSheet.create(theme, 720)
	add_child(_overlay)
	_overlay_body = Label.new()
	_overlay_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_body.custom_minimum_size = Vector2(520, 0)
	_overlay_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overlay.content.add_child(_overlay_body)

	SafeArea.follow(_root, _MARGIN)


## Shows the run as it is now.
func show_state(run: RunnerRun) -> void:
	_score.text = str(run.score())
	_distance.text = tr("%d m") % int(run.distance)
	_coins.text = tr("%d coins") % run.coins
	_show_pickup(_shield, run.shield_seconds(), run.shield_length())
	_show_pickup(_magnet, run.magnet_seconds(), run.magnet_length())


## Opens the sheet between runs, or shows it again after a purchase: the
## bank, and each upgrade with its level and what the next one costs.
func open_ready(progress: RunnerProgress) -> void:
	_bank.text = tr("Bank: %d coins") % progress.bank
	UiParts.clear(_upgrades)
	_buy_buttons.clear()
	for id in progress.definitions.upgrade_ids:
		_add_upgrade(progress, id)
	var was_open := _ready_sheet.visible
	_ready_sheet.open()
	if not was_open:
		ready_shown.emit(true)


func close_ready() -> void:
	if _ready_sheet.visible:
		_ready_sheet.visible = false
		ready_shown.emit(false)


## True while the sheet between runs is up.
func ready_open() -> bool:
	return _ready_sheet.visible


## The button that buys an upgrade, for a test to look at, or null.
func buy_button(upgrade_id: StringName) -> Button:
	return _buy_buttons.get(upgrade_id)


## Says that the game could not start, in place of everything else.
func show_error(message: String) -> void:
	_overlay.set_title("Something went wrong")
	_overlay_body.text = message
	_overlay.visible = true


## True while an error is up.
func overlay_open() -> bool:
	return _overlay.visible


## Where on the screen a tip about swiping points: low on the screen,
## where a thumb would be and clear of the runner.
func swipe_spot() -> Vector2:
	var size := _root.get_viewport_rect().size
	return Vector2(size.x * 0.5, size.y * 0.84)


## How much of each pickup's bar is filled, for a test to read: 0 to 1, or
## -1 while the bar is hidden.
func pickup_shown(which: StringName) -> float:
	var parts := _shield if which == &"shield" else _magnet
	if not (parts["row"] as Control).visible:
		return -1.0
	return (parts["bar"] as ProgressBar).ratio


func _build_ready(theme: Theme) -> void:
	_ready_sheet = UiSheet.create(theme, _SHEET_WIDTH, "Get ready")
	add_child(_ready_sheet)
	_ready_sheet.add_corner_button("II", "Pause").pressed.connect(pause_pressed.emit)
	_bank = Label.new()
	_bank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ready_sheet.content.add_child(_bank)
	_upgrades = _ready_sheet.add_snug_list(_UPGRADES_HEIGHT)
	_run_button = UiTheme.button("Run")
	_run_button.pressed.connect(run_pressed.emit)
	_ready_sheet.content.add_child(_run_button)


func _add_upgrade(progress: RunnerProgress, id: StringName) -> void:
	var described := progress.definitions.upgrade(id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_upgrades.add_child(row)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	var heading := Label.new()
	heading.text = (
		tr("%s  ·  level %d of %d") % [tr(described["name"]), progress.level(id), progress.most(id)]
	)
	words.add_child(heading)
	var about := UiParts.small_label(described["description"])
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(about)
	var cost := progress.next_cost(id)
	var button := UiTheme.button(tr("Full") if cost < 0 else tr("Buy  ·  %d") % cost, 200)
	button.custom_minimum_size.y = _BUY_HEIGHT
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.disabled = cost < 0 or cost > progress.bank
	button.pressed.connect(upgrade_pressed.emit.bind(id))
	row.add_child(button)
	_buy_buttons[id] = button


func _build_status(parent: Control) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = _SIDE_WIDTH
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	parent.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	_score = Label.new()
	UiTheme.make_title(_score, 44)
	box.add_child(_score)
	var row := HBoxContainer.new()
	box.add_child(row)
	_distance = UiParts.small_label()
	_distance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_distance)
	_coins = UiParts.small_label()
	_coins.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_coins)


func _build_pickup(text: String, color: Color) -> Dictionary:
	var panel := PanelContainer.new()
	_pickups.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	var label := UiParts.small_label(text)
	label.add_theme_color_override("font_color", color)
	row.add_child(label)
	var bar := UiParts.meter(14)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.max_value = 1.0
	row.add_child(bar)
	panel.visible = false
	return {"row": panel, "bar": bar}


func _show_pickup(parts: Dictionary, left: float, whole: float) -> void:
	(parts["row"] as Control).visible = left > 0.0
	(parts["bar"] as ProgressBar).value = left / maxf(whole, 0.001)
