class_name ThumbPad
extends Control
## A round button under a thumb, drawn here and read by the scene. Buttons
## of the usual kind answer only the first finger on the screen, and in a
## game with a stick that finger is on the stick; so the scene reads every
## touch itself and asks each pad whether it covers it. The contract is
## contracts/behavior/ui.md.

const _FACE := Color(1.0, 1.0, 1.0, 0.82)
const _HELD := Color(0.78, 0.86, 1.0, 0.95)
const _WAIT := Color(0.12, 0.16, 0.2, 0.55)
const _EDGE := Color(0.12, 0.16, 0.2, 0.5)

var id := &""
var radius := 50.0
## How much of a wait is left, from 1 just used to 0 ready.
var share := 0.0:
	set(value):
		if not is_equal_approx(share, value):
			share = value
			queue_redraw()
var held := false:
	set(value):
		if held != value:
			held = value
			queue_redraw()

var _label: Label


func _init(pad_id: StringName = &"", text: String = "", pad_radius: float = 50.0) -> void:
	id = pad_id
	radius = pad_radius
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2.ONE * radius * 2.0
	_label = Label.new()
	_label.text = text
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", 20)
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)


func set_text(text: String) -> void:
	_label.text = text


func text() -> String:
	return _label.text


## Puts the pad's middle at a place in its parent.
func centre_at(point: Vector2) -> void:
	size = Vector2.ONE * radius * 2.0
	position = point - size / 2.0


## The middle of the pad on the screen.
func centre() -> Vector2:
	return get_global_rect().get_center()


## Whether a point of the screen is on the pad, or near enough for a thumb.
func covers(point: Vector2) -> bool:
	return is_visible_in_tree() and centre().distance_to(point) <= radius * 1.15


func _draw() -> void:
	var middle := size / 2.0
	draw_circle(middle, radius, _HELD if held else _FACE)
	if share > 0.0:
		var points := PackedVector2Array([middle])
		var steps := 24
		for index in steps + 1:
			var angle := -PI / 2.0 + TAU * clampf(share, 0.0, 1.0) * index / steps
			points.append(middle + Vector2.from_angle(angle) * radius)
		if points.size() >= 3:
			draw_colored_polygon(points, _WAIT)
	draw_arc(middle, radius, 0.0, TAU, 40, _EDGE, 3.0, true)
