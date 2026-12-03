class_name ThumbStick
extends Control
## A stick that appears under the thumb: it is centred where a touch goes
## down, and the direction it reports is from there to where the thumb
## is, at full push once it is [member reach] away. It reads no input
## itself; the scene hands it what happened, and it draws itself. The
## contract is contracts/behavior/ui.md.

const _BASE := Color(1.0, 1.0, 1.0, 0.18)
const _KNOB := Color(1.0, 1.0, 1.0, 0.55)

## How far the thumb moves for a full push, in the control's own units.
var reach := 90.0
## A push shorter than this share of a full one counts as none.
var dead := 0.12

var _held := false
var _from := Vector2.ZERO
var _at := Vector2.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func pressed(at: Vector2) -> void:
	_held = true
	_from = at
	_at = at
	queue_redraw()


func moved(at: Vector2) -> void:
	if not _held:
		return
	_at = at
	queue_redraw()


func released() -> void:
	_held = false
	queue_redraw()


func is_held() -> bool:
	return _held


## Which way the stick is pushed and how hard: nothing while it is not
## held or barely moved, and never longer than 1.
func direction() -> Vector2:
	if not _held or reach <= 0.0:
		return Vector2.ZERO
	var push := (_at - _from) / reach
	if push.length() < dead:
		return Vector2.ZERO
	return push.limit_length(1.0)


func _draw() -> void:
	if not _held:
		return
	draw_circle(_from, reach, _BASE)
	draw_circle(_from + (_at - _from).limit_length(reach), reach * 0.42, _KNOB)
