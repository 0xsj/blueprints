class_name FitCheck
extends RefCounted
## Helpers for testing that what a screen says fits where it is said: no
## button or label cut off, none running off the screen or out of its
## panel. A test that reads words cannot see width, and a translation is
## usually longer than its source. The contract is
## contracts/behavior/testing.md.

## A control with this metadata set to true is not judged, nor is anything
## under it: something meant to move across the screen or to be cut.
const FREE := &"fit_free"
## How far, in pixels, a control may stick out before it is reported.
const SLACK := 1.5
const _SHOWN := 28
## Where a wrapped button's own minimum height is kept while it is grown.
const _DESIGNED := &"fit_designed_height"


## Lays a scene out now. Containers arrange their children on a later frame,
## which a headless test never reaches; this arranges every one under
## [param node], outermost first, as often as nesting needs.
## The window is given the size the project is designed for first, since a
## headless one has a size of its own.
static func settle(node: Node, passes: int = 4) -> void:
	var window := node.get_window()
	var designed := Vector2i(
		ProjectSettings.get_setting("display/window/size/viewport_width", 1280),
		ProjectSettings.get_setting("display/window/size/viewport_height", 720)
	)
	if window != null and window.size != designed:
		window.size = designed
	for pass_number in passes:
		_stale(node)
		_sort(node)


## A wrapped label is as tall as its width makes it, and learns of a new
## width only on a later frame. This makes every control measure again.
## A wrapped button finds how tall its text is only when it is drawn, which
## never happens here, so its height is worked out and given to it.
static func _stale(node: Node) -> void:
	if node is Button and (node as Button).autowrap_mode != TextServer.AUTOWRAP_OFF:
		_grow_wrapped(node)
	if node is Control:
		(node as Control).update_minimum_size()
	for child in node.get_children():
		_stale(child)


## What does not fit among the visible buttons and labels under
## [param node], one line each, added to [param found] without repeats.
## Call [method settle] first in a headless test.
static func problems(node: Node, found: Array[String] = []) -> Array[String]:
	var viewport := node.get_viewport()
	if viewport == null:
		return found
	_judge(node, viewport.get_visible_rect(), Rect2(), false, found)
	return found


static func _grow_wrapped(button: Button) -> void:
	if not button.has_meta(_DESIGNED):
		button.set_meta(_DESIGNED, button.custom_minimum_size.y)
	var designed: float = button.get_meta(_DESIGNED)
	var style := button.get_theme_stylebox("normal")
	var across := 0.0
	var down := 0.0
	if style != null:
		across = style.get_margin(SIDE_LEFT) + style.get_margin(SIDE_RIGHT)
		down = style.get_margin(SIDE_TOP) + style.get_margin(SIDE_BOTTOM)
	var room := button.size.x - across
	if room <= 0.0:
		return
	var font := button.get_theme_font("font")
	var text := button.atr(button.text)
	var needed := font.get_multiline_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, room, button.get_theme_font_size("font_size")
	)
	button.custom_minimum_size.y = maxf(designed, ceilf(needed.y + down))


static func _sort(node: Node) -> void:
	if node is Control and not (node.get_parent() is Container):
		# Placed by its anchors: moving an edge and moving it back makes it
		# take its place again, at no more than it now needs.
		var control := node as Control
		control.offset_bottom += 1.0
		control.offset_bottom -= 1.0
	if node is Container:
		node.notification(Container.NOTIFICATION_SORT_CHILDREN)
	for child in node.get_children():
		_sort(child)


static func _judge(
	node: Node, screen: Rect2, panel: Rect2, scrolled: bool, found: Array[String]
) -> void:
	if node is CanvasItem and not (node as CanvasItem).visible:
		return
	if node is CanvasLayer and not (node as CanvasLayer).visible:
		return
	if node.get_meta(FREE, false):
		return
	if node is ScrollContainer:
		scrolled = true
	if node is PanelContainer or node is Panel:
		panel = (node as Control).get_global_rect()
	if node is Button or node is Label:
		_judge_text(node, screen, panel, scrolled, found)
	for child in node.get_children():
		_judge(child, screen, panel, scrolled, found)


static func _judge_text(
	control: Control, screen: Rect2, panel: Rect2, scrolled: bool, found: Array[String]
) -> void:
	var text: String = control.atr(control.get("text"))
	if text.is_empty():
		return
	var said := text.replace("\n", " / ")
	if said.length() > _SHOWN:
		said = said.left(_SHOWN) + "…"
	var cut := _cut_off(control, text)
	if not cut.is_empty():
		_add(found, "'%s' is cut off: %s" % [said, cut])
	# What scrolls is meant to reach past what shows it.
	if scrolled:
		return
	var box := control.get_global_rect()
	if not screen.grow(SLACK).encloses(box):
		_add(found, "'%s' runs off the screen: %s" % [said, _corners(box)])
	elif panel.has_area() and not panel.grow(SLACK).encloses(box):
		_add(found, "'%s' runs out of its panel: %s in %s" % [said, _corners(box), _corners(panel)])


## Why the text of a control does not all show, or "" when it does.
static func _cut_off(control: Control, text: String) -> String:
	var wraps: bool = control.get("autowrap_mode") != TextServer.AUTOWRAP_OFF
	if control is Label and wraps:
		var label := control as Label
		var lines := label.get_line_count()
		var shown := label.get_visible_line_count()
		return "" if shown >= lines else "%d of %d lines show" % [shown, lines]
	var clips: bool = control.get("clip_text")
	if control.get("text_overrun_behavior") != TextServer.OVERRUN_NO_TRIMMING:
		clips = true
	if wraps or not clips:
		return ""
	var room := control.size.x
	if control is Button:
		var style := control.get_theme_stylebox("normal")
		if style != null:
			room -= style.get_margin(SIDE_LEFT) + style.get_margin(SIDE_RIGHT)
	var font := control.get_theme_font("font")
	var font_size := control.get_theme_font_size("font_size")
	var needed := 0.0
	for line in text.split("\n"):
		needed = maxf(
			needed, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		)
	if needed <= room + SLACK:
		return ""
	return "it needs %d across and has %d" % [ceili(needed), floori(room)]


static func _corners(box: Rect2) -> String:
	return (
		"%d,%d to %d,%d"
		% [roundi(box.position.x), roundi(box.position.y), roundi(box.end.x), roundi(box.end.y)]
	)


static func _add(found: Array[String], line: String) -> void:
	if not found.has(line):
		found.append(line)
