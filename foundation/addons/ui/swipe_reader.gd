class_name SwipeReader
extends RefCounted
## Turns one finger's press, movement and release into a swipe: left, right,
## up or down, said once for each touch, as soon as the finger has gone far
## enough. It reads no input itself; the scene hands it what happened. The
## contract is contracts/behavior/ui.md.

## What [method moved] and [method released] say.
const NONE := Vector2i.ZERO
const LEFT := Vector2i.LEFT
const RIGHT := Vector2i.RIGHT
const UP := Vector2i.UP
const DOWN := Vector2i.DOWN

## How far a finger travels before it counts, in the viewport's units.
var distance := 36.0

var _start := Vector2.ZERO
var _pressed := false
var _said := false


func pressed(at: Vector2) -> void:
	_start = at
	_pressed = true
	_said = false


## The finger moved to [param at]. Returns the swipe the moment there is
## one, and nothing before that or after it for the same touch.
func moved(at: Vector2) -> Vector2i:
	if not _pressed or _said:
		return NONE
	var travel := at - _start
	if travel.length() < distance:
		return NONE
	_said = true
	if absf(travel.x) >= absf(travel.y):
		return RIGHT if travel.x > 0.0 else LEFT
	return DOWN if travel.y > 0.0 else UP


## The finger lifted at [param at]. A quick flick that ended before it was
## seen moving still counts.
func released(at: Vector2) -> Vector2i:
	var swipe := moved(at)
	_pressed = false
	return swipe
