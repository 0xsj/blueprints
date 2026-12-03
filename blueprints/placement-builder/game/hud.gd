class_name PlacementHud
extends CanvasLayer
## The on-screen controls: score, the hand of buildings, the placement
## preview and the pack choice. It shows what it is
## given and reports presses through signals; it holds no game state.

signal building_selected(building_id: StringName)
signal place_pressed
signal cancel_pressed
signal pack_chosen(index: int)

const _SMALL_FONT_SIZE := UiTheme.SMALL_FONT_SIZE
const _MARGIN := 20
const _SIDE_WIDTH := 400
const _PANEL_WIDTH := 440
const _GOOD := UiTheme.GOOD
const _BAD := UiTheme.BAD

## A one-off message shown in place of the usual hint until a building is
## chosen, such as a save that could not be loaded.
var notice := ""

var _root: MarginContainer
var _thumbnails := ThumbnailStudio.new()
var _score_label: Label
var _level_label: Label
var _progress: ProgressBar
var _hint_label: Label
var _preview_panel: PanelContainer
var _preview_total: Label
var _preview_lines: Label
var _place_button: Button
var _hand_row: HBoxContainer
var _hand_buttons: Dictionary = {}
var _overlay: UiSheet
var _overlay_body: Label
var _overlay_buttons: HBoxContainer


func _ready() -> void:
	var theme := UiTheme.build()
	add_child(_thumbnails)

	_root = MarginContainer.new()
	_root.theme = theme
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 12)
	_root.add_child(column)

	_build_score_bar(column)

	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(gap)

	_hint_label = UiParts.outlined_label(UiTheme.FONT_SIZE)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_hint_label)

	_build_preview_panel(column)
	_build_hand_bar(column)
	_build_overlay(theme)

	SafeArea.follow(_root, _MARGIN)
	hide_preview()


## Updates the score bar and the hand. [param selected] is the building
## currently chosen, or an empty name.
func show_state(game: PlacementGame, selected: StringName) -> void:
	_score_label.text = tr("Score %d") % game.score
	_level_label.text = tr("Next pack at %d") % game.next_threshold()
	_progress.min_value = game.previous_threshold()
	_progress.max_value = game.next_threshold()
	_progress.value = game.score

	for child in _hand_row.get_children():
		child.queue_free()
	_hand_buttons.clear()
	var hand := game.hand()
	for id: StringName in hand:
		var definition := game.definitions.building(id)
		var button := Button.new()
		button.text = "%s  ×%d" % [tr(definition.display_name), hand[id]]
		button.toggle_mode = true
		button.button_pressed = id == selected
		button.custom_minimum_size = Vector2(0, 96)
		button.icon = _thumbnails.picture(id, BuildingVisuals.build(definition, null, false))
		# The picture is larger than the button; this scales it down to fit.
		button.add_theme_constant_override("icon_max_width", 76)
		button.add_theme_constant_override("h_separation", 8)
		button.pressed.connect(building_selected.emit.bind(id))
		_hand_row.add_child(button)
		_hand_buttons[id] = button

	if selected == &"":
		_hint_label.text = "Choose a building below" if not hand.is_empty() else ""
		if not notice.is_empty():
			_hint_label.text = notice
	else:
		notice = ""
		_hint_label.text = "Tap the island to try a spot"


## Shows what a placement would score. [param result] is the value of
## PlacementGame.preview.
func show_preview(result: Dictionary) -> void:
	var total: int = result["total"]
	_preview_total.text = tr("%+d points") % total
	_preview_total.add_theme_color_override("font_color", _GOOD if total >= 0 else _BAD)
	var lines := PackedStringArray()
	for part: Dictionary in result["parts"]:
		var count: int = part.get("count", 0)
		var named := tr(part["label"])
		var label: String = named if count == 0 else "%s ×%d" % [named, count]
		lines.append("%+d  %s" % [part["points"], label])
	_preview_lines.text = "\n".join(lines)
	_place_button.disabled = false
	_preview_panel.visible = true
	_hint_label.text = ""


## Shows why a spot cannot be used.
func show_blocked(message: String) -> void:
	_preview_total.text = "Can't build here"
	_preview_total.add_theme_color_override("font_color", _BAD)
	_preview_lines.text = message
	_place_button.disabled = true
	_preview_panel.visible = true
	_hint_label.text = ""


