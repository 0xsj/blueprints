class_name MergeHud
extends CanvasLayer
## The on-screen parts for a wide screen: the level, the energy and the
## coins in a strip along the top; the orders down the right; the crates
## at the bottom left; and beside them, when a thing on the board is
## chosen, what it is and what it sells for. It shows what it is given and reports
## presses through signals; it holds no game state.

signal spawn_pressed(chain_id: StringName)
signal deliver_pressed(order_index: int)
signal sell_pressed
signal buy_energy_pressed

const _MARGIN := 20
const _ORDER_WIDTH := 270
const _PAUSE_ROOM := 104
const _XP := Color("#39c7a5")

var _root: MarginContainer
var _level: Label
var _xp: ProgressBar
var _energy: Label
var _wait: Label
var _coins: Label
var _buy: Button
var _order_column: VBoxContainer
var _order_panels: Array[Dictionary] = []
var _crates: HBoxContainer
var _crate_buttons: Dictionary = {}
var _chosen: PanelContainer
var _chosen_name: Label
var _sell: Button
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
	_root.add_child(column)
	_build_status(column)
	var across := HBoxContainer.new()
	across.size_flags_vertical = Control.SIZE_EXPAND_FILL
	across.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(across)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	across.add_child(left)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(gap)
	# The crates and what is chosen share a row, and go onto two when the
	# screen is too narrow for one.
	var bottom := HFlowContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_theme_constant_override("h_separation", 12)
	bottom.add_theme_constant_override("v_separation", 8)
	left.add_child(bottom)
	_crates = HBoxContainer.new()
	_crates.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crates.add_theme_constant_override("separation", 12)
	bottom.add_child(_crates)
	_build_chosen(bottom)
	_order_column = VBoxContainer.new()
	_order_column.custom_minimum_size.x = _ORDER_WIDTH
	_order_column.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_order_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_order_column.add_theme_constant_override("separation", 8)
	across.add_child(_order_column)

	_overlay = UiSheet.create(theme, 720)
	add_child(_overlay)
	_overlay_body = Label.new()
	_overlay_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_body.custom_minimum_size = Vector2(520, 0)
	_overlay_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overlay.content.add_child(_overlay_body)
	SafeArea.follow(_root, _MARGIN)


## Shows the whole game as it is now.
func show_state(game: MergeGame) -> void:
	_level.text = tr("Level %d") % game.level
	var needed := game.xp_needed()
	_xp.value = 1.0 if needed == 0 else float(game.xp) / needed
	_coins.text = tr("Coins: %d") % game.coins
	_buy.text = (
		"%s\n%s"
		% [
			tr("+%d energy") % game.content.refill_energy,
			tr("%d coins") % game.content.refill_cost,
		]
	)
	_buy.disabled = (
		game.coins < game.content.refill_cost or game.energy >= game.content.energy_most
	)
	show_energy(game)
	_show_crates(game)
	_show_orders(game)


## Shows the energy and how long until the next of it: the part that
## changes as time goes by.
func show_energy(game: MergeGame) -> void:
	_energy.text = tr("Energy: %d of %d") % [game.energy, game.content.energy_most]
	var wait := game.energy_wait()
	_wait.text = "" if wait <= 0.0 else tr("One more in %s") % clock_text(wait)


## Seconds written as minutes and seconds, such as 2:05.
static func clock_text(seconds: float) -> String:
	var whole := maxi(ceili(seconds - 0.0001), 0)
	return "%d:%02d" % [whole / 60, whole % 60]


## Shows what the thing on a square is, with what it sells for; or
## nothing, for an empty square.
func show_chosen(game: MergeGame, at: Vector2i) -> void:
	var item := game.item_at(at)
	_chosen.visible = not item.is_empty()
	if item.is_empty():
		return
	var named := tr(game.content.item_name(item["chain"], item["tier"]))
	_chosen_name.text = (
		tr("%s  ·  %d of %d") % [named, item["tier"], game.content.tiers(item["chain"])]
	)
	_sell.text = tr("Sell  ·  %d") % game.sell_value(at)


func hide_chosen() -> void:
	_chosen.visible = false


func chosen_shown() -> bool:
	return _chosen.visible


func chosen_text() -> String:
	return _chosen_name.text


func sell_button() -> Button:
	return _sell


func buy_button() -> Button:
	return _buy


func crate_button(chain_id: StringName) -> Button:
	return _crate_buttons.get(chain_id)


## The button that hands over the order at this place, or null.
func deliver_button(index: int) -> Button:
	if index < 0 or index >= _order_panels.size():
		return null
	return _order_panels[index]["button"]


## What the order at this place says it wants, for a test to read.
func order_text(index: int) -> String:
	if index < 0 or index >= _order_panels.size():
		return ""
	return (_order_panels[index]["wants"] as Label).text


