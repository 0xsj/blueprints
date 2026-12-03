class_name SurvivorHud
extends CanvasLayer
## The on-screen parts for a wide screen: the level with its bar, the
## health, the time left and the enemies stopped at the top left, and a
## stick that appears under the thumb wherever it touches. When a level
## is gained a sheet offers what it can buy. It shows what it is given
## and reports presses through signals; it holds no game state.

## The player picked one of the things on offer, counted from 0.
signal choice_pressed(index: int)

const _MARGIN := 20
const _SIDE_WIDTH := 340
const _HEALTH := Color("#d1495b")
const _XP := Color("#39c7a5")
const _CHOICE_HEIGHT := 104

var stick: ThumbStick

var _root: MarginContainer
var _level: Label
var _xp: ProgressBar
var _health: ProgressBar
var _health_text: Label
var _time: Label
var _kills: Label
var _choices: UiSheet
var _choice_list: VBoxContainer
var _choice_buttons: Array[Button] = []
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
	_build_status(_root)

	_choices = UiSheet.create(theme, 760, "Level up")
	add_child(_choices)
	_choice_list = VBoxContainer.new()
	_choice_list.add_theme_constant_override("separation", 12)
	_choices.content.add_child(_choice_list)
	_overlay = UiSheet.create(theme, 720)
	add_child(_overlay)
	_overlay_body = Label.new()
	_overlay_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_body.custom_minimum_size = Vector2(520, 0)
	_overlay_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overlay.content.add_child(_overlay_body)

	SafeArea.follow(_root, _MARGIN)


## Shows the run as it is now.
func show_state(run: SurvivorRun) -> void:
	_level.text = tr("Level %d") % run.level
	_xp.value = float(run.xp) / maxf(run.xp_needed(), 1.0)
	_health.value = run.health / maxf(run.max_health, 1.0)
	_health_text.text = "%d / %d" % [ceili(run.health), ceili(run.max_health)]
	_time.text = clock_text(run.seconds_left())
	_kills.text = tr("Stopped: %d") % run.kills


## Seconds written as minutes and seconds, such as 2:05.
static func clock_text(seconds: float) -> String:
	var whole := maxi(ceili(seconds - 0.0001), 0)
	return "%d:%02d" % [whole / 60, whole % 60]


## Opens the sheet with what a level gained can buy: each a button with
## its name, the level it would reach for a weapon, and what it does.
func open_choices(run: SurvivorRun) -> void:
	UiParts.clear(_choice_list)
	_choice_buttons.clear()
	for index in run.offers.size():
		var offer := run.offers[index]
		var heading: String = tr(offer["name"])
		if offer["kind"] == &"weapon":
			var most: int = (run.content.weapon(offer["id"])["levels"] as Array).size()
			heading = tr("%s  ·  level %d of %d") % [heading, offer["level"], most]
		_add_choice(index, heading, offer["description"])
	_choices.open()


func close_choices() -> void:
	_choices.visible = false


func choices_open() -> bool:
	return _choices.visible


## The button for the thing on offer at this place, or null.
func choice_button(index: int) -> Button:
	return _choice_buttons[index] if index >= 0 and index < _choice_buttons.size() else null


## Says that the game could not start, in place of everything else.
func show_error(message: String) -> void:
	_overlay.set_title("Something went wrong")
	_overlay_body.text = message
	_overlay.visible = true


## True while an error is up.
func overlay_open() -> bool:
	return _overlay.visible


## Where on the screen a tip about moving points: low on the left, where
## a thumb rests.
func stick_spot() -> Vector2:
	var size := _root.get_viewport_rect().size
	return Vector2(size.x * 0.22, size.y * 0.8)


## Where the bar for the level is, for a tip to point at.
func xp_spot() -> Variant:
	return UiParts.centre_of(_xp)


func _add_choice(index: int, heading: String, about: String) -> void:
	var button := UiTheme.button("")
	button.custom_minimum_size.y = _CHOICE_HEIGHT
	button.pressed.connect(choice_pressed.emit.bind(index))
	var inside := VBoxContainer.new()
	inside.set_anchors_preset(Control.PRESET_FULL_RECT)
	inside.alignment = BoxContainer.ALIGNMENT_CENTER
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override("separation", 2)
	button.add_child(inside)
	var title := Label.new()
	title.text = heading
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_child(title)
	var body := UiParts.small_label(about)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_child(body)
	_choice_list.add_child(button)
	_choice_buttons.append(button)


func _build_status(parent: Control) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = _SIDE_WIDTH
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	box.add_child(top)
	_level = Label.new()
	top.add_child(_level)
	_xp = _bar(_XP)
	_xp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_xp)
	var middle := HBoxContainer.new()
	middle.add_theme_constant_override("separation", 12)
	box.add_child(middle)
	_health = _bar(_HEALTH)
	_health.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(_health)
	_health_text = UiParts.small_label()
	middle.add_child(_health_text)
	var row := HBoxContainer.new()
	box.add_child(row)
	_time = UiParts.small_label()
	_time.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_time)
	_kills = UiParts.small_label()
	_kills.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_kills)


static func _bar(color: Color) -> ProgressBar:
	var bar := UiParts.meter(14)
	bar.max_value = 1.0
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill := UiTheme.box(color, 7, 0)
	bar.add_theme_stylebox_override("fill", fill)
	return bar
