class_name UiCoach
extends Control
## Points something out to a new player: a callout with a sentence and an OK
## button, beside the thing it is about, with a ring pulsing round that
## thing. Add one to the HUD's layer, over the controls it will point at.
## Only the callout takes touches; the ring and the rest of the screen do
## not. The contract is contracts/behavior/ui.md.

## The player pressed OK on the callout for this tip.
signal dismissed(id: StringName)

const CALLOUT_WIDTH := 400
const _GAP := 46.0
const _MARGIN := 16.0
const _RING := 34.0

## When true the ring does not pulse, for reduced motion.
var still := false

var _id := &""
var _target := Vector2.ZERO
var _panel: PanelContainer
var _label: Label
var _time := 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.build()
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.ACCENT, 18, 12))
	_panel.visible = false
	add_child(_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_panel.add_child(row)
	_label = Label.new()
	_label.custom_minimum_size.x = CALLOUT_WIDTH - 130
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", UiTheme.SMALL_FONT_SIZE)
	_label.add_theme_color_override("font_color", Color.WHITE)
	row.add_child(_label)
	var okay := UiTheme.button("OK", 84)
	okay.custom_minimum_size.y = 64
	okay.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	okay.pressed.connect(_on_okay)
	row.add_child(okay)


## Where a callout of [param size] goes for a target on a screen of
## [param screen]: centred above the target, or below it when there is no
## room above, and always wholly on the screen.
static func place(target: Vector2, size: Vector2, screen: Vector2) -> Vector2:
	var top := target.y - _GAP - size.y
	if top < _MARGIN:
		top = target.y + _GAP
	var most := (screen - size - Vector2(_MARGIN, _MARGIN)).max(Vector2(_MARGIN, _MARGIN))
	return Vector2(target.x - size.x * 0.5, top).clamp(Vector2(_MARGIN, _MARGIN), most)


## Shows a tip pointing at a place on the screen. Called again with the
## same id it only moves, so it can follow something that does.
func show_tip(id: StringName, text: String, target: Vector2) -> void:
	_target = target
	if id != _id or not _panel.visible:
		_id = id
		_label.text = text
		_panel.visible = true
		_panel.reset_size()
	_panel.position = place(target, _panel.get_combined_minimum_size(), size)
	queue_redraw()


func hide_tip() -> void:
	if not _panel.visible:
		return
	_panel.visible = false
	_id = &""
	queue_redraw()


## The id of the tip on show, or an empty name.
func showing() -> StringName:
	return _id if _panel.visible else &""


func _process(delta: float) -> void:
	if _panel.visible and not still:
		_time += delta
		queue_redraw()


func _draw() -> void:
	if not _panel.visible:
		return
	var swell := 0.0 if still else (sin(_time * 5.0) + 1.0) * 0.5
	var radius := _RING + swell * 10.0
	draw_arc(_target, radius, 0.0, TAU, 40, Color(1, 1, 1, 0.95), 5.0, true)
	draw_arc(_target, radius + 5.0, 0.0, TAU, 40, Color(UiTheme.ACCENT, 0.9), 4.0, true)


func _on_okay() -> void:
	var id := _id
	hide_tip()
	dismissed.emit(id)