func hide_preview() -> void:
	_preview_panel.visible = false


## Asks the player to pick one of the offered packs.
func show_offers(game: PlacementGame) -> void:
	_clear_overlay_buttons()
	_overlay.set_title("Choose a pack")
	_overlay_body.text = tr("You reached %d points.") % game.previous_threshold()
	var offers := game.offers()
	for index in offers.size():
		var offer := offers[index]
		var contents := PackedStringArray()
		for id: StringName in offer["contents"]:
			contents.append(
				"%d × %s" % [offer["contents"][id], tr(game.definitions.building(id).display_name)]
			)
		var button := Button.new()
		button.text = "%s\n%s" % [tr(offer["name"]), ", ".join(contents)]
		button.custom_minimum_size = Vector2(340, 190)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.pressed.connect(pack_chosen.emit.bind(index))
		_overlay_buttons.add_child(button)
	_overlay.visible = true


## Shows a message that stops play, such as unreadable game data.
func show_error(message: String) -> void:
	_clear_overlay_buttons()
	_overlay.set_title("Something went wrong")
	_overlay_body.text = message
	_overlay.visible = true


## True while the pack choice or an error is up.
func overlay_open() -> bool:
	return _overlay.is_open()


## The middle of something on the HUD, for pointing it out, or null while
## it is not there to press: &"hand" (its first building) or &"build".
func spot(what: StringName) -> Variant:
	if what == &"build":
		return UiParts.centre_of(_place_button)
	if _hand_row.get_child_count() == 0:
		return null
	return UiParts.centre_of(_hand_row.get_child(0))


func hide_overlay() -> void:
	_overlay.visible = false


func _build_score_bar(parent: Control) -> void:
	# In the top left corner, clear of the island and of the shell's pause
	# button in the other corner.
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = _SIDE_WIDTH
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	parent.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	_score_label = Label.new()
	UiTheme.make_title(_score_label, 38)
	box.add_child(_score_label)
	_level_label = Label.new()
	_level_label.add_theme_font_size_override("font_size", _SMALL_FONT_SIZE)
	box.add_child(_level_label)
	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.custom_minimum_size = Vector2(0, 18)
	box.add_child(_progress)


func _build_preview_panel(parent: Control) -> void:
	# Above the right end of the hand, under a thumb and off the island.
	_preview_panel = PanelContainer.new()
	_preview_panel.custom_minimum_size.x = _PANEL_WIDTH
	_preview_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	parent.add_child(_preview_panel)
	var box := VBoxContainer.new()
	_preview_panel.add_child(box)
	_preview_total = Label.new()
	UiTheme.make_title(_preview_total)
	box.add_child(_preview_total)
	_preview_lines = Label.new()
	_preview_lines.add_theme_font_size_override("font_size", _SMALL_FONT_SIZE)
	_preview_lines.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_preview_lines)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.custom_minimum_size = Vector2(0, 96)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(cancel_pressed.emit)
	row.add_child(cancel)
	_place_button = Button.new()
	_place_button.text = "Build"
	_place_button.custom_minimum_size = Vector2(0, 96)
	_place_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_place_button.size_flags_stretch_ratio = 2.0
	_place_button.pressed.connect(place_pressed.emit)
	row.add_child(_place_button)


func _build_hand_bar(parent: Control) -> void:
	var panel := PanelContainer.new()
	parent.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# The row still scrolls by dragging; the bar itself is not drawn.
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.custom_minimum_size = Vector2(0, 112)
	panel.add_child(scroll)
	_hand_row = HBoxContainer.new()
	_hand_row.add_theme_constant_override("separation", 10)
	scroll.add_child(_hand_row)


func _build_overlay(theme: Theme) -> void:
	_overlay = UiSheet.create(theme, 720)
	add_child(_overlay)
	var box := _overlay.content
	_overlay_body = Label.new()
	_overlay_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_body.custom_minimum_size = Vector2(520, 0)
	_overlay_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_overlay_body)
	_overlay_buttons = HBoxContainer.new()
	_overlay_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_overlay_buttons.add_theme_constant_override("separation", 14)
	box.add_child(_overlay_buttons)


func _clear_overlay_buttons() -> void:
	for child in _overlay_buttons.get_children():
		child.queue_free()