## Says that the game could not start, in place of everything else.
func show_error(message: String) -> void:
	_overlay.set_title("Something went wrong")
	_overlay_body.text = message
	_overlay.visible = true


## True while an error is up.
func overlay_open() -> bool:
	return _overlay.visible


## Where the first crate is, for a tip to point at.
func crate_spot() -> Variant:
	return UiParts.centre_of(_crates.get_child(0)) if _crates.get_child_count() > 0 else null


func order_spot() -> Variant:
	return UiParts.centre_of(_order_column) if not _order_panels.is_empty() else null


func _show_crates(game: MergeGame) -> void:
	if _crate_buttons.size() != game.content.chain_ids.size():
		UiParts.clear(_crates)
		_crate_buttons.clear()
		for id in game.content.chain_ids:
			var button := UiTheme.button("", 190)
			button.pressed.connect(spawn_pressed.emit.bind(id))
			_crates.add_child(button)
			_crate_buttons[id] = button
	for id: StringName in _crate_buttons:
		var button: Button = _crate_buttons[id]
		var described := game.content.chain(id)
		if game.is_open(id):
			button.text = tr(described["name"])
			button.disabled = game.energy < game.content.spawn_cost or game.free_cells() == 0
		else:
			button.text = tr("%s  ·  level %d") % [tr(described["name"]), described["level"]]
			button.disabled = true


func _show_orders(game: MergeGame) -> void:
	if _order_panels.size() != game.orders.size():
		UiParts.clear(_order_column)
		_order_panels.clear()
		for index in game.orders.size():
			_order_panels.append(_add_order(index))
	for index in game.orders.size():
		var order := game.orders[index]
		var names := PackedStringArray()
		for wanted: Dictionary in order["wants"]:
			var named := tr(game.content.item_name(wanted["chain"], wanted["tier"]))
			names.append("%s (%d)" % [named, wanted["tier"]])
		var parts := _order_panels[index]
		(parts["wants"] as Label).text = "\n".join(names)
		(parts["button"] as Button).text = tr("Hand over  ·  %d") % order["coins"]
		(parts["button"] as Button).disabled = not game.can_deliver(index)


func _add_order(index: int) -> Dictionary:
	var panel := PanelContainer.new()
	# Tighter than a panel usually is, so that three fit a short screen.
	panel.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.SOLID, 18, 10))
	_order_column.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	var wants := UiParts.small_label()
	wants.add_theme_font_size_override("font_size", 20)
	box.add_child(wants)
	var button := UiTheme.button("")
	button.custom_minimum_size.y = 48
	button.add_theme_font_size_override("font_size", 22)
	button.pressed.connect(deliver_pressed.emit.bind(index))
	box.add_child(button)
	return {"wants": wants, "button": button}


## A strip along the top: the level, the energy, the coins and the
## button that buys energy, with room left for the pause button.
func _build_status(parent: Control) -> void:
	var strip := HBoxContainer.new()
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_theme_constant_override("separation", 12)
	parent.add_child(strip)
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip.add_child(panel)
	var corner := Control.new()
	corner.custom_minimum_size = Vector2(_PAUSE_ROOM, _PAUSE_ROOM - 8)
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(corner)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)
	var levels := VBoxContainer.new()
	levels.custom_minimum_size.x = 120
	levels.add_theme_constant_override("separation", 2)
	levels.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(levels)
	_level = UiParts.small_label()
	levels.add_child(_level)
	_xp = UiParts.meter(12)
	_xp.max_value = 1.0
	_xp.add_theme_stylebox_override("fill", UiTheme.box(_XP, 6, 0))
	levels.add_child(_xp)
	var energies := VBoxContainer.new()
	energies.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	energies.add_theme_constant_override("separation", 0)
	energies.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(energies)
	_energy = UiParts.small_label()
	energies.add_child(_energy)
	_wait = UiParts.small_label()
	_wait.modulate.a = 0.7
	_wait.add_theme_font_size_override("font_size", 17)
	energies.add_child(_wait)
	_coins = UiParts.small_label()
	_coins.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_coins)
	_buy = UiTheme.button("")
	_buy.custom_minimum_size.y = 60
	_buy.add_theme_font_size_override("font_size", 18)
	_buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_buy.pressed.connect(buy_energy_pressed.emit)
	row.add_child(_buy)


func _build_chosen(parent: Control) -> void:
	_chosen = PanelContainer.new()
	_chosen.visible = false
	parent.add_child(_chosen)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_chosen.add_child(row)
	_chosen_name = UiParts.small_label()
	row.add_child(_chosen_name)
	_sell = UiTheme.button("Sell", 130)
	_sell.custom_minimum_size.y = 56
	_sell.pressed.connect(sell_pressed.emit)
	row.add_child(_sell)
